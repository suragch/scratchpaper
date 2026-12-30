import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scratchpaper/app/theme.dart';
import 'package:scratchpaper/ui/scorepad/scorepad_screen.dart';
import 'package:scratchpaper/models/game_session.dart';
import 'package:scratchpaper/models/player.dart';
import 'package:scratchpaper/models/round.dart';
import 'package:scratchpaper/models/saved_game_preset.dart';
import 'package:scratchpaper/models/saved_player_name.dart';
import 'package:scratchpaper/models/score_entry.dart';
import 'package:scratchpaper/models/win_condition.dart';
import 'package:scratchpaper/services/storage_service.dart';
import 'package:scratchpaper/services/wakelock_service.dart';
import 'package:scratchpaper/state/game_controller.dart';
import 'package:scratchpaper/ui/keypad/keypad_grid.dart';

class _InMemoryStorage implements StorageService {
  GameSession? activeGame;
  List<GameSession> history = [];
  List<SavedPlayerName> savedPlayers = [];
  List<SavedGamePreset> savedGames = [];
  bool presetsSeeded = true;
  bool wakelockEnabled = true;

  @override
  bool get hadCorruptActiveGame => false;

  @override
  GameSession? loadActiveGame() => activeGame;

  @override
  Future<void> saveActiveGame(GameSession game) async {
    activeGame = game;
  }

  @override
  List<GameSession> loadHistory() => List.of(history);

  @override
  Future<void> saveHistory(List<GameSession> games) async {
    history = List.of(games);
  }

  @override
  Future<void> upsertHistoryGame(GameSession game) async {
    history.removeWhere((g) => g.id == game.id);
    history.insert(0, game);
  }

  @override
  Future<void> deleteHistoryGame(String gameId) async {
    history.removeWhere((g) => g.id == gameId);
  }

  @override
  Future<void> clearHistory() async {
    history.clear();
  }

  @override
  List<SavedPlayerName> loadSavedPlayerNames() => List.of(savedPlayers);

  @override
  Future<void> upsertSavedPlayerName(SavedPlayerName preset) async {
    savedPlayers.removeWhere((p) => p.normalizedKey == preset.normalizedKey);
    savedPlayers.insert(0, preset);
  }

  @override
  Future<void> deleteSavedPlayerName(String normalizedKey) async {
    savedPlayers.removeWhere((p) => p.normalizedKey == normalizedKey);
  }

  @override
  List<SavedGamePreset> loadSavedGamePresets() => List.of(savedGames);

  @override
  Future<void> upsertSavedGamePreset(SavedGamePreset preset) async {
    savedGames.removeWhere((g) => g.normalizedKey == preset.normalizedKey);
    savedGames.insert(0, preset);
  }

  @override
  Future<void> deleteSavedGamePreset(String normalizedKey) async {
    savedGames.removeWhere((g) => g.normalizedKey == normalizedKey);
  }

  @override
  bool loadPresetsSeeded() => presetsSeeded;

  @override
  Future<void> savePresetsSeeded(bool seeded) async {
    presetsSeeded = seeded;
  }

  @override
  bool loadWakelockEnabled() => wakelockEnabled;

  @override
  Future<void> saveWakelockEnabled(bool enabled) async {
    wakelockEnabled = enabled;
  }
}

class _NoopWakelock implements WakelockService {
  @override
  Future<void> setEnabled(bool enabled) async {}
}

class _DeviceSpec {
  const _DeviceSpec({
    required this.name,
    required this.logicalSize,
    required this.pixelRatio,
    required this.padding,
  });

  final String name;
  final Size logicalSize;
  final double pixelRatio;
  final EdgeInsets padding;
}

const List<_DeviceSpec> _devices = [
  _DeviceSpec(
    name: 'ios_phone',
    logicalSize: Size(402, 874),
    pixelRatio: 3.0,
    padding: EdgeInsets.only(top: 59, bottom: 28),
  ),
  _DeviceSpec(
    name: 'android_phone',
    logicalSize: Size(412, 732),
    pixelRatio: 2.625,
    padding: EdgeInsets.only(top: 38, bottom: 20),
  ),
  _DeviceSpec(
    name: 'ios_duo_outer',
    logicalSize: Size(466, 678),
    pixelRatio: 3.0,
    padding: EdgeInsets.only(top: 46, bottom: 22),
  ),
  _DeviceSpec(
    name: 'ipad_13',
    logicalSize: Size(688, 917),
    pixelRatio: 3.0,
    padding: EdgeInsets.only(top: 32, bottom: 20),
  ),
  _DeviceSpec(
    name: 'android_tablet_7in',
    logicalSize: Size(540, 960),
    pixelRatio: 2.0,
    padding: EdgeInsets.only(top: 32, bottom: 18),
  ),
  _DeviceSpec(
    name: 'android_tablet_10in',
    logicalSize: Size(720, 1280),
    pixelRatio: 2.0,
    padding: EdgeInsets.only(top: 32, bottom: 20),
  ),
];

Directory _findMaterialFontsDir() {
  final candidates = <String>[];

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    candidates.add('$flutterRoot/bin/cache/artifacts/material_fonts');
  }

  // Walk up from the running dart/flutter_tester executable.
  var current = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    candidates.add('${current.path}/artifacts/material_fonts');
    candidates.add('${current.path}/cache/artifacts/material_fonts');
    candidates.add('${current.path}/bin/cache/artifacts/material_fonts');
    final parent = current.parent;
    if (parent.path == current.path) break;
    current = parent;
  }

  // Common fallback on this machine.
  candidates.add(
    '/Users/suragch/Dev/flutter/bin/cache/artifacts/material_fonts',
  );

  for (final path in candidates) {
    final dir = Directory(path);
    if (dir.existsSync() &&
        File('${dir.path}/Roboto-Regular.ttf').existsSync()) {
      return dir;
    }
  }
  throw StateError(
    'Could not locate Flutter material_fonts directory. Searched:\n${candidates.join('\n')}',
  );
}

Future<ByteData> _readFontBytes(File file) async {
  final bytes = await file.readAsBytes();
  return ByteData.view(bytes.buffer);
}

Future<void> _loadFonts() async {
  final fontsDir = _findMaterialFontsDir();

  Future<void> register(String family, List<String> fileNames) async {
    final loader = FontLoader(family);
    for (final name in fileNames) {
      final f = File('${fontsDir.path}/$name');
      if (f.existsSync()) {
        loader.addFont(_readFontBytes(f));
      }
    }
    await loader.load();
  }

  final robotoFiles = [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Black.ttf',
    'Roboto-Italic.ttf',
    'Roboto-MediumItalic.ttf',
    'Roboto-BoldItalic.ttf',
  ];

  // Register Roboto under both 'Roboto' and Flutter's test/iOS fallback names
  // so Material widgets never fall back to Ahem rectangles.
  await register('Roboto', robotoFiles);
  await register('MaterialIcons', ['MaterialIcons-Regular.otf']);

  // Load SFNS.ttf as a symbol/arrow fallback so glyphs like '→' (U+2192)
  // render crisply instead of missing-glyph boxes.
  final sfns = File('/System/Library/Fonts/SFNS.ttf');
  if (sfns.existsSync()) {
    final fallbackLoader = FontLoader('ScratchPaperFallback')
      ..addFont(_readFontBytes(sfns));
    await fallbackLoader.load();
  }
  final arial = File('/System/Library/Fonts/Supplemental/Arial.ttf');
  if (arial.existsSync()) {
    final fallbackLoader = FontLoader('ArialFallback')
      ..addFont(_readFontBytes(arial));
    await fallbackLoader.load();
  }
}

List<Player> _players() => const [
      Player(id: 'p_joel', name: 'Joel'),
      Player(id: 'p_may', name: 'May'),
      Player(id: 'p_sam', name: 'Sam'),
      Player(id: 'p_dave', name: 'Dave'),
    ];

GameSession _buildRummyGame() {
  final created = DateTime.utc(2026, 12, 28, 20, 0);
  final updated = DateTime.utc(2026, 12, 28, 21, 15);
  return GameSession(
    id: 'g_rummy',
    title: 'Rummy',
    createdAt: created,
    updatedAt: updated,
    winCondition: WinCondition.highWins,
    players: _players(),
    rounds: [
      Round(
        id: 'r1',
        scores: {
          'p_joel': ScoreEntry(const [25, 15]),
          'p_may': ScoreEntry(const [30]),
          'p_sam': ScoreEntry(const [10, 15]),
          'p_dave': ScoreEntry(const [20]),
        },
      ),
      Round(
        id: 'r2',
        scores: {
          'p_joel': ScoreEntry(const [35]),
          'p_may': ScoreEntry(const [25, 20]),
          'p_sam': ScoreEntry(const [15]),
          'p_dave': ScoreEntry(const [30, 10]),
        },
      ),
      Round(
        id: 'r3',
        scores: {
          'p_joel': ScoreEntry(const [45, 10]),
          'p_may': ScoreEntry(const [20]),
          'p_sam': ScoreEntry(const [35, 10]),
          'p_dave': ScoreEntry(const [15]),
        },
      ),
      Round(
        id: 'r4',
        scores: {
          'p_joel': ScoreEntry(const [30, 20]),
          'p_may': ScoreEntry(const [40]),
          'p_sam': ScoreEntry(const [25]),
          'p_dave': ScoreEntry(const [35]),
        },
      ),
      Round(
        id: 'r5',
        scores: {
          'p_joel': ScoreEntry(const [20]),
          'p_may': ScoreEntry(const [35, 15]),
          'p_sam': ScoreEntry(const [30]),
          'p_dave': ScoreEntry(const [25, 5]),
        },
      ),
      Round(
        id: 'r6',
        scores: {
          'p_joel': ScoreEntry(const [40, 15]),
          'p_may': ScoreEntry(const [25]),
          'p_sam': ScoreEntry(const [20, 10]),
          'p_dave': ScoreEntry(const [10]),
        },
      ),
    ],
  );
}

GameSession _buildHeartsGame() {
  final created = DateTime.utc(2026, 12, 26, 19, 30);
  final updated = DateTime.utc(2026, 12, 26, 20, 45);
  return GameSession(
    id: 'g_hearts',
    title: 'Hearts',
    createdAt: created,
    updatedAt: updated,
    winCondition: WinCondition.lowWins,
    players: _players(),
    rounds: [
      Round(
        id: 'h1',
        scores: {
          'p_joel': ScoreEntry(const [4]),
          'p_may': ScoreEntry(const [2]),
          'p_sam': ScoreEntry(const [15]),
          'p_dave': ScoreEntry(const [5]),
        },
      ),
      Round(
        id: 'h2',
        scores: {
          'p_joel': ScoreEntry(const [13]),
          'p_may': ScoreEntry(const [0]),
          'p_sam': ScoreEntry(const [6, 1]),
          'p_dave': ScoreEntry(const [6]),
        },
      ),
      Round(
        id: 'h3',
        scores: {
          'p_joel': ScoreEntry(const [3]),
          'p_may': ScoreEntry(const [5]),
          'p_sam': ScoreEntry(const [13, 2]),
          'p_dave': ScoreEntry(const [3]),
        },
      ),
      Round(
        id: 'h4',
        scores: {
          'p_joel': ScoreEntry(const [10]),
          'p_may': ScoreEntry(const [1]),
          'p_sam': ScoreEntry(const [3]),
          'p_dave': ScoreEntry(const [12]),
        },
      ),
      Round(
        id: 'h5',
        scores: {
          'p_joel': ScoreEntry(const [2]),
          'p_may': ScoreEntry(const [4]),
          'p_sam': ScoreEntry(const [7]),
          'p_dave': ScoreEntry(const [13]),
        },
      ),
      Round(
        id: 'h6',
        scores: {
          'p_joel': ScoreEntry(const [8]),
          'p_may': ScoreEntry(const [3]),
          'p_sam': ScoreEntry(const [2]),
          'p_dave': ScoreEntry(const [13]),
        },
      ),
    ],
  );
}

List<GameSession> _buildHistory() {
  GameSession makeSummary({
    required String id,
    required String title,
    required DateTime date,
    required WinCondition winCondition,
    required List<int> totals,
    required int roundsCount,
  }) {
    final players = _players();
    final rounds = List.generate(
      roundsCount,
      (i) => Round(
        id: '${id}_r$i',
        scores: i == 0
            ? {
                for (var p = 0; p < players.length; p++)
                  players[p].id: ScoreEntry([totals[p]]),
              }
            : const {},
      ),
    );
    return GameSession(
      id: id,
      title: title,
      createdAt: date,
      updatedAt: date,
      winCondition: winCondition,
      players: players,
      rounds: rounds,
    );
  }

  return [
    _buildHeartsGame(),
    makeSummary(
      id: 'g_phase10',
      title: 'Phase 10',
      date: DateTime.utc(2026, 12, 22, 21, 10),
      winCondition: WinCondition.lowWins,
      totals: [220, 245, 260, 195],
      roundsCount: 7,
    ),
    makeSummary(
      id: 'g_golf',
      title: 'Golf',
      date: DateTime.utc(2026, 12, 19, 19, 45),
      winCondition: WinCondition.lowWins,
      totals: [42, 38, 34, 49],
      roundsCount: 9,
    ),
    makeSummary(
      id: 'g_spades',
      title: 'Spades',
      date: DateTime.utc(2026, 12, 15, 22, 0),
      winCondition: WinCondition.highWins,
      totals: [510, 440, 390, 470],
      roundsCount: 6,
    ),
    makeSummary(
      id: 'g_cribbage',
      title: 'Cribbage',
      date: DateTime.utc(2026, 12, 11, 20, 20),
      winCondition: WinCondition.highWins,
      totals: [112, 121, 98, 104],
      roundsCount: 5,
    ),
  ];
}

List<SavedGamePreset> _buildGamePresets() => [
      SavedGamePreset(
        name: 'Rummy',
        winCondition: WinCondition.highWins,
        lastUsedAt: DateTime.utc(2026, 12, 28),
      ),
      SavedGamePreset(
        name: 'Hearts',
        winCondition: WinCondition.lowWins,
        lastUsedAt: DateTime.utc(2026, 12, 26),
      ),
      SavedGamePreset(
        name: 'Phase 10',
        winCondition: WinCondition.lowWins,
        lastUsedAt: DateTime.utc(2026, 12, 22),
      ),
      SavedGamePreset(
        name: 'Golf',
        winCondition: WinCondition.lowWins,
        lastUsedAt: DateTime.utc(2026, 12, 19),
      ),
      SavedGamePreset(
        name: 'Spades',
        winCondition: WinCondition.highWins,
        lastUsedAt: DateTime.utc(2026, 12, 15),
      ),
      SavedGamePreset(
        name: 'Cribbage',
        winCondition: WinCondition.highWins,
        lastUsedAt: DateTime.utc(2026, 12, 11),
      ),
      SavedGamePreset(
        name: 'Uno',
        winCondition: WinCondition.lowWins,
        lastUsedAt: DateTime.utc(2026, 12, 8),
      ),
    ];

List<SavedPlayerName> _buildPlayerPresets() => [
      SavedPlayerName(name: 'Joel', lastUsedAt: DateTime.utc(2026, 12, 28)),
      SavedPlayerName(name: 'May', lastUsedAt: DateTime.utc(2026, 12, 28)),
      SavedPlayerName(name: 'Sam', lastUsedAt: DateTime.utc(2026, 12, 28)),
      SavedPlayerName(name: 'Dave', lastUsedAt: DateTime.utc(2026, 12, 28)),
    ];

Future<void> _saveBoundaryPng(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String outPath,
) async {
  await tester.pumpAndSettle();
  final boundary = boundaryKey.currentContext!.findRenderObject()!
      as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  final file = File(outPath);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes!);
}

ThemeData _buildCaptureTheme() {
  final base = buildScratchPaperTheme(brightness: Brightness.light);
  const fallbacks = ['ScratchPaperFallback', 'ArialFallback'];
  final appBarTitle = (base.appBarTheme.titleTextStyle ?? const TextStyle())
      .copyWith(fontFamily: 'Roboto', fontFamilyFallback: fallbacks);
  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: 'Roboto',
      fontFamilyFallback: fallbacks,
    ),
    primaryTextTheme: base.primaryTextTheme.apply(
      fontFamily: 'Roboto',
      fontFamilyFallback: fallbacks,
    ),
    appBarTheme: base.appBarTheme.copyWith(titleTextStyle: appBarTitle),
  );
}

Widget _wrapForCapture({
  required GlobalKey boundaryKey,
  required GameController controller,
  required _DeviceSpec device,
}) {
  return RepaintBoundary(
    key: boundaryKey,
    child: MaterialApp(
      title: 'ScratchPaper',
      debugShowCheckedModeBanner: false,
      theme: _buildCaptureTheme(),
      themeMode: ThemeMode.light,
      home: ScorepadScreen(controller: controller),
    ),
  );
}

Finder _keypadButton(String label) => find.descendant(
      of: find.byType(KeypadGrid),
      matching: find.bySemanticsLabel(label),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadFonts();
  });

  for (final device in _devices) {
    testWidgets('capture ${device.name} raw screenshots', (tester) async {
      final prevShadows = debugDisableShadows;
      debugDisableShadows = false;
      final prevPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      tester.view.physicalSize = device.logicalSize * device.pixelRatio;
      tester.view.devicePixelRatio = device.pixelRatio;
      tester.view.padding = FakeViewPadding(
        top: device.padding.top * device.pixelRatio,
        bottom: device.padding.bottom * device.pixelRatio,
      );
      tester.view.viewPadding = FakeViewPadding(
        top: device.padding.top * device.pixelRatio,
        bottom: device.padding.bottom * device.pixelRatio,
      );
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;

      addTearDown(() {
        debugDisableShadows = prevShadows;
        debugDefaultTargetPlatformOverride = prevPlatform;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetPadding();
        tester.view.resetViewPadding();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      });

      final rawDir = 'tools/screenshots/raw/${device.name}';

      // ------------------------------------------------------------------
      // 1. Scorepad overview — Rummy (High score wins, Joel leading 255)
      // ------------------------------------------------------------------
      final rummyStorage = _InMemoryStorage()
        ..activeGame = _buildRummyGame()
        ..history = _buildHistory()
        ..savedGames = _buildGamePresets()
        ..savedPlayers = _buildPlayerPresets();
      final rummyController = GameController(
        storage: rummyStorage,
        wakelock: _NoopWakelock(),
      );
      await rummyController.initialize();

      final key1 = GlobalKey();
      await tester.pumpWidget(
        _wrapForCapture(
          boundaryKey: key1,
          controller: rummyController,
          device: device,
        ),
      );
      await tester.pumpAndSettle();
      await _saveBoundaryPng(tester, key1, '$rawDir/01_scorepad.png');

      // ------------------------------------------------------------------
      // 2. Inline calculator keypad — Round 7, Joel typing "25 + 15 - 5"
      // ------------------------------------------------------------------
      await tester.tap(find.bySemanticsLabel('Round 7, Joel, blank'));
      await tester.pumpAndSettle();
      await tester.tap(_keypadButton('2'));
      await tester.tap(_keypadButton('5'));
      await tester.tap(_keypadButton('Plus'));
      await tester.tap(_keypadButton('1'));
      await tester.tap(_keypadButton('5'));
      await tester.tap(_keypadButton('Minus'));
      await tester.tap(_keypadButton('5'));
      await tester.pumpAndSettle();
      await _saveBoundaryPng(tester, key1, '$rawDir/02_keypad.png');

      // ------------------------------------------------------------------
      // 4a. Past Games History sheet (over Rummy scorepad)
      // ------------------------------------------------------------------
      final historyStorage = _InMemoryStorage()
        ..activeGame = _buildRummyGame()
        ..history = _buildHistory()
        ..savedGames = _buildGamePresets()
        ..savedPlayers = _buildPlayerPresets();
      final historyController = GameController(
        storage: historyStorage,
        wakelock: _NoopWakelock(),
      );
      await historyController.initialize();

      final key4a = GlobalKey();
      await tester.pumpWidget(
        _wrapForCapture(
          boundaryKey: key4a,
          controller: historyController,
          device: device,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Past Games'));
      await tester.pumpAndSettle();
      await _saveBoundaryPng(tester, key4a, '$rawDir/04a_history.png');

      // ------------------------------------------------------------------
      // 4b. Game Name & Saved Presets sheet (over Rummy scorepad)
      // ------------------------------------------------------------------
      final presetStorage = _InMemoryStorage()
        ..activeGame = _buildRummyGame()
        ..history = _buildHistory()
        ..savedGames = _buildGamePresets()
        ..savedPlayers = _buildPlayerPresets();
      final presetController = GameController(
        storage: presetStorage,
        wakelock: _NoopWakelock(),
      );
      await presetController.initialize();

      final key4b = GlobalKey();
      await tester.pumpWidget(
        _wrapForCapture(
          boundaryKey: key4b,
          controller: presetController,
          device: device,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rummy').first);
      await tester.pumpAndSettle();
      // Unfocus text field for a crisp, clean screenshot without cursor/selection.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _saveBoundaryPng(tester, key4b, '$rawDir/04b_presets.png');

      // ------------------------------------------------------------------
      // 3. High / Low win mode — Hearts (Low score wins, May leading 15)
      // ------------------------------------------------------------------
      final heartsStorage = _InMemoryStorage()
        ..activeGame = _buildHeartsGame()
        ..history = _buildHistory()
        ..savedGames = _buildGamePresets()
        ..savedPlayers = _buildPlayerPresets();
      final heartsController = GameController(
        storage: heartsStorage,
        wakelock: _NoopWakelock(),
      );
      await heartsController.initialize();

      final key3 = GlobalKey();
      await tester.pumpWidget(
        _wrapForCapture(
          boundaryKey: key3,
          controller: heartsController,
          device: device,
        ),
      );
      await tester.pumpAndSettle();
      await _saveBoundaryPng(tester, key3, '$rawDir/03_win_mode.png');

      expect(tester.takeException(), isNull);
    });
  }
}
