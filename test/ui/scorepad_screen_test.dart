import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scratchpaper/app/app.dart';
import 'package:scratchpaper/models/saved_game_preset.dart';
import 'package:scratchpaper/models/score_entry.dart';
import 'package:scratchpaper/models/win_condition.dart';
import 'package:scratchpaper/state/game_controller.dart';
import 'package:scratchpaper/ui/keypad/expression_display.dart';
import 'package:scratchpaper/ui/keypad/keypad_grid.dart';
import 'package:scratchpaper/ui/scorepad/round_row.dart';
import 'package:scratchpaper/ui/sheets/player_editor_sheet.dart';
import 'package:scratchpaper/ui/sheets/preset_chips_section.dart';

import '../state/game_controller_test.dart';

void main() {
  Finder keypadButton(String label) => find.descendant(
        of: find.byType(KeypadGrid),
        matching: find.bySemanticsLabel(label),
      );

  Finder firstPlaceholderCell() =>
      find.bySemanticsLabel('Round 1, Player 1, blank');
  Future<GameController> pumpApp(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final storage = InMemoryStorageService();
    final wakelock = FakeWakelockService();
    final controller = GameController(storage: storage, wakelock: wakelock);
    await controller.initialize();

    await tester.pumpWidget(ScratchPaperApp(controller: controller));
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('cold start renders 2 default players with 0 totals and no trophy',
      (tester) async {
    await pumpApp(tester);

    expect(find.text('Player 1'), findsOneWidget);
    expect(find.text('Player 2'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(2));
    // Only the app bar win-mode icon trophy should be present (not in headers).
    expect(find.byIcon(Icons.emoji_events_rounded), findsOneWidget);
    expect(find.text('High'), findsNothing);
  });

  testWidgets('add player via header + icon shows new column', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.bySemanticsLabel('Add player'));
    await tester.pumpAndSettle();

    expect(find.text('Done'), findsNothing);
    expect(find.text('Add & Next'), findsNothing);

    final addButton = find.widgetWithText(FilledButton, 'Add');
    expect(tester.widget<FilledButton>(addButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(addButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Alice');
    await tester.pump();
    expect(tester.widget<FilledButton>(addButton).onPressed, isNotNull);

    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(find.text('Add Player'), findsNothing);
    expect(find.text('Alice'), findsOneWidget);
  });

  testWidgets(
      'add round, enter multi-term score, edit existing cell, and toggle High/Low',
      (tester) async {
    await pumpApp(tester);

    // Tap placeholder Round 1 cell for Player 1 -> opens keypad on Player 1.
    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();

    // Enter 10 + 5.
    await tester.tap(keypadButton('1'));
    await tester.tap(keypadButton('0'));
    await tester.tap(keypadButton('Plus'));
    await tester.tap(keypadButton('5'));
    await tester.pump();

    expect(find.text('10 + 5'), findsOneWidget);
    expect(find.text('= 15'), findsOneWidget);

    // Tap Next player arrow -> commits 15 to Player 1 and advances to Player 2.
    await tester.tap(find.byTooltip('Next player'));
    await tester.pumpAndSettle();

    // Enter 25 for Player 2 and tap Done.
    await tester.tap(keypadButton('2'));
    await tester.tap(keypadButton('5'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Verify both cells and headers reflect the scores.
    expect(find.text('10 + 5'), findsOneWidget);
    expect(find.text('15'), findsNWidgets(2)); // header + cell
    expect(find.text('25'), findsNWidgets(2)); // header + cell

    // Tap Player 1's existing score cell (Round 1, Player 1) and append + 20.
    await tester.tap(find.text('10 + 5'));
    await tester.pumpAndSettle();
    await tester.tap(keypadButton('Plus'));
    await tester.tap(keypadButton('2'));
    await tester.tap(keypadButton('0'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('10 + 5 + 20'), findsOneWidget);
    expect(find.text('35'), findsNWidgets(2));

    // Toggle High -> Low via the app bar icon button.
    await tester.tap(find.byTooltip('Highest score wins'));
    await tester.pumpAndSettle();
    expect(find.text('Lowest score wins'), findsOneWidget);
    expect(find.byTooltip('Lowest score wins'), findsOneWidget);

    // Leader trophy appears in the winning player's header (+1 in app bar).
    expect(find.byIcon(Icons.emoji_events_rounded), findsNWidgets(2));
  });

  testWidgets('adding 6 players works cleanly without overflow errors',
      (tester) async {
    final controller = await pumpApp(tester, size: const Size(360, 640));

    controller.addPlayer('Alice');
    controller.addPlayer('Bob');
    controller.addPlayer('Carol');
    controller.addPlayer('Dave');
    await tester.pumpAndSettle();

    expect(controller.activeGame.players.length, 6);
    expect(tester.takeException(), isNull);

    // Open keypad on narrow 360x640 viewport to verify zero overflow.
    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening blank round and tapping Done leaves game with no ghost row',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(controller.activeGame.rounds, isEmpty);
  });

  testWidgets(
      'does not add a new row until at least one cell in the previous row has a value',
      (tester) async {
    final controller = await pumpApp(tester);

    // Cold start shows only the Round 1 placeholder row.
    expect(find.byType(RoundRow), findsOneWidget);
    expect(find.bySemanticsLabel('Round 2, Player 1, blank'), findsNothing);

    // Tapping Round 1, Player 1 does not add Round 2 yet.
    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    expect(find.byType(RoundRow), findsOneWidget);
    expect(find.bySemanticsLabel('Round 2, Player 1, blank'), findsNothing);

    // Switching to Player 2 within the empty Round 1 keeps keypad open and
    // still does not add Round 2.
    await tester.tap(find.bySemanticsLabel('Round 1, Player 2, blank'));
    await tester.pumpAndSettle();
    expect(find.byType(KeypadGrid), findsOneWidget);
    expect(find.text('Player 2'), findsNWidgets(2)); // header + keypad
    expect(find.byType(RoundRow), findsOneWidget);
    expect(find.bySemanticsLabel('Round 2, Player 1, blank'), findsNothing);

    // Moving back to Player 1 without entering a value still does not add Round 2.
    await tester.tap(find.byTooltip('Previous player'));
    await tester.pumpAndSettle();
    expect(find.byType(RoundRow), findsOneWidget);
    expect(find.bySemanticsLabel('Round 2, Player 1, blank'), findsNothing);

    // Entering an explicit 0 and committing makes Round 2 appear.
    await tester.tap(keypadButton('0'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(RoundRow), findsNWidgets(2));
    expect(find.bySemanticsLabel('Round 2, Player 1, blank'), findsOneWidget);

    // Tapping Round 2, Player 1 does not add Round 3 until Round 2 has a value.
    await tester.tap(find.bySemanticsLabel('Round 2, Player 1, blank'));
    await tester.pumpAndSettle();
    expect(find.byType(RoundRow), findsNWidgets(2));
    expect(find.bySemanticsLabel('Round 3, Player 1, blank'), findsNothing);

    // Entering 5 and committing Round 2 makes Round 3 appear.
    await tester.tap(keypadButton('5'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(controller.activeGame.rounds.length, 2);
    expect(find.byType(RoundRow), findsNWidgets(3));
    expect(find.bySemanticsLabel('Round 3, Player 1, blank'), findsOneWidget);
  });

  testWidgets(
      'switching from an empty trailing round to an earlier empty round keeps keypad open',
      (tester) async {
    final controller = await pumpApp(tester);

    // Create two completely empty rounds and open Round 2, Player 1.
    controller.appendRound();
    controller.appendRound();
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Round 2, Player 1, blank'));
    await tester.pumpAndSettle();
    expect(find.byType(KeypadGrid), findsOneWidget);
    expect(find.text('Round 2'), findsOneWidget);

    // Tap Round 1, Player 2 (empty) -> Round 2 is pruned, Round 1 stays and
    // keypad remains open on Round 1, Player 2.
    await tester.tap(find.bySemanticsLabel('Round 1, Player 2, blank'));
    await tester.pumpAndSettle();

    expect(controller.activeGame.rounds.length, 1);
    expect(find.byType(KeypadGrid), findsOneWidget);
    expect(find.text('Round 1'), findsOneWidget);
    expect(find.text('Player 2'), findsNWidgets(2)); // header + keypad
  });

  testWidgets(
      'labeled empty trailing round does not show a new row until it has a score',
      (tester) async {
    final controller = await pumpApp(tester);

    final r0 = controller.appendRound();
    controller.setRoundLabel(r0, 'Bonus');
    await tester.pumpAndSettle();

    expect(find.byType(RoundRow), findsOneWidget);
    expect(find.bySemanticsLabel('Round 2, Player 1, blank'), findsNothing);

    controller.setScore(
      roundIndex: r0,
      playerId: controller.activeGame.players.first.id,
      entry: ScoreEntry([10]),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RoundRow), findsNWidgets(2));
    expect(find.bySemanticsLabel('Round 2, Player 1, blank'), findsOneWidget);
  });

  testWidgets('dismissing keypad via scrim auto-commits entered score',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();

    await tester.tap(keypadButton('4'));
    await tester.tap(keypadButton('2'));
    await tester.pump();

    // Dismiss sheet by tapping the barrier scrim near the top.
    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();

    expect(controller.activeGame.rounds.length, 1);
    final p1 = controller.activeGame.players.first;
    expect(controller.activeGame.rounds.first.entryFor(p1.id).total, 42);
  });

  testWidgets(
      'tapping another cell while keypad is open commits current edit and switches immediately',
      (tester) async {
    final controller = await pumpApp(tester);

    // Seed Round 1 with scores so we have multiple existing cells to switch between.
    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    await tester.tap(keypadButton('1'));
    await tester.tap(keypadButton('0'));
    await tester.tap(find.byTooltip('Next player'));
    await tester.pumpAndSettle();
    await tester.tap(keypadButton('2'));
    await tester.tap(keypadButton('0'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Open Round 1, Player 1 and change 10 -> 15 (without tapping Done).
    await tester.tap(find.text('10').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Clear'));
    await tester.tap(keypadButton('1'));
    await tester.tap(keypadButton('5'));
    await tester.pump();

    // Tap Round 1, Player 2 while keypad is still open.
    await tester.tap(find.text('20').last);
    await tester.pump();

    final p1 = controller.activeGame.players[0];
    final p2 = controller.activeGame.players[1];
    // Edit to Player 1 was committed and keypad stayed open on Player 2.
    expect(controller.activeGame.rounds.first.entryFor(p1.id).total, 15);
    expect(find.byType(KeypadGrid), findsOneWidget);
    expect(find.text('= 20'), findsNothing);
    expect(find.text('Total: 20'), findsOneWidget);

    // Update Player 2 from 20 -> 25 and tap placeholder row for Player 1.
    await tester.tap(find.bySemanticsLabel('Clear'));
    await tester.tap(keypadButton('2'));
    await tester.tap(keypadButton('5'));
    await tester.tap(find.bySemanticsLabel('Round 2, Player 1, blank'));
    await tester.pumpAndSettle();

    expect(controller.activeGame.rounds.first.entryFor(p2.id).total, 25);
    expect(controller.activeGame.rounds.length, 2);
    expect(find.byType(KeypadGrid), findsOneWidget);
    expect(find.text('Round 2'), findsOneWidget);

    // Enter 30 for Round 2, Player 1, then tap empty space below rows to dismiss.
    await tester.tap(keypadButton('3'));
    await tester.tap(keypadButton('0'));
    await tester.pump();
    await tester.tapAt(const Offset(195, 360));
    await tester.pumpAndSettle();

    expect(find.byType(KeypadGrid), findsNothing);
    expect(controller.activeGame.rounds[1].entryFor(p1.id).total, 30);
  });

  testWidgets('landscape viewport renders cleanly with zero overflow',
      (tester) async {
    await pumpApp(tester, size: const Size(844, 390));
    expect(tester.takeException(), isNull);

    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('clearing an existing score and dismissing scrim keeps old score',
      (tester) async {
    final controller = await pumpApp(tester);

    // Seed a score cell.
    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    await tester.tap(keypadButton('1'));
    await tester.tap(keypadButton('5'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Open cell, tap C, dismiss by tapping scrim.
    await tester.tap(find.text('15').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Clear'));
    await tester.pump();
    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();

    final p1 = controller.activeGame.players.first;
    expect(controller.activeGame.rounds.first.entryFor(p1.id).total, 15);
  });

  testWidgets('clearing an existing score with Done shows Undo snackbar',
      (tester) async {
    final controller = await pumpApp(tester);

    // Seed a multi-term score cell.
    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    await tester.tap(keypadButton('1'));
    await tester.tap(keypadButton('0'));
    await tester.tap(keypadButton('Plus'));
    await tester.tap(keypadButton('5'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Re-open, clear with C, and confirm with Done.
    await tester.tap(find.text('10 + 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Clear'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('Score cleared'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(controller.activeGame.rounds, isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    final p1 = controller.activeGame.players.first;
    expect(controller.activeGame.rounds.first.entryFor(p1.id).terms, [10, 5]);
  });

  testWidgets('overflow menu merges reset actions into New Game', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();

    expect(find.text('New Game'), findsOneWidget);
    expect(find.text('Clear Scores (Keep Players)'), findsNothing);
    expect(find.text('New Blank Game'), findsNothing);

    await tester.tap(find.text('New Game'));
    await tester.pumpAndSettle();
    expect(find.text('Start a New Game'), findsOneWidget);
    expect(find.text('Clear Scores (Keep Players)'), findsOneWidget);
    expect(find.text('Start Fresh'), findsOneWidget);
  });

  testWidgets('editing game name disposes dialog controller cleanly',
      (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('ScratchPaper'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Book & Run');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Book & Run'), findsOneWidget);
  });

  testWidgets('dismissing edit player sheet via scrim saves updated name',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.text('Player 1'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Alice');
    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.activeGame.players.first.name, 'Alice');
    expect(find.text('Alice'), findsOneWidget);
  });

  testWidgets('dismissing edit player sheet via swipe saves updated name',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.text('Player 1'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Bob');
    await tester.fling(
      find.text('Edit Player'),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.activeGame.players.first.name, 'Bob');
    expect(find.text('Bob'), findsOneWidget);
  });

  testWidgets(
      'clearing player name and dismissing edit sheet preserves original name',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.text('Player 1'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.activeGame.players.first.name, 'Player 1');
  });

  testWidgets('removing player after typing name removes player cleanly',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.text('Player 1'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Alice');
    await tester.tap(find.text('Remove Player'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.activeGame.players.length, 1);
    expect(controller.activeGame.players.first.name, 'Player 2');
  });

  testWidgets('dismissing add player sheet via scrim saves entered player',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.bySemanticsLabel('Add player'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Charlie');
    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.activeGame.players.length, 3);
    expect(controller.activeGame.players.last.name, 'Charlie');
    expect(find.text('Charlie'), findsOneWidget);
  });

  testWidgets('dismissing empty add player sheet via scrim adds no player',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.bySemanticsLabel('Add player'));
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.activeGame.players.length, 2);
  });

  testWidgets(
      'add player sheet shows recent player chips without filtering and rapid-adds while staying open',
      (tester) async {
    final controller = await pumpApp(tester);
    controller.addPlayer('Alice');
    controller.addPlayer('Alan');
    controller.addPlayer('Bob');
    controller.startNewBlankGame();
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add player'));
    await tester.pumpAndSettle();

    expect(find.text('Recent Players'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Alan'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);

    // Typing leaves all available chips visible.
    await tester.enterText(find.byType(TextField), 'al');
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Alan'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);

    // Tapping Alice adds her immediately, clears input, hides her chip, and keeps sheet open.
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(find.text('Add Player'), findsOneWidget);
    expect(controller.activeGame.players.any((p) => p.name == 'Alice'), isTrue);
    expect(
      find.descendant(
        of: find.byType(PlayerEditorSheet),
        matching: find.text('Alice'),
      ),
      findsNothing,
    );
    expect(find.text('Bob'), findsOneWidget);

    // Rapidly tap Bob too, then dismiss scrim.
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();

    expect(
      controller.activeGame.players.map((p) => p.name).toList(),
      ['Player 1', 'Player 2', 'Alice', 'Bob'],
    );
  });

  testWidgets(
      'edit player sheet shows recent chips immediately and tapping a chip renames and closes',
      (tester) async {
    final controller = await pumpApp(tester);
    controller.addPlayer('Alice');
    controller.addPlayer('Bob');
    controller.startNewBlankGame();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Player 1'));
    await tester.pumpAndSettle();

    // Even though TextField is pre-filled with "Player 1", chips are shown.
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);

    // Typing leaves all available chips visible.
    await tester.enterText(find.byType(TextField), 'al');
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);

    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Player'), findsNothing);
    expect(controller.activeGame.players.first.name, 'Alice');
  });

  testWidgets('long-pressing a player chip confirms and removes it',
      (tester) async {
    final controller = await pumpApp(tester);
    controller.addPlayer('Alcie');
    controller.startNewBlankGame();
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add player'));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Alcie'));
    await tester.pumpAndSettle();
    expect(find.text('Remove "Alcie"?'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(controller.savedPlayerNames, isEmpty);
    expect(find.text('Alcie'), findsNothing);
  });

  testWidgets(
      'game name sheet remembers win condition and applies it silently on chip tap or typed match',
      (tester) async {
    final controller = await pumpApp(tester);

    // Play a Hearts game with Low Wins.
    controller.setGameTitle('Hearts');
    controller.toggleWinCondition();
    expect(controller.activeGame.winCondition, WinCondition.lowWins);

    // Start fresh -> defaults back to High Wins.
    controller.startNewBlankGame();
    await tester.pumpAndSettle();
    expect(controller.activeGame.winCondition, WinCondition.highWins);

    // Open Game Name sheet and tap the Hearts chip.
    await tester.tap(find.text('ScratchPaper'));
    await tester.pumpAndSettle();
    expect(find.text('Recent Games'), findsOneWidget);
    expect(find.text('Hearts'), findsOneWidget);

    await tester.tap(find.text('Hearts'));
    await tester.pumpAndSettle();

    expect(controller.activeGame.title, 'Hearts');
    expect(controller.activeGame.winCondition, WinCondition.lowWins);
    // No snackbar shown on game-name win-condition switch.
    expect(find.text('Lowest score wins'), findsNothing);

    // Start fresh again and type "hearts" + dismiss scrim -> also applies Low Wins.
    controller.startNewBlankGame();
    await tester.pumpAndSettle();
    expect(controller.activeGame.winCondition, WinCondition.highWins);

    await tester.tap(find.text('ScratchPaper'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'hearts');
    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();

    expect(controller.activeGame.title, 'hearts');
    expect(controller.activeGame.winCondition, WinCondition.lowWins);
  });

  testWidgets(
      'edit player sheet disables Save until name changes and is non-blank',
      (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Player 1'));
    await tester.pumpAndSettle();

    final saveButton = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), '  Player 1  ');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'player 1');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);

    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(find.text('player 1'), findsOneWidget);
  });

  testWidgets(
      'game name sheet disables Save until title changes and allows clearing existing title',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.text('ScratchPaper'));
    await tester.pumpAndSettle();

    final saveButton = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Hearts');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(controller.activeGame.title, 'Hearts');

    // Re-open with existing title: disabled until changed or cleared, and hides current game chip.
    await tester.tap(find.text('Hearts'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);
    expect(
      find.descendant(
        of: find.byType(PresetChipsSection<SavedGamePreset>),
        matching: find.text('Hearts'),
      ),
      findsNothing,
    );

    await tester.enterText(find.byType(TextField), '  Hearts  ');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(controller.activeGame.title, isNull);
  });

  testWidgets('long-pressing a game chip confirms and removes it',
      (tester) async {
    final controller = await pumpApp(tester);
    controller.setGameTitle('Herts');
    controller.startNewBlankGame();
    await tester.pumpAndSettle();

    await tester.tap(find.text('ScratchPaper'));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Herts'));
    await tester.pumpAndSettle();
    expect(find.text('Remove "Herts"?'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(controller.savedGamePresets, isEmpty);
    expect(find.text('Herts'), findsNothing);
  });

  testWidgets('tap left of 410 in expression display and press minus to negate',
      (tester) async {
    final controller = await pumpApp(tester);

    // Enter 410 and commit.
    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    await tester.tap(keypadButton('4'));
    await tester.tap(keypadButton('1'));
    await tester.tap(keypadButton('0'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Re-open 410 cell.
    await tester.tap(find.text('410').last);
    await tester.pumpAndSettle();

    // Tap left of '4' in 410 (just to the right of the Clear button).
    final clearRect = tester.getRect(find.bySemanticsLabel('Clear'));
    await tester.tapAt(Offset(clearRect.right + 20, clearRect.center.dy));
    await tester.pump();

    // Press minus to turn 410 into -410 without deleting/retyping.
    await tester.tap(keypadButton('Minus'));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(ExpressionDisplay),
        matching: find.text('-410'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    final p1 = controller.activeGame.players.first;
    expect(controller.activeGame.rounds.first.entryFor(p1.id).terms, [-410]);
  });

  testWidgets('edit middle term 43 to 42 inside 34 + 43 + 32 via cursor tap',
      (tester) async {
    final controller = await pumpApp(tester);

    // Seed 34 + 43 + 32.
    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();
    final p1 = controller.activeGame.players.first;
    controller.setScore(
      roundIndex: 0,
      playerId: p1.id,
      entry: ScoreEntry([34, 43, 32]),
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Open the cell (expression "34 + 43 + 32", total "= 109").
    await tester.tap(find.text('34 + 43 + 32'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ExpressionDisplay),
        matching: find.text('= 109'),
      ),
      findsOneWidget,
    );

    // Drag/tap to right after '3' of 43 in the right-aligned expression text.
    final exprFinder = find.descendant(
      of: find.byType(ExpressionDisplay),
      matching: find.text('34 + 43 + 32'),
    );
    final exprRect = tester.getRect(exprFinder);
    // "34 + 43 + 32" has 12 chars; right after '3' of 43 is char 7 of 12.
    final targetX = exprRect.left + exprRect.width * (7 / 12);
    await tester.tapAt(Offset(targetX, exprRect.center.dy));
    await tester.pump();

    await tester.tap(keypadButton('Backspace'));
    await tester.tap(keypadButton('2'));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(ExpressionDisplay),
        matching: find.text('34 + 42 + 32'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ExpressionDisplay),
        matching: find.text('= 108'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(
      controller.activeGame.rounds.first.entryFor(p1.id).terms,
      [34, 42, 32],
    );
  });

  testWidgets('cursor arrow keys move, disable at edges, and long-press jumps',
      (tester) async {
    final controller = await pumpApp(tester);

    await tester.tap(firstPlaceholderCell());
    await tester.pumpAndSettle();

    // Empty cell: both Clear and cursor arrows are disabled.
    expect(
      tester.getSemantics(find.bySemanticsLabel('Cursor left')).flagsCollection.isEnabled,
      Tristate.isFalse,
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Cursor right')).flagsCollection.isEnabled,
      Tristate.isFalse,
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Clear')).flagsCollection.isEnabled,
      Tristate.isFalse,
    );

    // Enter 410 -> left enabled, right disabled, Clear enabled.
    await tester.tap(keypadButton('4'));
    await tester.tap(keypadButton('1'));
    await tester.tap(keypadButton('0'));
    await tester.pump();

    expect(
      tester.getSemantics(find.bySemanticsLabel('Cursor left')).flagsCollection.isEnabled,
      Tristate.isTrue,
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Cursor right')).flagsCollection.isEnabled,
      Tristate.isFalse,
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Clear')).flagsCollection.isEnabled,
      Tristate.isTrue,
    );

    // Long-press left arrow to jump before '4', then press minus -> -410.
    await tester.longPress(keypadButton('Cursor left'));
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Cursor left')).flagsCollection.isEnabled,
      Tristate.isFalse,
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Cursor right')).flagsCollection.isEnabled,
      Tristate.isTrue,
    );

    await tester.tap(keypadButton('Minus'));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(ExpressionDisplay),
        matching: find.text('-410'),
      ),
      findsOneWidget,
    );

    // Long-press right arrow to jump to end, backspace '0' -> -41.
    await tester.longPress(keypadButton('Cursor right'));
    await tester.pump();
    await tester.tap(keypadButton('Backspace'));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(ExpressionDisplay),
        matching: find.text('-41'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    final p1 = controller.activeGame.players.first;
    expect(controller.activeGame.rounds.first.entryFor(p1.id).terms, [-41]);
  });
}
