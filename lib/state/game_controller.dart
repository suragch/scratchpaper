import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/game_session.dart';
import '../models/player.dart';
import '../models/round.dart';
import '../models/saved_game_preset.dart';
import '../models/saved_player_name.dart';
import '../models/score_entry.dart';
import '../models/win_condition.dart';
import '../services/storage_service.dart';
import '../services/wakelock_service.dart';

class GameController extends ChangeNotifier {
  GameController({
    required this._storage,
    required this._wakelock,
  });

  static const int maxPlayerNameLength = 24;
  static const int maxGameTitleLength = 40;
  static const int maxRoundLabelLength = 24;

  static final RegExp _defaultPlayerNamePattern =
      RegExp(r'^Player\s+\d+$', caseSensitive: false);

  static bool isDefaultPlayerName(String name) =>
      _defaultPlayerNamePattern.hasMatch(name.trim());

  final StorageService _storage;
  final WakelockService _wakelock;

  int _idCounter = 0;
  late GameSession _activeGame;
  List<GameSession> _history = [];
  List<SavedPlayerName> _savedPlayerNames = [];
  List<SavedGamePreset> _savedGamePresets = [];
  bool _keepScreenAwake = true;
  GameSession? _undoSnapshot;
  List<GameSession>? _undoHistorySnapshot;
  bool _undoHistoryChanged = false;

  Future<void> _writeQueue = Future.value();
  String? _startupNotice;
  final ValueNotifier<String?> saveError = ValueNotifier<String?>(null);

  GameSession get activeGame => _activeGame;
  List<GameSession> get history => List.unmodifiable(_history);
  List<SavedPlayerName> get savedPlayerNames =>
      List.unmodifiable(_savedPlayerNames);
  List<SavedGamePreset> get savedGamePresets =>
      List.unmodifiable(_savedGamePresets);
  bool get keepScreenAwake => _keepScreenAwake;
  bool get canUndo => _undoSnapshot != null;

  String? consumeStartupNotice() {
    final notice = _startupNotice;
    _startupNotice = null;
    return notice;
  }

  void clearSaveError() {
    saveError.value = null;
  }

  @override
  void dispose() {
    saveError.dispose();
    super.dispose();
  }

  Future<void> initialize() async {
    _keepScreenAwake = _storage.loadWakelockEnabled();
    _history = _storage.loadHistory();
    final loadedActive = _storage.loadActiveGame();
    _activeGame = loadedActive ?? _createDefaultGame();
    _savedPlayerNames = _storage.loadSavedPlayerNames()
      ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    _savedGamePresets = _storage.loadSavedGamePresets()
      ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));

    if (!_storage.loadPresetsSeeded()) {
      _seedPresetsFromExistingGames(loadedActive);
    }

    if (_storage.hadCorruptActiveGame) {
      _startupNotice =
          'Your previous save could not be read and was backed up.';
    }
    await _wakelock.setEnabled(_keepScreenAwake);
    notifyListeners();
  }

  void _seedPresetsFromExistingGames(GameSession? loadedActive) {
    final games = <GameSession>[
      ..._history,
      ?loadedActive,
    ]..sort((a, b) => a.updatedAt.compareTo(b.updatedAt));

    final playerMap = <String, SavedPlayerName>{
      for (final preset in _savedPlayerNames) preset.normalizedKey: preset,
    };
    final gameMap = <String, SavedGamePreset>{
      for (final preset in _savedGamePresets) preset.normalizedKey: preset,
    };

    for (final game in games) {
      for (final player in game.players) {
        final trimmed = player.name.trim();
        if (trimmed.isEmpty || isDefaultPlayerName(trimmed)) continue;
        final key = SavedPlayerName.normalizeKey(trimmed);
        final existing = playerMap[key];
        if (existing == null || !game.updatedAt.isBefore(existing.lastUsedAt)) {
          playerMap[key] = SavedPlayerName(
            name: trimmed,
            lastUsedAt: game.updatedAt,
          );
        }
      }

      final title = game.title?.trim() ?? '';
      if (title.isNotEmpty) {
        final key = SavedGamePreset.normalizeKey(title);
        final existing = gameMap[key];
        if (existing == null || !game.updatedAt.isBefore(existing.lastUsedAt)) {
          gameMap[key] = SavedGamePreset(
            name: title,
            winCondition: game.winCondition,
            lastUsedAt: game.updatedAt,
          );
        }
      }
    }

    _savedPlayerNames = playerMap.values.toList()
      ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    _savedGamePresets = gameMap.values.toList()
      ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));

    final seededPlayers = List<SavedPlayerName>.of(_savedPlayerNames);
    final seededGames = List<SavedGamePreset>.of(_savedGamePresets);
    _enqueueWrite(() async {
      for (final player in seededPlayers) {
        await _storage.upsertSavedPlayerName(player);
      }
      for (final game in seededGames) {
        await _storage.upsertSavedGamePreset(game);
      }
      await _storage.savePresetsSeeded(true);
    });
  }

  void _recordPlayerName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || isDefaultPlayerName(trimmed)) return;
    final key = SavedPlayerName.normalizeKey(trimmed);
    final preset = SavedPlayerName(
      name: trimmed,
      lastUsedAt: DateTime.now().toUtc(),
    );
    _savedPlayerNames.removeWhere((p) => p.normalizedKey == key);
    _savedPlayerNames.insert(0, preset);
    _enqueueWrite(() => _storage.upsertSavedPlayerName(preset));
  }

  void _recordGamePreset(String name, WinCondition winCondition) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final key = SavedGamePreset.normalizeKey(trimmed);
    final preset = SavedGamePreset(
      name: trimmed,
      winCondition: winCondition,
      lastUsedAt: DateTime.now().toUtc(),
    );
    _savedGamePresets.removeWhere((g) => g.normalizedKey == key);
    _savedGamePresets.insert(0, preset);
    _enqueueWrite(() => _storage.upsertSavedGamePreset(preset));
  }

  /// Returns saved player names not currently in [activeGame], ordered most
  /// recently used first, optionally filtered by [query].
  List<SavedPlayerName> availableSavedPlayerNames({String query = ''}) {
    final activeKeys = _activeGame.players
        .map((p) => SavedPlayerName.normalizeKey(p.name))
        .toSet();
    final normalizedQuery = query.trim().toLowerCase();
    return _savedPlayerNames.where((preset) {
      if (activeKeys.contains(preset.normalizedKey)) return false;
      if (normalizedQuery.isEmpty) return true;
      return preset.normalizedKey.contains(normalizedQuery);
    }).toList(growable: false);
  }

  /// Returns saved game presets excluding the [activeGame]'s title, ordered
  /// most recently used first, optionally filtered by [query].
  List<SavedGamePreset> matchingSavedGamePresets({String query = ''}) {
    final activeKey = SavedGamePreset.normalizeKey(_activeGame.title ?? '');
    final normalizedQuery = query.trim().toLowerCase();
    return _savedGamePresets.where((preset) {
      if (activeKey.isNotEmpty && preset.normalizedKey == activeKey) {
        return false;
      }
      if (normalizedQuery.isEmpty) return true;
      return preset.normalizedKey.contains(normalizedQuery);
    }).toList(growable: false);
  }

  void removeSavedPlayerName(String name) {
    final key = SavedPlayerName.normalizeKey(name);
    final before = _savedPlayerNames.length;
    _savedPlayerNames.removeWhere((p) => p.normalizedKey == key);
    if (_savedPlayerNames.length == before) return;
    _enqueueWrite(() => _storage.deleteSavedPlayerName(key));
    notifyListeners();
  }

  void removeSavedGamePreset(String name) {
    final key = SavedGamePreset.normalizeKey(name);
    final before = _savedGamePresets.length;
    _savedGamePresets.removeWhere((g) => g.normalizedKey == key);
    if (_savedGamePresets.length == before) return;
    _enqueueWrite(() => _storage.deleteSavedGamePreset(key));
    notifyListeners();
  }

  /// Ensures all storage writes execute strictly in order and surfaces errors
  /// without crashing the UI.
  void _enqueueWrite(Future<void> Function() action) {
    _writeQueue = _writeQueue.then((_) async {
      try {
        await action();
      } catch (e) {
        debugPrint('Storage write failed: $e');
        saveError.value = 'Could not save changes to device storage.';
      }
    });
  }

  /// Waits for all queued storage writes to settle (primarily for tests).
  Future<void> flushWrites() => _writeQueue;

  String _nextId(String prefix) {
    _idCounter += 1;
    final micros = DateTime.now().microsecondsSinceEpoch;
    return '${prefix}_${micros}_$_idCounter';
  }

  GameSession _createDefaultGame() {
    final now = DateTime.now().toUtc();
    return GameSession(
      id: _nextId('g'),
      createdAt: now,
      updatedAt: now,
      players: [
        Player(id: _nextId('p'), name: 'Player 1'),
        Player(id: _nextId('p'), name: 'Player 2'),
      ],
      rounds: const [],
    );
  }

  String _normalizeName(String raw, String fallback) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    if (trimmed.length > maxPlayerNameLength) {
      return trimmed.substring(0, maxPlayerNameLength);
    }
    return trimmed;
  }

  void _commitGameUpdate(GameSession updated) {
    _activeGame = updated.copyWith(updatedAt: DateTime.now().toUtc());
    final snapshot = _activeGame;
    _enqueueWrite(() => _storage.saveActiveGame(snapshot));
    notifyListeners();
  }

  void _captureUndoSnapshot({bool includeHistory = false}) {
    _undoSnapshot = _activeGame;
    _undoHistoryChanged = includeHistory;
    _undoHistorySnapshot =
        includeHistory ? List<GameSession>.of(_history) : null;
  }

  GameSession? _archiveGame(
    GameSession game, {
    bool includeCustomSetup = false,
  }) {
    final shouldSave =
        game.hasAnyScores || (includeCustomSetup && game.hasCustomSetup);
    if (!shouldSave) return null;
    _history.removeWhere((g) => g.id == game.id);
    _history.insert(0, game);
    return game;
  }

  // ---------------------------------------------------------------------------
  // Game metadata & players
  // ---------------------------------------------------------------------------

  void setGameTitle(String? title) {
    final trimmed = title?.trim() ?? '';
    if (trimmed.isEmpty) {
      _commitGameUpdate(_activeGame.copyWith(clearTitle: true));
      return;
    }
    final clamped = trimmed.length > maxGameTitleLength
        ? trimmed.substring(0, maxGameTitleLength)
        : trimmed;
    final key = SavedGamePreset.normalizeKey(clamped);
    SavedGamePreset? matched;
    for (final preset in _savedGamePresets) {
      if (preset.normalizedKey == key) {
        matched = preset;
        break;
      }
    }
    final appliedWinCondition =
        matched?.winCondition ?? _activeGame.winCondition;
    _recordGamePreset(clamped, appliedWinCondition);
    _commitGameUpdate(
      _activeGame.copyWith(
        title: clamped,
        winCondition: appliedWinCondition,
      ),
    );
  }

  void toggleWinCondition() {
    final next = _activeGame.winCondition == WinCondition.highWins
        ? WinCondition.lowWins
        : WinCondition.highWins;
    final currentTitle = _activeGame.title?.trim();
    if (currentTitle != null && currentTitle.isNotEmpty) {
      _recordGamePreset(currentTitle, next);
    }
    _commitGameUpdate(_activeGame.copyWith(winCondition: next));
  }

  Player addPlayer(String name) {
    final nextNumber = _activeGame.players.length + 1;
    final normalizedName = _normalizeName(name, 'Player $nextNumber');
    final player = Player(
      id: _nextId('p'),
      name: normalizedName,
    );
    _recordPlayerName(normalizedName);
    _commitGameUpdate(
      _activeGame.copyWith(
        players: [..._activeGame.players, player],
      ),
    );
    return player;
  }

  void renamePlayer(String playerId, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final clamped = trimmed.length > maxPlayerNameLength
        ? trimmed.substring(0, maxPlayerNameLength)
        : trimmed;
    final updatedPlayers = _activeGame.players
        .map((p) => p.id == playerId ? p.copyWith(name: clamped) : p)
        .toList(growable: false);
    _recordPlayerName(clamped);
    _commitGameUpdate(_activeGame.copyWith(players: updatedPlayers));
  }

  void reorderPlayer(int oldIndex, int newIndex) {
    final players = List<Player>.of(_activeGame.players);
    if (oldIndex < 0 ||
        oldIndex >= players.length ||
        newIndex < 0 ||
        newIndex >= players.length ||
        oldIndex == newIndex) {
      return;
    }

    final moved = players.removeAt(oldIndex);
    players.insert(newIndex, moved);

    _commitGameUpdate(_activeGame.copyWith(players: players));
  }

  bool removePlayer(String playerId) {
    final players = _activeGame.players;
    if (players.length <= 1) return false;
    final removeIndex = players.indexWhere((p) => p.id == playerId);
    if (removeIndex < 0) return false;

    _captureUndoSnapshot();

    final updatedPlayers =
        players.where((p) => p.id != playerId).toList(growable: false);
    final updatedRounds = _activeGame.rounds
        .map((r) => r.withoutPlayer(playerId))
        .toList(growable: false);

    _commitGameUpdate(
      _activeGame.copyWith(
        players: updatedPlayers,
        rounds: updatedRounds,
      ),
    );
    return true;
  }

  /// Returns the index of the first player without a score in [roundIndex],
  /// or `null` if every player already has a score.
  int? firstBlankPlayerIndexInRound(int roundIndex) {
    if (roundIndex < 0 || roundIndex >= _activeGame.rounds.length) return null;
    final round = _activeGame.rounds[roundIndex];
    for (var i = 0; i < _activeGame.players.length; i++) {
      if (round.entryFor(_activeGame.players[i].id).isEmpty) {
        return i;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Rounds & scores
  // ---------------------------------------------------------------------------

  /// Returns the index of an incomplete trailing round, or appends a new one.
  int ensureActiveRound() {
    if (_activeGame.rounds.isNotEmpty && _activeGame.hasIncompleteLastRound) {
      return _activeGame.rounds.length - 1;
    }
    return appendRound();
  }

  int appendRound() {
    final newRound = Round(id: _nextId('r'));
    final updatedRounds = [..._activeGame.rounds, newRound];
    _commitGameUpdate(_activeGame.copyWith(rounds: updatedRounds));
    return updatedRounds.length - 1;
  }

  void setScore({
    required int roundIndex,
    required String playerId,
    required ScoreEntry entry,
    bool recordUndo = false,
  }) {
    if (roundIndex < 0 || roundIndex >= _activeGame.rounds.length) return;
    final updatedRounds = List<Round>.of(_activeGame.rounds);
    final updatedRound = updatedRounds[roundIndex].withScore(playerId, entry);
    if (updatedRound == updatedRounds[roundIndex]) return;
    if (recordUndo) {
      _captureUndoSnapshot();
    }
    updatedRounds[roundIndex] = updatedRound;
    _commitGameUpdate(_activeGame.copyWith(rounds: updatedRounds));
  }

  void setRoundLabel(int roundIndex, String? label) {
    if (roundIndex < 0 || roundIndex >= _activeGame.rounds.length) return;
    final trimmed = label?.trim() ?? '';
    final updatedRounds = List<Round>.of(_activeGame.rounds);
    if (trimmed.isEmpty) {
      updatedRounds[roundIndex] =
          updatedRounds[roundIndex].copyWith(clearLabel: true);
    } else {
      final clamped = trimmed.length > maxRoundLabelLength
          ? trimmed.substring(0, maxRoundLabelLength)
          : trimmed;
      updatedRounds[roundIndex] =
          updatedRounds[roundIndex].copyWith(label: clamped);
    }
    _commitGameUpdate(_activeGame.copyWith(rounds: updatedRounds));
  }

  void deleteRound(int roundIndex) {
    if (roundIndex < 0 || roundIndex >= _activeGame.rounds.length) return;
    _captureUndoSnapshot();
    final updatedRounds = List<Round>.of(_activeGame.rounds)
      ..removeAt(roundIndex);
    _commitGameUpdate(_activeGame.copyWith(rounds: updatedRounds));
  }

  void pruneEmptyTrailingRound({int? keepRoundIndex}) {
    final rounds = _activeGame.rounds;
    if (rounds.isEmpty) return;
    final playerIds =
        _activeGame.players.map((p) => p.id).toList(growable: false);
    final updatedRounds = List<Round>.of(rounds);
    var changed = false;
    while (updatedRounds.isNotEmpty) {
      if (keepRoundIndex != null && updatedRounds.length - 1 <= keepRoundIndex) {
        break;
      }
      final last = updatedRounds.last;
      final hasLabel = last.label != null && last.label!.trim().isNotEmpty;
      if (!last.hasAnyScore(playerIds) && !hasLabel) {
        updatedRounds.removeLast();
        changed = true;
      } else {
        break;
      }
    }
    if (changed) {
      _commitGameUpdate(_activeGame.copyWith(rounds: updatedRounds));
    }
  }

  // ---------------------------------------------------------------------------
  // Reset, history & undo
  // ---------------------------------------------------------------------------

  void clearScoresKeepPlayers() {
    _captureUndoSnapshot(includeHistory: true);
    final archived = _archiveGame(_activeGame);

    final now = DateTime.now().toUtc();
    _activeGame = GameSession(
      id: _nextId('g'),
      title: _activeGame.title,
      createdAt: now,
      updatedAt: now,
      players: _activeGame.players,
      rounds: const [],
      winCondition: _activeGame.winCondition,
    );
    final activeSnapshot = _activeGame;
    _enqueueWrite(() async {
      if (archived != null) {
        await _storage.upsertHistoryGame(archived);
      }
      await _storage.saveActiveGame(activeSnapshot);
    });
    notifyListeners();
  }

  void startNewBlankGame() {
    _captureUndoSnapshot(includeHistory: true);
    final archived = _archiveGame(_activeGame, includeCustomSetup: true);
    _activeGame = _createDefaultGame();
    final activeSnapshot = _activeGame;
    _enqueueWrite(() async {
      if (archived != null) {
        await _storage.upsertHistoryGame(archived);
      }
      await _storage.saveActiveGame(activeSnapshot);
    });
    notifyListeners();
  }

  /// Switches to an archived game from history.
  ///
  /// Returns `true` if the previous active game was auto-saved to history.
  bool resumeFromHistory(String gameId) {
    final index = _history.indexWhere((g) => g.id == gameId);
    if (index < 0) return false;

    _captureUndoSnapshot(includeHistory: true);
    final previous = _activeGame;
    final target = _history.removeAt(index);
    final archived = _archiveGame(previous, includeCustomSetup: true);
    _activeGame = target.copyWith(updatedAt: DateTime.now().toUtc());
    final activeSnapshot = _activeGame;
    _enqueueWrite(() async {
      await _storage.deleteHistoryGame(target.id);
      if (archived != null) {
        await _storage.upsertHistoryGame(archived);
      }
      await _storage.saveActiveGame(activeSnapshot);
    });
    notifyListeners();
    return archived != null;
  }

  void deleteFromHistory(String gameId) {
    final exists = _history.any((g) => g.id == gameId);
    if (!exists) return;
    _captureUndoSnapshot(includeHistory: true);
    _history.removeWhere((g) => g.id == gameId);
    _enqueueWrite(() => _storage.deleteHistoryGame(gameId));
    notifyListeners();
  }

  void clearHistory() {
    if (_history.isEmpty) return;
    _captureUndoSnapshot(includeHistory: true);
    _history.clear();
    _enqueueWrite(_storage.clearHistory);
    notifyListeners();
  }

  void undoLastDestructiveAction() {
    if (_undoSnapshot == null) return;
    _activeGame = _undoSnapshot!;
    final activeSnapshot = _activeGame;
    final restoreHistory = _undoHistoryChanged && _undoHistorySnapshot != null;
    if (restoreHistory) {
      _history = List<GameSession>.of(_undoHistorySnapshot!);
    }
    final historySnapshot =
        restoreHistory ? List<GameSession>.of(_history) : null;
    _undoSnapshot = null;
    _undoHistorySnapshot = null;
    _undoHistoryChanged = false;
    _enqueueWrite(() async {
      if (historySnapshot != null) {
        await _storage.saveHistory(historySnapshot);
      }
      await _storage.saveActiveGame(activeSnapshot);
    });
    notifyListeners();
  }

  void clearUndo() {
    _undoSnapshot = null;
    _undoHistorySnapshot = null;
    _undoHistoryChanged = false;
  }

  // ---------------------------------------------------------------------------
  // Preferences & wakelock
  // ---------------------------------------------------------------------------

  Future<void> toggleWakelock() async {
    _keepScreenAwake = !_keepScreenAwake;
    final enabled = _keepScreenAwake;
    notifyListeners();
    _enqueueWrite(() => _storage.saveWakelockEnabled(enabled));
    await _wakelock.setEnabled(enabled);
  }

  Future<void> reassertWakelock() async {
    if (_keepScreenAwake) {
      await _wakelock.setEnabled(true);
    }
  }
}
