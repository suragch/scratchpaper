import 'package:flutter_test/flutter_test.dart';
import 'package:scratchpaper/models/game_session.dart';
import 'package:scratchpaper/models/player.dart';
import 'package:scratchpaper/models/saved_game_preset.dart';
import 'package:scratchpaper/models/saved_player_name.dart';
import 'package:scratchpaper/models/score_entry.dart';
import 'package:scratchpaper/models/win_condition.dart';
import 'package:scratchpaper/services/storage_service.dart';
import 'package:scratchpaper/services/wakelock_service.dart';
import 'package:scratchpaper/state/game_controller.dart';

class InMemoryStorageService implements StorageService {
  GameSession? activeGame;
  List<GameSession> history = [];
  List<SavedPlayerName> savedPlayers = [];
  List<SavedGamePreset> savedGames = [];
  bool presetsSeeded = false;
  bool wakelockEnabled = true;
  bool corruptActiveGame = false;
  bool throwOnSave = false;

  @override
  bool get hadCorruptActiveGame => corruptActiveGame;

  @override
  GameSession? loadActiveGame() => activeGame;

  @override
  Future<void> saveActiveGame(GameSession game) async {
    if (throwOnSave) throw Exception('disk full');
    activeGame = game;
  }

  @override
  List<GameSession> loadHistory() => List.of(history);

  @override
  Future<void> saveHistory(List<GameSession> games) async {
    if (throwOnSave) throw Exception('disk full');
    history = List.of(games);
  }

  @override
  Future<void> upsertHistoryGame(GameSession game) async {
    if (throwOnSave) throw Exception('disk full');
    history.removeWhere((g) => g.id == game.id);
    history.insert(0, game);
  }

  @override
  Future<void> deleteHistoryGame(String gameId) async {
    if (throwOnSave) throw Exception('disk full');
    history.removeWhere((g) => g.id == gameId);
  }

  @override
  Future<void> clearHistory() async {
    if (throwOnSave) throw Exception('disk full');
    history.clear();
  }

  @override
  List<SavedPlayerName> loadSavedPlayerNames() => List.of(savedPlayers);

  @override
  Future<void> upsertSavedPlayerName(SavedPlayerName preset) async {
    if (throwOnSave) throw Exception('disk full');
    savedPlayers.removeWhere((p) => p.normalizedKey == preset.normalizedKey);
    savedPlayers.insert(0, preset);
  }

  @override
  Future<void> deleteSavedPlayerName(String normalizedKey) async {
    if (throwOnSave) throw Exception('disk full');
    savedPlayers.removeWhere((p) => p.normalizedKey == normalizedKey);
  }

  @override
  List<SavedGamePreset> loadSavedGamePresets() => List.of(savedGames);

  @override
  Future<void> upsertSavedGamePreset(SavedGamePreset preset) async {
    if (throwOnSave) throw Exception('disk full');
    savedGames.removeWhere((g) => g.normalizedKey == preset.normalizedKey);
    savedGames.insert(0, preset);
  }

  @override
  Future<void> deleteSavedGamePreset(String normalizedKey) async {
    if (throwOnSave) throw Exception('disk full');
    savedGames.removeWhere((g) => g.normalizedKey == normalizedKey);
  }

  @override
  bool loadPresetsSeeded() => presetsSeeded;

  @override
  Future<void> savePresetsSeeded(bool seeded) async {
    if (throwOnSave) throw Exception('disk full');
    presetsSeeded = seeded;
  }

  @override
  bool loadWakelockEnabled() => wakelockEnabled;

  @override
  Future<void> saveWakelockEnabled(bool enabled) async {
    if (throwOnSave) throw Exception('disk full');
    wakelockEnabled = enabled;
  }
}

class FakeWakelockService implements WakelockService {
  bool? lastEnabled;

  @override
  Future<void> setEnabled(bool enabled) async {
    lastEnabled = enabled;
  }
}

void main() {
  group('GameController', () {
    late InMemoryStorageService storage;
    late FakeWakelockService wakelock;
    late GameController controller;

    setUp(() async {
      storage = InMemoryStorageService();
      wakelock = FakeWakelockService();
      controller = GameController(storage: storage, wakelock: wakelock);
      await controller.initialize();
    });

    tearDown(() {
      controller.dispose();
    });

    test('initializes with 2 default players and wakelock enabled', () {
      expect(controller.activeGame.players.length, 2);
      expect(controller.activeGame.players[0].name, 'Player 1');
      expect(controller.activeGame.players[1].name, 'Player 2');
      expect(controller.keepScreenAwake, isTrue);
      expect(wakelock.lastEnabled, isTrue);
    });

    test('add, rename, reorder, and remove players work safely', () {
      final p3 = controller.addPlayer('Sam');
      expect(controller.activeGame.players.length, 3);
      expect(controller.activeGame.players[2].name, 'Sam');

      controller.renamePlayer(p3.id, 'Samuel');
      expect(controller.activeGame.players[2].name, 'Samuel');

      controller.reorderPlayer(2, 1);
      expect(controller.activeGame.players[1].id, p3.id);

      expect(controller.removePlayer(p3.id), isTrue);
      expect(controller.activeGame.players.length, 2);

      final p2Id = controller.activeGame.players[1].id;
      expect(controller.removePlayer(p2Id), isTrue);

      final lastId = controller.activeGame.players.first.id;
      expect(controller.removePlayer(lastId), isFalse);
      expect(controller.activeGame.players.length, 1);
    });

    test('clearScoresKeepPlayers archives game and supports undo', () {
      final p1 = controller.activeGame.players[0];
      final p2 = controller.activeGame.players[1];
      controller.toggleWinCondition();
      expect(controller.activeGame.winCondition, WinCondition.lowWins);

      final r0 = controller.appendRound();
      controller.setScore(roundIndex: r0, playerId: p1.id, entry: ScoreEntry([10]));
      controller.setScore(roundIndex: r0, playerId: p2.id, entry: ScoreEntry([25]));
      final beforeClear = controller.activeGame;

      controller.clearScoresKeepPlayers();

      expect(controller.history.length, 1);
      expect(controller.history.first.id, beforeClear.id);
      expect(controller.activeGame.rounds, isEmpty);
      expect(controller.activeGame.players, beforeClear.players);
      expect(controller.activeGame.winCondition, WinCondition.lowWins);
      expect(controller.canUndo, isTrue);

      controller.undoLastDestructiveAction();
      expect(controller.activeGame, beforeClear);
      expect(controller.history, isEmpty);
      expect(controller.canUndo, isFalse);
    });

    test('pruneEmptyTrailingRound removes blank rows but preserves explicit [0]', () {
      final p1 = controller.activeGame.players[0];
      final r0 = controller.appendRound();
      controller.setScore(roundIndex: r0, playerId: p1.id, entry: ScoreEntry([0]));
      controller.appendRound(); // completely blank trailing round

      controller.pruneEmptyTrailingRound();
      expect(controller.activeGame.rounds.length, 1);
      expect(controller.activeGame.rounds.first.entryFor(p1.id), ScoreEntry([0]));
    });

    test('pruneEmptyTrailingRound with keepRoundIndex only prunes rounds after it', () {
      controller.appendRound(); // blank r0
      controller.appendRound(); // blank r1
      controller.appendRound(); // blank r2

      controller.pruneEmptyTrailingRound(keepRoundIndex: 1);
      expect(controller.activeGame.rounds.length, 2);

      controller.pruneEmptyTrailingRound(keepRoundIndex: 0);
      expect(controller.activeGame.rounds.length, 1);

      controller.pruneEmptyTrailingRound();
      expect(controller.activeGame.rounds, isEmpty);
    });

    test('resumeFromHistory saves current scored game and supports undo', () {
      final p1 = controller.activeGame.players[0];
      final r0 = controller.appendRound();
      controller.setScore(roundIndex: r0, playerId: p1.id, entry: ScoreEntry([15]));
      final gameA = controller.activeGame;

      // Clear scores to archive Game A, then play Game B.
      controller.clearScoresKeepPlayers();
      final rB = controller.appendRound();
      controller.setScore(
        roundIndex: rB,
        playerId: controller.activeGame.players[0].id,
        entry: ScoreEntry([40]),
      );
      final gameB = controller.activeGame;

      // Resume Game A from history -> Game B must be auto-saved in history.
      final savedPrevious = controller.resumeFromHistory(gameA.id);
      expect(savedPrevious, isTrue);
      expect(controller.activeGame.id, gameA.id);
      expect(controller.history.any((g) => g.id == gameB.id), isTrue);
      expect(
        controller.history.firstWhere((g) => g.id == gameB.id).totalForPlayer(
              gameB.players[0].id,
            ),
        40,
      );

      // Undo restores Game B as active and Game A back into history.
      controller.undoLastDestructiveAction();
      expect(controller.activeGame.id, gameB.id);
      expect(controller.history.any((g) => g.id == gameA.id), isTrue);
    });

    test('resumeFromHistory saves custom setup without scores, skips untouched default', () {
      final p1 = controller.activeGame.players[0];
      final r0 = controller.appendRound();
      controller.setScore(roundIndex: r0, playerId: p1.id, entry: ScoreEntry([10]));
      final scoredGame = controller.activeGame;

      // Start fresh (untouched default blank game) -> switching should not save it.
      controller.startNewBlankGame();
      final untouchedGameId = controller.activeGame.id;
      final savedUntouched = controller.resumeFromHistory(scoredGame.id);
      expect(savedUntouched, isFalse);
      expect(controller.history.any((g) => g.id == untouchedGameId), isFalse);

      // Clear & rename player (no scores yet) -> switching should still save it.
      controller.clearScoresKeepPlayers();
      controller.renamePlayer(controller.activeGame.players[0].id, 'Alice');
      final customSetupGame = controller.activeGame;
      final savedCustom = controller.resumeFromHistory(scoredGame.id);
      expect(savedCustom, isTrue);
      expect(controller.history.any((g) => g.id == customSetupGame.id), isTrue);
    });

    test('removePlayer supports undo and restores player scores', () {
      final p1 = controller.activeGame.players[0];
      final r0 = controller.appendRound();
      controller.setScore(roundIndex: r0, playerId: p1.id, entry: ScoreEntry([33]));
      final beforeRemove = controller.activeGame;

      expect(controller.removePlayer(p1.id), isTrue);
      expect(controller.activeGame.players.length, 1);
      expect(controller.canUndo, isTrue);

      controller.undoLastDestructiveAction();
      expect(controller.activeGame, beforeRemove);
    });

    test('history keeps more than 50 games without dropping older entries', () {
      for (var i = 0; i < 65; i++) {
        final p1 = controller.activeGame.players[0];
        final r0 = controller.appendRound();
        controller.setScore(
          roundIndex: r0,
          playerId: p1.id,
          entry: ScoreEntry([i + 1]),
        );
        controller.clearScoresKeepPlayers();
      }
      expect(controller.history.length, 65);
    });

    test('clearHistory removes all history and supports undo', () async {
      final p1 = controller.activeGame.players[0];
      final r0 = controller.appendRound();
      controller.setScore(roundIndex: r0, playerId: p1.id, entry: ScoreEntry([12]));
      controller.clearScoresKeepPlayers();
      expect(controller.history.length, 1);

      controller.clearHistory();
      expect(controller.history, isEmpty);
      await controller.flushWrites();
      expect(storage.history, isEmpty);

      controller.undoLastDestructiveAction();
      expect(controller.history.length, 1);
      await controller.flushWrites();
      expect(storage.history.length, 1);
    });

    test('storage write failure surfaces saveError without crashing', () async {
      storage.throwOnSave = true;
      controller.addPlayer('Oops');
      await controller.flushWrites();

      expect(controller.saveError.value, isNotNull);
      controller.clearSaveError();
      expect(controller.saveError.value, isNull);
    });

    test('corrupt active game sets one-shot startup notice', () async {
      final corruptStorage = InMemoryStorageService()..corruptActiveGame = true;
      final c = GameController(storage: corruptStorage, wakelock: wakelock);
      await c.initialize();

      expect(c.consumeStartupNotice(), isNotNull);
      expect(c.consumeStartupNotice(), isNull);
      c.dispose();
    });

    test('setScore with recordUndo restores cleared multi-term cell', () {
      final p1 = controller.activeGame.players[0];
      final r0 = controller.appendRound();
      controller.setScore(
        roundIndex: r0,
        playerId: p1.id,
        entry: ScoreEntry([10, 5, 2]),
      );

      controller.setScore(
        roundIndex: r0,
        playerId: p1.id,
        entry: const ScoreEntry.empty(),
        recordUndo: true,
      );
      expect(controller.activeGame.rounds.first.entryFor(p1.id).isEmpty, isTrue);

      controller.undoLastDestructiveAction();
      expect(
        controller.activeGame.rounds.first.entryFor(p1.id),
        ScoreEntry([10, 5, 2]),
      );
    });

    test('records custom player names in MRU order and ignores defaults', () {
      controller.addPlayer(''); // becomes Player 3 -> ignored
      controller.addPlayer('Alice');
      controller.addPlayer('Bob');
      controller.renamePlayer(controller.activeGame.players.first.id, 'alice');

      expect(
        controller.savedPlayerNames.map((p) => p.name).toList(),
        ['alice', 'Bob'],
      );
    });

    test('availableSavedPlayerNames hides active players and filters by query',
        () {
      controller.addPlayer('Alice');
      controller.addPlayer('Bob');
      controller.addPlayer('Alan');
      controller.startNewBlankGame();

      expect(
        controller.availableSavedPlayerNames().map((p) => p.name).toList(),
        ['Alan', 'Bob', 'Alice'],
      );
      expect(
        controller
            .availableSavedPlayerNames(query: 'al')
            .map((p) => p.name)
            .toList(),
        ['Alan', 'Alice'],
      );

      controller.addPlayer('Alan');
      expect(
        controller.availableSavedPlayerNames().map((p) => p.name).toList(),
        ['Bob', 'Alice'],
      );
    });

    test('remembers game win condition and applies on case-insensitive match',
        () async {
      controller.setGameTitle('Hearts');
      expect(controller.activeGame.winCondition, WinCondition.highWins);
      controller.toggleWinCondition();
      expect(controller.activeGame.winCondition, WinCondition.lowWins);

      // Start fresh (resets to highWins) and clear history.
      controller.startNewBlankGame();
      controller.clearHistory();
      expect(controller.activeGame.winCondition, WinCondition.highWins);

      // Saved preset survives clearing history.
      expect(controller.savedGamePresets.length, 1);
      expect(controller.savedGamePresets.first.name, 'Hearts');
      expect(controller.savedGamePresets.first.winCondition, WinCondition.lowWins);

      // Typing lowercase match applies remembered lowWins automatically.
      controller.setGameTitle('hearts');
      expect(controller.activeGame.title, 'hearts');
      expect(controller.activeGame.winCondition, WinCondition.lowWins);
    });

    test('matchingSavedGamePresets excludes active game title and filters by query',
        () {
      controller.setGameTitle('Spades');
      controller.setGameTitle('Hearts');
      controller.setGameTitle('Go Fish');

      // Active game title ('Go Fish') is excluded case-insensitively.
      expect(
        controller.matchingSavedGamePresets().map((g) => g.name).toList(),
        ['Hearts', 'Spades'],
      );
      expect(
        controller
            .matchingSavedGamePresets(query: 'hea')
            .map((g) => g.name)
            .toList(),
        ['Hearts'],
      );

      controller.setGameTitle('  hearts  ');
      expect(
        controller.matchingSavedGamePresets().map((g) => g.name).toList(),
        ['Go Fish', 'Spades'],
      );
    });

    test(
        'seeds presets once from existing history/active game without resurrecting deleted items',
        () async {
      final seededStorage = InMemoryStorageService();
      final older = GameSession(
        id: 'g1',
        title: 'Hearts',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
        winCondition: WinCondition.highWins,
        players: const [
          Player(id: 'p1', name: 'Alice'),
          Player(id: 'p2', name: 'Player 2'),
        ],
        rounds: const [],
      );
      final newer = GameSession(
        id: 'g2',
        title: 'Hearts',
        createdAt: DateTime.utc(2026, 2, 1),
        updatedAt: DateTime.utc(2026, 2, 1),
        winCondition: WinCondition.lowWins,
        players: const [
          Player(id: 'p3', name: 'Bob'),
          Player(id: 'p4', name: 'Player 1'),
        ],
        rounds: const [],
      );
      final active = GameSession(
        id: 'g3',
        title: 'Rummy',
        createdAt: DateTime.utc(2026, 3, 1),
        updatedAt: DateTime.utc(2026, 3, 1),
        winCondition: WinCondition.highWins,
        players: const [
          Player(id: 'p5', name: 'Carol'),
        ],
        rounds: const [],
      );
      seededStorage
        ..history = [newer, older]
        ..activeGame = active;

      final c1 = GameController(storage: seededStorage, wakelock: wakelock);
      await c1.initialize();
      await c1.flushWrites();

      expect(
        c1.savedPlayerNames.map((p) => p.name).toList(),
        ['Carol', 'Bob', 'Alice'],
      );
      expect(
        c1.savedGamePresets.map((g) => (g.name, g.winCondition)).toList(),
        [('Rummy', WinCondition.highWins), ('Hearts', WinCondition.lowWins)],
      );
      expect(seededStorage.presetsSeeded, isTrue);

      // Delete Alice & Hearts, then re-initialize -> must not resurrect.
      c1.removeSavedPlayerName('Alice');
      c1.removeSavedGamePreset('Hearts');
      await c1.flushWrites();
      c1.dispose();

      final c2 = GameController(storage: seededStorage, wakelock: wakelock);
      await c2.initialize();
      expect(
        c2.savedPlayerNames.map((p) => p.name).toList(),
        ['Carol', 'Bob'],
      );
      expect(
        c2.savedGamePresets.map((g) => g.name).toList(),
        ['Rummy'],
      );
      c2.dispose();
    });
  });
}
