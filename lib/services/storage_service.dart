import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../models/game_session.dart';
import '../models/saved_game_preset.dart';
import '../models/saved_player_name.dart';
import '../models/win_condition.dart';

abstract interface class StorageService {
  /// True if the last load encountered an unreadable active game payload
  /// (which was preserved under a backup key before falling back).
  bool get hadCorruptActiveGame;

  GameSession? loadActiveGame();
  Future<void> saveActiveGame(GameSession game);

  List<GameSession> loadHistory();
  Future<void> saveHistory(List<GameSession> games);
  Future<void> upsertHistoryGame(GameSession game);
  Future<void> deleteHistoryGame(String gameId);
  Future<void> clearHistory();

  List<SavedPlayerName> loadSavedPlayerNames();
  Future<void> upsertSavedPlayerName(SavedPlayerName preset);
  Future<void> deleteSavedPlayerName(String normalizedKey);

  List<SavedGamePreset> loadSavedGamePresets();
  Future<void> upsertSavedGamePreset(SavedGamePreset preset);
  Future<void> deleteSavedGamePreset(String normalizedKey);

  bool loadPresetsSeeded();
  Future<void> savePresetsSeeded(bool seeded);

  bool loadWakelockEnabled();
  Future<void> saveWakelockEnabled(bool enabled);
}

class SqliteStorageService implements StorageService {
  SqliteStorageService._({
    required this._db,
    required this._cachedActiveGame,
    required this._cachedHistory,
    required this._cachedSavedPlayers,
    required this._cachedSavedGames,
    required this._cachedPresetsSeeded,
    required this._cachedWakelockEnabled,
    required this._hadCorruptActiveGame,
  });

  static const String databaseFileName = 'scratchpaper.db';
  static const int databaseVersion = 2;

  static const String _gamesTable = 'games';
  static const String _metaTable = 'meta';
  static const String _savedPlayersTable = 'saved_players';
  static const String _savedGamesTable = 'saved_games';

  static const String _metaActiveGameKey = 'active_game';
  static const String _metaWakelockKey = 'wakelock_enabled';
  static const String _metaMigratedPrefsKey = 'migrated_from_prefs_v1';
  static const String _metaSeededPresetsKey = 'seeded_presets_v1';
  static const String _metaCorruptBackupPrefix = 'corrupt_active_game_backup_';

  // Legacy SharedPreferences keys for one-time migration.
  static const String _legacyActiveGameKey = 'active_game_v1';
  static const String _legacyHistoryKey = 'game_history_v1';
  static const String _legacyWakelockKey = 'pref_wakelock_enabled';

  final Database _db;
  final GameSession? _cachedActiveGame;
  final List<GameSession> _cachedHistory;
  final List<SavedPlayerName> _cachedSavedPlayers;
  final List<SavedGamePreset> _cachedSavedGames;
  final bool _cachedPresetsSeeded;
  final bool _cachedWakelockEnabled;
  final bool _hadCorruptActiveGame;

  @override
  bool get hadCorruptActiveGame => _hadCorruptActiveGame;

  static Future<SqliteStorageService> create({String? databasePath}) async {
    final path = databasePath ??
        p.join(await getDatabasesPath(), databaseFileName);

    final db = await openDatabase(
      path,
      version: databaseVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_gamesTable (
            id TEXT PRIMARY KEY,
            title TEXT,
            updated_at TEXT NOT NULL,
            payload TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE INDEX idx_games_updated_at ON $_gamesTable (updated_at DESC)
        ''');
        await db.execute('''
          CREATE TABLE $_metaTable (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await _createPresetTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createPresetTables(db);
        }
      },
    );

    await _migrateFromSharedPrefsIfNeeded(db);

    final metaRows = await db.query(_metaTable);
    final metaMap = <String, String>{
      for (final row in metaRows)
        row['key'] as String: row['value'] as String,
    };

    var hadCorruptActive = false;
    GameSession? activeGame;
    final rawActive = metaMap[_metaActiveGameKey];
    if (rawActive != null && rawActive.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawActive) as Map<String, dynamic>;
        activeGame = GameSession.fromJson(decoded);
      } on FormatException catch (e) {
        debugPrint('Corrupted active game JSON, backing up: $e');
        hadCorruptActive = true;
      } on TypeError catch (e) {
        debugPrint('Invalid active game schema, backing up: $e');
        hadCorruptActive = true;
      }
      if (hadCorruptActive) {
        final backupKey =
            '$_metaCorruptBackupPrefix${DateTime.now().toUtc().millisecondsSinceEpoch}';
        await db.transaction((txn) async {
          await txn.insert(
            _metaTable,
            {'key': backupKey, 'value': rawActive},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          await txn.delete(
            _metaTable,
            where: 'key = ?',
            whereArgs: [_metaActiveGameKey],
          );
        });
      }
    }

    final wakelockRaw = metaMap[_metaWakelockKey];
    final wakelockEnabled = wakelockRaw == null ? true : wakelockRaw == 'true';
    final presetsSeeded = metaMap[_metaSeededPresetsKey] == 'true';

    final historyRows = await db.query(
      _gamesTable,
      columns: ['id', 'payload'],
      orderBy: 'updated_at DESC',
    );
    final history = <GameSession>[];
    for (final row in historyRows) {
      final payload = row['payload'] as String?;
      if (payload == null || payload.isEmpty) continue;
      try {
        final decoded = jsonDecode(payload) as Map<String, dynamic>;
        history.add(GameSession.fromJson(decoded));
      } on FormatException catch (e) {
        debugPrint('Skipping corrupted archived game (${row['id']}): $e');
      } on TypeError catch (e) {
        debugPrint('Skipping invalid archived game (${row['id']}): $e');
      }
    }

    final savedPlayerRows = await db.query(
      _savedPlayersTable,
      orderBy: 'last_used_at DESC',
    );
    final savedPlayers = <SavedPlayerName>[];
    for (final row in savedPlayerRows) {
      final displayName = row['display_name'] as String?;
      final lastUsedRaw = row['last_used_at'] as String?;
      if (displayName == null || lastUsedRaw == null) continue;
      try {
        savedPlayers.add(
          SavedPlayerName(
            name: displayName,
            lastUsedAt: DateTime.parse(lastUsedRaw),
          ),
        );
      } on FormatException catch (e) {
        debugPrint('Skipping invalid saved player row: $e');
      }
    }

    final savedGameRows = await db.query(
      _savedGamesTable,
      orderBy: 'last_used_at DESC',
    );
    final savedGames = <SavedGamePreset>[];
    for (final row in savedGameRows) {
      final displayName = row['display_name'] as String?;
      final winConditionRaw = row['win_condition'] as String?;
      final lastUsedRaw = row['last_used_at'] as String?;
      if (displayName == null || lastUsedRaw == null) continue;
      try {
        savedGames.add(
          SavedGamePreset(
            name: displayName,
            winCondition: WinCondition.fromJson(winConditionRaw),
            lastUsedAt: DateTime.parse(lastUsedRaw),
          ),
        );
      } on FormatException catch (e) {
        debugPrint('Skipping invalid saved game row: $e');
      }
    }

    return SqliteStorageService._(
      db: db,
      cachedActiveGame: activeGame,
      cachedHistory: history,
      cachedSavedPlayers: savedPlayers,
      cachedSavedGames: savedGames,
      cachedPresetsSeeded: presetsSeeded,
      cachedWakelockEnabled: wakelockEnabled,
      hadCorruptActiveGame: hadCorruptActive,
    );
  }

  static Future<void> _createPresetTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_savedPlayersTable (
        name_key TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        last_used_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_saved_players_last_used
      ON $_savedPlayersTable (last_used_at DESC)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_savedGamesTable (
        name_key TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        win_condition TEXT NOT NULL,
        last_used_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_saved_games_last_used
      ON $_savedGamesTable (last_used_at DESC)
    ''');
  }

  static Future<void> _migrateFromSharedPrefsIfNeeded(Database db) async {
    final existing = await db.query(
      _metaTable,
      where: 'key = ?',
      whereArgs: [_metaMigratedPrefsKey],
      limit: 1,
    );
    if (existing.isNotEmpty) return;

    try {
      final prefs = await SharedPreferencesWithCache.create(
        cacheOptions: const SharedPreferencesWithCacheOptions(
          allowList: {
            _legacyActiveGameKey,
            _legacyHistoryKey,
            _legacyWakelockKey,
          },
        ),
      );

      final legacyActive = prefs.getString(_legacyActiveGameKey);
      final legacyHistory = prefs.getString(_legacyHistoryKey);
      final legacyWakelock = prefs.getBool(_legacyWakelockKey);

      await db.transaction((txn) async {
        if (legacyActive != null && legacyActive.isNotEmpty) {
          await txn.insert(
            _metaTable,
            {'key': _metaActiveGameKey, 'value': legacyActive},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        if (legacyWakelock != null) {
          await txn.insert(
            _metaTable,
            {
              'key': _metaWakelockKey,
              'value': legacyWakelock ? 'true' : 'false',
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        if (legacyHistory != null && legacyHistory.isNotEmpty) {
          try {
            final decoded = jsonDecode(legacyHistory) as List<dynamic>;
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                try {
                  final game = GameSession.fromJson(item);
                  await txn.insert(
                    _gamesTable,
                    _gameRow(game),
                    conflictAlgorithm: ConflictAlgorithm.ignore,
                  );
                } catch (e) {
                  debugPrint('Skipping invalid legacy history entry: $e');
                }
              }
            }
          } catch (e) {
            debugPrint('Failed to migrate legacy history list: $e');
          }
        }
        await txn.insert(
          _metaTable,
          {'key': _metaMigratedPrefsKey, 'value': 'true'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      });
    } catch (e) {
      // Never block app launch if legacy SharedPreferences is unavailable.
      debugPrint('Legacy SharedPreferences migration skipped: $e');
    }
  }

  static Map<String, Object?> _gameRow(GameSession game) => {
        'id': game.id,
        'title': game.title,
        'updated_at': game.updatedAt.toUtc().toIso8601String(),
        'payload': jsonEncode(game.toJson()),
      };

  @override
  GameSession? loadActiveGame() => _cachedActiveGame;

  @override
  Future<void> saveActiveGame(GameSession game) async {
    await _db.insert(
      _metaTable,
      {
        'key': _metaActiveGameKey,
        'value': jsonEncode(game.toJson()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  List<GameSession> loadHistory() => List<GameSession>.of(_cachedHistory);

  @override
  Future<void> saveHistory(List<GameSession> games) async {
    await _db.transaction((txn) async {
      await txn.delete(_gamesTable);
      for (final game in games) {
        await txn.insert(
          _gamesTable,
          _gameRow(game),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> upsertHistoryGame(GameSession game) async {
    await _db.insert(
      _gamesTable,
      _gameRow(game),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteHistoryGame(String gameId) async {
    await _db.delete(
      _gamesTable,
      where: 'id = ?',
      whereArgs: [gameId],
    );
  }

  @override
  Future<void> clearHistory() async {
    await _db.delete(_gamesTable);
  }

  @override
  List<SavedPlayerName> loadSavedPlayerNames() =>
      List<SavedPlayerName>.of(_cachedSavedPlayers);

  @override
  Future<void> upsertSavedPlayerName(SavedPlayerName preset) async {
    await _db.insert(
      _savedPlayersTable,
      {
        'name_key': preset.normalizedKey,
        'display_name': preset.name,
        'last_used_at': preset.lastUsedAt.toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteSavedPlayerName(String normalizedKey) async {
    await _db.delete(
      _savedPlayersTable,
      where: 'name_key = ?',
      whereArgs: [normalizedKey],
    );
  }

  @override
  List<SavedGamePreset> loadSavedGamePresets() =>
      List<SavedGamePreset>.of(_cachedSavedGames);

  @override
  Future<void> upsertSavedGamePreset(SavedGamePreset preset) async {
    await _db.insert(
      _savedGamesTable,
      {
        'name_key': preset.normalizedKey,
        'display_name': preset.name,
        'win_condition': preset.winCondition.toJson(),
        'last_used_at': preset.lastUsedAt.toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteSavedGamePreset(String normalizedKey) async {
    await _db.delete(
      _savedGamesTable,
      where: 'name_key = ?',
      whereArgs: [normalizedKey],
    );
  }

  @override
  bool loadPresetsSeeded() => _cachedPresetsSeeded;

  @override
  Future<void> savePresetsSeeded(bool seeded) async {
    await _db.insert(
      _metaTable,
      {
        'key': _metaSeededPresetsKey,
        'value': seeded ? 'true' : 'false',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  bool loadWakelockEnabled() => _cachedWakelockEnabled;

  @override
  Future<void> saveWakelockEnabled(bool enabled) async {
    await _db.insert(
      _metaTable,
      {
        'key': _metaWakelockKey,
        'value': enabled ? 'true' : 'false',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> close() => _db.close();
}
