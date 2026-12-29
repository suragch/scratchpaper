# Implementation Specification: ScratchPaper: Score Keeper

| Field                     | Value                                                    |
| :------------------------ | :------------------------------------------------------- |
| **App Store / Full Name** | ScratchPaper: Score Keeper                               |
| **Launcher / Short Name** | ScratchPaper                                             |
| **Organization**          | `suragch.dev`                                            |
| **Package / Bundle ID**   | `dev.suragch.scratchpaper`                               |
| **Dart Project Name**     | `scratchpaper`                                           |
| **Target Platforms**      | Android (API 24+), iOS (13.0+), Web / Desktop compatible |
| **Framework**             | Flutter (Material 3, Dart 3.x)                           |

---

## 1. Product Philosophy & Core UX Requirements

**ScratchPaper: Score Keeper** is a zero-instruction, offline-first digital scorepad designed to feel as immediate and flexible as a lined piece of paper, while eliminating mental arithmetic errors.

### Core Principles
1. **Zero Onboarding / Zero Configuration:** Launching the app opens directly onto an active, ready-to-use scorepad (defaulting to 2 players on first launch, or restoring the last active game). No accounts, no game-type setup wizards, no ads, no network permissions.
2. **Unified Single-Score & Multi-Score Entry:** Whether a card game assigns one score per round (e.g., *Hearts*, *Spades*) or requires summing multiple card values/melds per round (e.g., *Book and Run*, *Tens*, *Rummy*, *Canasta*), both workflows use the exact same inline calculator keypad.
3. **Preserved Math Breakdown:** Every score cell stores the individual terms entered (e.g., `[10, 10, 5, 15]`) rather than only a flat integer. Tapping an existing cell lets a player append another mid-round score (`+ 20`) or verify/fix a single miscounted card without re-summing from scratch.
4. **Explicit Zero vs. Blank:** An empty cell (`[]`) means "not scored yet." An entered zero (`[0]`) displays `0` (critical in games like *Book and Run* where going out scores `0`).

---

## 2. Project Setup & Dependencies

### 2.1 CLI Initialization
```bash
flutter create \
  --org dev.suragch \
  --project-name scratchpaper \
  --platforms android,ios \
  scratchpaper
```

### 2.2 Minimalist Dependency Strategy
Keep third-party packages strictly minimal to guarantee fast builds, long-term maintainability, and zero code-generation overhead.

```yaml
# pubspec.yaml
name: scratchpaper
description: A simple, intuitive digital scorepad for card games.
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: ^3.6.0

dependencies:
  flutter:
    sdk: flutter
  shared_preferences: ^2.3.0   # Uses modern SharedPreferencesWithCache (DataStore on Android)
  wakelock_plus: ^1.2.8        # Keeps device screen awake during active games

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^5.0.0
```

> **Why no heavy state-management or database packages?**
> * **State Management:** Pure Flutter `ChangeNotifier` / `ValueNotifier` with `ListenableBuilder` provides clean, idiomatic reactive updates with zero boilerplate or external lock-in.
> * **Persistence:** An entire 25-round, 8-player game serializes to `< 5 KB` of JSON. Storing the active game and up to 50 archived games via `SharedPreferencesWithCache` provides synchronous reads after startup initialization, cross-platform support (including Web), and zero SQLite migration complexity.

---

## 3. Architecture & Directory Structure

The application follows a clean three-layer separation: **UI → State Controllers → Services**, with pure Dart domain models and calculation logic isolated for 100% unit testability.

```text
lib/
├── main.dart                          # Entry point, service init, Wakelock lifecycle
├── app/
│   ├── app.dart                       # MaterialApp, theme wiring, root scaffold
│   ├── theme.dart                     # "Tactile ScratchPaper" light/dark themes & palette
│   └── service_locator.dart           # Lightweight dependency container (no magic)
├── models/
│   ├── win_condition.dart             # WinCondition enum (highWins, lowWins)
│   ├── score_entry.dart               # Immutable List<int> terms + computed total
│   ├── player.dart                    # Immutable Player model
│   ├── round.dart                     # Immutable Round model (Map<playerId, ScoreEntry>)
│   └── game_session.dart              # Immutable GameSession aggregate + leader logic
├── logic/
│   └── score_expression_controller.dart # Pure Dart calculator state machine for keypad
├── state/
│   └── game_controller.dart           # Main ChangeNotifier managing active game, history, prefs
├── services/
│   ├── storage_service.dart           # Abstract storage contract + SharedPrefs implementation
│   └── wakelock_service.dart          # Abstract wakelock contract + WakelockPlus wrapper
└── ui/
    ├── scorepad/
    │   ├── scorepad_screen.dart       # Main screen scaffold, AppBar, bottom action bar
    │   ├── scorepad_grid.dart         # Synchronized 2D scorepad (sticky header + paper rows)
    │   ├── player_header_cell.dart    # Name, Dealer badge, Running Total, Trophy icon
    │   ├── score_cell.dart            # Single round cell (total + optional mini-terms)
    │   └── round_row.dart             # Paper-ruled row widget with swipe/long-press options
    ├── keypad/
    │   ├── score_keypad_sheet.dart    # Modal bottom sheet with player switcher & live preview
    │   ├── expression_display.dart    # Formula tape ("10 + 10 - 5") + bold result ("= 15")
    │   └── keypad_grid.dart           # 4x4 tactile button layout with haptics
    ├── sheets/
    │   ├── player_editor_sheet.dart   # Add / rename / reorder / set dealer / remove player
    │   ├── game_history_sheet.dart    # View, resume, or delete archived games
    │   └── reset_options_sheet.dart   # "Clear Scores (Keep Players)" vs "Start Fresh"
    └── widgets/
        └── paper_background.dart      # CustomPainter for subtle lined-paper & margin texture
```

---

## 4. Data Models & Serialization Schema

All domain models are **immutable** value objects implementing `copyWith`, `toJson`, `fromJson`, `==`, and `hashCode`.

### 4.1 `WinCondition`
```dart
enum WinCondition {
  highWins,
  lowWins;

  String toJson() => name;
  static WinCondition fromJson(String? value) =>
      value == 'lowWins' ? WinCondition.lowWins : WinCondition.highWins;
}
```

### 4.2 `ScoreEntry`
Stores signed integer terms so that `10 + 10 - 5` is represented as `[10, 10, -5]`.

```dart
class ScoreEntry {
  const ScoreEntry(this.terms);
  const ScoreEntry.empty() : terms = const [];

  final List<int> terms;

  bool get isEmpty => terms.isEmpty;
  bool get isNotEmpty => terms.isNotEmpty;
  bool get hasMultipleTerms => terms.length > 1;

  int get total => terms.fold(0, (sum, term) => sum + term);

  /// Formats [10, 10, -5] as "10 + 10 - 5", [-5, 10] as "-5 + 10".
  String get formattedExpression {
    if (terms.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < terms.length; i++) {
      final t = terms[i];
      if (i == 0) {
        buffer.write('$t');
      } else if (t < 0) {
        buffer.write(' - ${t.abs()}');
      } else {
        buffer.write(' + $t');
      }
    }
    return buffer.toString();
  }

  List<int> toJson() => terms;
  factory ScoreEntry.fromJson(List<dynamic> json) =>
      ScoreEntry(json.map((e) => (e as num).toInt()).toList(growable: false));
}
```

### 4.3 `Player`
```dart
class Player {
  const Player({
    required this.id,
    required this.name,
  });

  final String id;   // Short unique ID, e.g., timestamp/counter hex "p_173542100_1"
  final String name; // Trimmed display name, max 24 chars
}
```

### 4.4 `Round`
```dart
class Round {
  const Round({
    required this.id,
    this.label,
    required this.scores,
  });

  final String id;
  final String? label;                  // Optional custom label (e.g., "2 Books", "Round 1")
  final Map<String, ScoreEntry> scores; // Keyed by Player.id

  ScoreEntry entryFor(String playerId) =>
      scores[playerId] ?? const ScoreEntry.empty();

  bool hasAnyScore(Iterable<String> playerIds) =>
      playerIds.any((id) => entryFor(id).isNotEmpty);

  bool isCompleteFor(Iterable<String> playerIds) =>
      playerIds.isNotEmpty &&
      playerIds.every((id) => entryFor(id).isNotEmpty);
}
```

### 4.5 `GameSession` & Computed Leader Logic
```dart
class GameSession {
  static const int currentSchemaVersion = 1;

  const GameSession({
    required this.id,
    this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.players,
    required this.rounds,
    this.winCondition = WinCondition.highWins,
    this.dealerIndex,
  });

  final String id;
  final String? title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<Player> players;
  final List<Round> rounds;
  final WinCondition winCondition;
  final int? dealerIndex;

  bool get hasAnyScores => rounds.any(
        (r) => r.hasAnyScore(players.map((p) => p.id)),
      );

  int totalForPlayer(String playerId) => rounds.fold(
        0,
        (sum, round) => sum + round.entryFor(playerId).total,
      );

  /// Returns IDs of all players tied for first place.
  /// Returns empty set if no scores have been entered yet (avoids showing
  /// a trophy on everyone at 0-0 before the first hand is played).
  Set<String> get leaderPlayerIds {
    if (players.isEmpty || !hasAnyScores) return const {};
    int? bestScore;
    final leaders = <String>{};

    for (final player in players) {
      final score = totalForPlayer(player.id);
      if (bestScore == null) {
        bestScore = score;
        leaders.add(player.id);
      } else {
        final isBetter = winCondition == WinCondition.highWins
            ? score > bestScore
            : score < bestScore;
        if (isBetter) {
          bestScore = score;
          leaders
            ..clear()
            ..add(player.id);
        } else if (score == bestScore) {
          leaders.add(player.id);
        }
      }
    }
    return leaders;
  }
}
```

### 4.6 JSON Persistence Envelope
Every persisted document wraps its payload with `schemaVersion` to allow painless future migrations:
```json
{
  "schemaVersion": 1,
  "id": "g_1798498000",
  "title": null,
  "createdAt": "2026-12-28T22:56:00.000Z",
  "updatedAt": "2026-12-28T23:14:12.000Z",
  "winCondition": "lowWins",
  "dealerIndex": 1,
  "players": [
    { "id": "p_1", "name": "Mom" },
    { "id": "p_2", "name": "Dad" },
    { "id": "p_3", "name": "Sam" }
  ],
  "rounds": [
    {
      "id": "r_1",
      "label": null,
      "scores": {
        "p_1": [0],
        "p_2": [10, 10, 5, 15],
        "p_3": [5, 5, 10]
      }
    }
  ]
}
```

---

## 5. Calculator Engine (`ScoreExpressionController`)

This pure-Dart `ChangeNotifier` drives the custom score keypad. It must behave predictably like a physical calculator while preserving the `List<int>` terms representation.

### 5.1 Internal State
```dart
class ScoreExpressionController extends ChangeNotifier {
  static const int maxDigitsPerTerm = 6; // Prevents int overflow & layout wrap

  final List<int> _committedTerms = [];
  int _currentSign = 1;       // +1 or -1 for the active buffer
  String _currentDigits = ''; // Active numeric input, e.g., "15"
  bool _hasExplicitOperator = false; // True after tapping '+' or '-'
```

### 5.2 Exact Input State-Transition Rules

| User Action                   | Current State                                                           | Resulting State                                                                                                                                        | Display Tape Example       |
| :---------------------------- | :---------------------------------------------------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------- |
| Load existing `[10, 5]`       | Any                                                                     | `_committedTerms=[10]`, `_currentSign=1`, `_currentDigits='5'`, `_hasExplicitOperator=true`                                                            | `10 + 5` (`= 15`)          |
| Load existing `[-15]`         | Any                                                                     | `_committedTerms=[]`, `_currentSign=-1`, `_currentDigits='15'`, `_hasExplicitOperator=true`                                                            | `-15` (`= -15`)            |
| Load empty `[]`               | Any                                                                     | `_committedTerms=[]`, `_currentSign=1`, `_currentDigits=''`, `_hasExplicitOperator=false`                                                              | ` ` (hint `0`)             |
| Tap digit `d` (`0`-`9`)       | `_currentDigits == '0'`                                                 | Replace `'0'` with `d` (avoids `"05"`)                                                                                                                 | `5`                        |
| Tap digit `d` (`0`-`9`)       | `_currentDigits.length < 6`                                             | Append `d` to `_currentDigits`                                                                                                                         | `10 + 25`                  |
| Tap `+`                       | Empty (`_committedTerms` empty & `_currentDigits` empty)                | `_currentSign = 1`, `_hasExplicitOperator = false` (no-op or clears leading unary `-`)                                                                 | ` `                        |
| Tap `+`                       | `_currentDigits` non-empty                                              | Commit `_currentSign * int.parse(_currentDigits)` into `_committedTerms`; set `_currentSign = 1`, `_currentDigits = ''`, `_hasExplicitOperator = true` | `10 + `                    |
| Tap `+`                       | `_committedTerms` non-empty & `_currentDigits` empty                    | Switch pending operator: `_currentSign = 1`, `_hasExplicitOperator = true`                                                                             | `10 + ` (replaces `10 - `) |
| Tap `-`                       | Empty (`_committedTerms` empty & `_currentDigits` empty)                | Unary negative: `_currentSign = -1`, `_hasExplicitOperator = true`                                                                                     | `-`                        |
| Tap `-`                       | `_currentDigits` non-empty                                              | Commit current term; set `_currentSign = -1`, `_currentDigits = ''`, `_hasExplicitOperator = true`                                                     | `10 - `                    |
| Tap `-`                       | `_committedTerms` non-empty & `_currentDigits` empty                    | Switch pending operator: `_currentSign = -1`, `_hasExplicitOperator = true`                                                                            | `10 - ` (replaces `10 + `) |
| Tap `⌫` (Backspace)           | `_currentDigits` non-empty                                              | Remove last character of `_currentDigits`                                                                                                              | `10 + 2` → `10 + `         |
| Tap `⌫` (Backspace)           | `_currentDigits` empty & `_hasExplicitOperator`                         | If `_committedTerms` empty (unary `-`), clear sign & flag. Else pop last term from `_committedTerms` back into `_currentSign` & `_currentDigits`!      | `10 + ` → `10`             |
| Tap `C` (or long-press `⌫`)   | Any                                                                     | Reset all fields to empty                                                                                                                              | ` `                        |
| **Commit (`toScoreEntry()`)** | `_committedTerms` empty & `_currentDigits` empty                        | Returns `ScoreEntry.empty()` (clears cell to blank)                                                                                                    | Blank cell                 |
| **Commit (`toScoreEntry()`)** | `_currentDigits` non-empty                                              | Returns `ScoreEntry([..._committedTerms, _currentSign * int.parse(_currentDigits)])`                                                                   | E.g. `[10, 5]`             |
| **Commit (`toScoreEntry()`)** | Trailing operator (`_currentDigits` empty, `_committedTerms` non-empty) | Gracefully drops dangling operator and returns `ScoreEntry([..._committedTerms])`                                                                      | E.g. `10 + ` saves `[10]`  |

### 5.3 Live Preview Computation
* `liveTotal`: Sum of `_committedTerms` + (`_currentDigits.isEmpty ? 0 : _currentSign * int.parse(_currentDigits)`).
* `projectedPlayerTotal`: `(currentPlayerTotal - originalCellEntry.total) + liveTotal`. Displayed subtly in the keypad header so users immediately see their new running total before tapping Done.

---

## 6. Visual Design System ("Tactile ScratchPaper")

### 6.1 Color Tokens (`lib/app/theme.dart`)

| Token             | Light Theme ("Warm Paper") | Dark Theme ("Night Table") | Usage                                                   |
| :---------------- | :------------------------- | :------------------------- | :------------------------------------------------------ |
| `paperBackground` | `#FAF8F3`                  | `#16181B`                  | Main scaffold & scorepad sheet                          |
| `headerSurface`   | `#F2EFE7`                  | `#1E2126`                  | Sticky player header bar                                |
| `ruleLine`        | `#E3DDD1`                  | `#2B3038`                  | Horizontal paper rules & column dividers                |
| `marginAccent`    | `#D97C73` (30% alpha)      | `#7D4440` (40% alpha)      | Subtle vertical notebook margin line after Round #      |
| `inkPrimary`      | `#1C1F24`                  | `#F2EFE9`                  | Player names, running totals, primary scores            |
| `inkSecondary`    | `#636973`                  | `#9BA1AB`                  | Round numbers, expression hints (`10+5`), labels        |
| `brandPrimary`    | `#2B6CB0` (Ballpoint Blue) | `#63A4FF`                  | Primary CTA, active cell highlight border, `Next →` key |
| `leaderGold`      | `#C78D1E`                  | `#E5B54A`                  | Leader trophy icon & subtle total accent                |
| `keypadSurface`   | `#EFECE4`                  | `#1B1E23`                  | Bottom sheet keypad container                           |
| `keySurface`      | `#FFFFFF`                  | `#282C34`                  | Digit keys (`0–9`)                                      |
| `operatorSurface` | `#E4DFD3`                  | `#343A46`                  | Operator keys (`+`, `-`, `⌫`, `C`)                      |
| `destructive`     | `#C53030`                  | `#F56565`                  | Delete confirmation actions                             |

### 6.2 Typography Rules
* Use system sans-serif (`SF Pro` on iOS, `Roboto` on Android) for crisp legibility and zero asset bloat, **strictly applying `FontFeature.tabularFigures()`** to every numeric text style (`runningTotalStyle`, `cellScoreStyle`, `keypadReadoutStyle`, `roundNumberStyle`).
* **Scale:**
  * Running Total (Header): `28sp`, `FontWeight.w700`, `tabularFigures`.
  * Player Name (Header): `14sp`, `FontWeight.w600`, `maxLines: 1`, `TextOverflow.ellipsis`.
  * Cell Score: `19sp`, `FontWeight.w500`, `tabularFigures`.
  * Cell Multi-Term Subtext: `11sp`, `FontWeight.w400`, `inkSecondary`, `maxLines: 1`, `TextOverflow.ellipsis` (e.g., `10+10+5`).
  * Round Index: `12sp`, `FontWeight.w500`, `inkSecondary`, `tabularFigures`.

### 6.3 Tactile Haptics
* Digit / Operator / Backspace tap: `HapticFeedback.selectionClick()`
* Commit score / Next player: `HapticFeedback.lightImpact()`
* Finish round / Reset game / Long-press action: `HapticFeedback.mediumImpact()`

---

## 7. Detailed Screen & Component Specifications

### 7.1 Main Scorepad Screen (`ScorepadScreen`)

#### Top AppBar (Compact, Single-Row)
* **Leading / Title:** `"ScratchPaper"` (or custom game title if set). Tapping the title allows quick editing of an optional game name (e.g., `"Book & Run"`).
* **Actions (Max 3 visible controls to prevent clutter):**
  1. **Win Mode Pill (`High 🏆` / `Low 🏆`):** Compact tappable pill button. Single tap toggles `WinCondition.highWins` ↔ `WinCondition.lowWins` with an immediate subtle snackbar or animated trophy shift (`"Lowest score wins"` / `"Highest score wins"`).
  2. **Wakelock Toggle Icon:** `Icons.light_mode` / `Icons.bedtime_off` (filled/tinted when ON, outlined when OFF). Defaults to **ON**. Tooltip: `"Keep screen awake"`.
  3. **Overflow Menu (`Icons.more_vert`):**
     * `Add Player`
     * `Clear Scores (Keep Players)`
     * `New Blank Game`
     * `Past Games`
     * `Appearance` (System / Light / Dark)

#### Synchronized 2D Scorepad Grid (`ScorepadGrid`)
To support 2 players cleanly filling the screen AND 8+ players smoothly scrolling horizontally **with zero scroll-sync jitter**:

* **Layout Math (`LayoutBuilder`):**
  * `const double roundGutterWidth = 34.0;`
  * `const double addPlayerColWidth = 48.0;`
  * `const double minPlayerColWidth = 88.0;`
  * `availableForPlayers = constraints.maxWidth - roundGutterWidth - addPlayerColWidth;`
  * `playerColWidth = math.max(minPlayerColWidth, availableForPlayers / players.length);`
  * `totalContentWidth = roundGutterWidth + (playerColWidth * players.length) + addPlayerColWidth;`
* **Widget Tree Structure:**
  ```dart
  SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    controller: _horizontalController,
    child: SizedBox(
      width: totalContentWidth,
      height: constraints.maxHeight,
      child: Column(
        children: [
          _buildStickyHeaderRow(playerColWidth), // Always stays pinned at top
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              controller: _verticalController,
              // +1 trailing "tap to add round" phantom row + bottom padding for FAB
              itemCount: rounds.length + 1,
              padding: const EdgeInsets.only(bottom: 96),
              itemBuilder: (context, index) {
                if (index == rounds.length) {
                  return _buildNewRoundPlaceholderRow(playerColWidth);
                }
                return RoundRow(...);
              },
            ),
          ),
        ],
      ),
    ),
  )
  ```
* **Why this structure excels:**
  * Sticky vertical header and scrolling rows share the exact same horizontal scroll container—zero frame lag.
  * For 2–4 players on portrait phones, `totalContentWidth == constraints.maxWidth`, so horizontal scrolling does not even activate.
  * When adding a 5th+ player, the grid seamlessly unlocks horizontal scrolling and auto-scrolls smoothly to reveal the newly added player column.

#### Sticky Player Header Cell (`PlayerHeaderCell`)
* Height: `84.0` logical px.
* Top row: Player Name (centered) + compact circular `D` badge (`16x16`) if `index == game.dealerIndex`.
* Bottom row: Running Total (`28sp`) + Trophy icon (`16sp`, `leaderGold`) inline to the right if `leaderPlayerIds.contains(player.id)`.
* **Interactions:**
  * **Tap:** Opens `PlayerEditorSheet` for that player (Rename, Set as Dealer, Move Left/Right, Remove).
  * **Long-Press:** Immediately sets that player as the current Dealer (with haptic + brief feedback `"Sam is now dealing"`).
* **Far-Right Header Cell (`48px` wide):** Centered `+` icon button (`Icons.person_add_alt_1`) to immediately add a player.

#### Round Row & Score Cell (`RoundRow`, `ScoreCell`)
* Row height: `56.0` logical px, separated by a `1px` `ruleLine` horizontal divider.
* Left gutter (`34px`): Round number (`1`, `2`, `3`...) followed by a subtle vertical `marginAccent` line.
  * Long-pressing a round number opens a compact action sheet: `"Edit Round Label"` (e.g., `"2 Books"` for Book & Run) or `"Delete Round"` (with Undo snackbar).
* **Score Cell (`ScoreCell`):**
  * Centered `entry.total` if `entry.isNotEmpty`, otherwise subtle centered `·` or blank space.
  * If `entry.hasMultipleTerms`, displays `entry.formattedExpression` in `11sp` muted ink directly beneath the total.
  * If currently being edited in the keypad sheet, renders a `2px` `brandPrimary` highlight border and soft tint (`brandPrimary.withValues(alpha: 0.08)`).
  * **Tap:** Opens `ScoreKeypadSheet` directly on `(roundIndex, playerIndex)`.
* **Trailing Placeholder Row:** Displays the next round number (`rounds.length + 1`) in muted ink with light blank cells. Tapping *any* cell in this row automatically appends a new round and opens the keypad for that exact player! (Supports asynchronous/mid-round scoring seamlessly.)

#### Bottom Floating Action Button
* Positioned bottom-center or bottom-right (`FloatingActionButton.extended`):
  * Label: **`Add Round`** (if latest round is complete or no rounds exist) OR **`Finish Round N`** (if latest round has some blank cells).
  * **Tap behavior:**
    * If the latest round is incomplete, opens `ScoreKeypadSheet` on the latest round focused on the **first player with an empty cell**.
    * Otherwise, creates a new round, scrolls the vertical `ListView` to the bottom, and opens `ScoreKeypadSheet` starting on the **player to the left of the dealer** (`(dealerIndex + 1) % players.length`), or Player 1 if no dealer is set.

---

### 7.2 Score Keypad Bottom Sheet (`ScoreKeypadSheet`)

Presented via `showModalBottomSheet` with:
* `isScrollControlled: true`
* `barrierColor: Colors.black.withValues(alpha: 0.18)` (light scrim so the user can still clearly see the scorepad above!)
* When opened, the scorepad automatically scrolls vertically and horizontally so the highlighted active cell sits visibly above the sheet.

#### Sheet Layout (Top to Bottom)
1. **Player Switcher Bar (Height `48px`):**
   * Left arrow `<` | Horizontal scrollable/tappable chips or centered **Player Name · Round N** | Right arrow `>`.
   * Tapping `<` or `>` (or swiping horizontally on the display bar) commits the current expression and switches directly to the adjacent player in the same round!
2. **Expression & Preview Readout (Height `76px`):**
   * Top-left muted tag: `Total: 85 → 110` (updates live on every keypress).
   * Top-right expression tape: `10 + 10 + 5` (right-aligned, auto-scrolls horizontally if long).
   * Bottom-right primary readout: `= 25` (or `25` if single term; muted `0` placeholder if empty) in `32sp` bold tabular numerals.
3. **4×4 Tactile Keypad Grid (`KeypadGrid`):**
   Each button has minimum height `56px` (scales comfortably up to `64px`), `12px` border radius, `8px` spacing.

```text
┌─────────┬─────────┬─────────┬─────────────┐
│    7    │    8    │    9    │      ⌫      │  (Long-press ⌫ = Clear)
├─────────┼─────────┼─────────┼─────────────┤
│    4    │    5    │    6    │      +      │  (Add term)
├─────────┼─────────┼─────────┼─────────────┤
│    1    │    2    │    3    │      −      │  (Subtract / negative)
├─────────┼─────────┼─────────┼─────────────┤
│    C    │    0    │  Done   │   Next →    │
└─────────┴─────────┴─────────┴─────────────┘
```

#### Smart `Next →` vs. `Done` Behavior
* **`Done`:** Commits current expression to `(roundIndex, playerIndex)` and closes the bottom sheet.
* **`Next →`:** Commits current expression and advances to the next player in circular order (`(currentIndex + 1) % players.length`) within the same round.
  * Tracks a `Set<String> visitedInSession` during the open sheet session.
  * When the current player is the **last unvisited player** in the round, the `Next →` button label dynamically changes to **`Finish ✓`** (accented). Tapping it commits the score, **automatically advances `dealerIndex`** (if this completed the latest round), and closes the sheet.
* **Dismissal (swipe down or tap scrim):** Auto-commits any valid entered expression so users never accidentally lose a score they just typed! (If they want to discard/blank a cell, they tap `C` then `Done`.)
* **Cleanup of Empty Trailing Round:** If the user tapped `Add Round`, entered nothing for anyone, and dismissed the sheet, automatically prune the empty trailing round so blank ghost rows never accumulate.

---

### 7.3 Secondary Sheets

#### `PlayerEditorSheet` (Add / Edit Player)
* **Add Mode (triggered by `+` icon):**
  * Auto-focused `TextField` with placeholder `"Player ${players.length + 1}"`, `textCapitalization: TextCapitalization.words`, `maxLength: 24`.
  * Two buttons: **`Add & Next`** (adds player, clears field, keeps keyboard open for rapid roster entry) and **`Done`** (adds player if non-empty and closes).
* **Edit Mode (triggered by tapping a player header):**
  * Pre-filled `TextField` for instant renaming.
  * Quick action tiles:
    * `Set as Dealer` (shows checkmark if active)
    * `Move Left` / `Move Right` (reorder columns to match table seating!)
    * `Remove Player` (disabled if only 1 player remains; prompts confirmation if the player has existing scores).

#### `ResetOptionsSheet` & Undo Flow
Triggered from the overflow menu (`Clear Scores` / `New Game`):
* **Clear Scores (Keep Players):**
  1. If `currentGame.hasAnyScores`, saves a snapshot of `currentGame` into `gameHistory`.
  2. Saves an in-memory `UndoSnapshot` on `GameController`.
  3. Starts a fresh `GameSession` preserving `players`, `winCondition`, and incrementing `dealerIndex` by 1.
  4. Displays a `SnackBar` for 5 seconds: `"Scores cleared"` with an **`Undo`** action that restores the exact previous game and removes the archive duplicate.
* **New Blank Game:** Same archiving + Undo protection, resets to 2 default players (`Player 1`, `Player 2`).

#### `GameHistorySheet`
* Lists up to 50 archived games sorted by `updatedAt` descending.
* Each list tile displays:
  * Title (or `"Card Game"`), relative date (`Dec 28, 2026`), round count (`8 rounds`).
  * Winner summary pill (`🏆 Mom (45)`).
  * Tap to **Resume Game** (archives the current active game if it has scores, swaps selected game to active).
  * Swipe-to-dismiss to delete from history (with Undo snackbar).

---

## 8. State Management & Persistence Specification

### 8.1 `GameController` (`lib/state/game_controller.dart`)
```dart
class GameController extends ChangeNotifier {
  GameController({
    required StorageService storage,
    required WakelockService wakelock,
  })  : _storage = storage,
        _wakelock = wakelock;

  final StorageService _storage;
  final WakelockService _wakelock;

  late GameSession _activeGame;
  List<GameSession> _history = [];
  ThemeMode _themeMode = ThemeMode.system;
  bool _keepScreenAwake = true;
  GameSession? _undoSnapshot;
  List<GameSession>? _undoHistorySnapshot;

  // Public read-only getters
  GameSession get activeGame => _activeGame;
  List<GameSession> get history => List.unmodifiable(_history);
  ThemeMode get themeMode => _themeMode;
  bool get keepScreenAwake => _keepScreenAwake;
  bool get canUndo => _undoSnapshot != null;

  Future<void> initialize() async {
    _themeMode = _storage.loadThemeMode();
    _keepScreenAwake = _storage.loadWakelockEnabled();
    _history = _storage.loadHistory();
    _activeGame = _storage.loadActiveGame() ?? _createDefaultGame();
    await _wakelock.setEnabled(_keepScreenAwake);
    notifyListeners();
  }

  // Core mutations (each calls _commitGameUpdate()):
  void addPlayer(String name);
  void renamePlayer(String playerId, String newName);
  void reorderPlayer(int oldIndex, int newIndex);
  void removePlayer(String playerId);
  void setDealer(int? playerIndex);
  void toggleWinCondition();
  void setGameTitle(String? title);

  int ensureActiveRound(); // Returns index of incomplete last round, or appends new round
  void setScore({required int roundIndex, required String playerId, required ScoreEntry entry});
  void setRoundLabel(int roundIndex, String? label);
  void deleteRound(int roundIndex);
  void pruneEmptyTrailingRound();
  void advanceDealer();

  void clearScoresKeepPlayers();
  void startNewBlankGame();
  void resumeFromHistory(String gameId);
  void deleteFromHistory(String gameId);
  void undoLastDestructiveAction();

  Future<void> setThemeMode(ThemeMode mode);
  Future<void> toggleWakelock();
}
```

### 8.2 `StorageService` (`lib/services/storage_service.dart`)
```dart
abstract interface class StorageService {
  GameSession? loadActiveGame();
  Future<void> saveActiveGame(GameSession game);

  List<GameSession> loadHistory();
  Future<void> saveHistory(List<GameSession> games);

  ThemeMode loadThemeMode();
  Future<void> saveThemeMode(ThemeMode mode);

  bool loadWakelockEnabled();
  Future<void> saveWakelockEnabled(bool enabled);
}
```
* **Initialization:** Create `SharedPreferencesWithCache` during `main()` using an explicit `allowList` containing only the 4 keys (`active_game_v1`, `game_history_v1`, `pref_theme_mode`, `pref_wakelock_enabled`).
* **Corruption Resilience:** Wrap `jsonDecode` + `fromJson` in `try/catch (FormatException | TypeError)`. If corrupted data is ever encountered, log in debug mode and safely return `null` / `[]` rather than crashing on launch.
* **History Cap:** Automatically trim `_history` to the 50 most recent games before persisting.

### 8.3 `WakelockService` & App Lifecycle
* Hook into Flutter's `AppLifecycleListener` inside `ScratchPaperApp`:
  * On `onResume`: if `controller.keepScreenAwake == true`, re-assert `WakelockPlus.enable()`.
  * On `onPause` / `onInactive`: OS automatically handles background sleep; no extra wake locks held in background.

---

## 9. Platform & Store Configuration

### 9.1 Android (`android/app/build.gradle.kts` & `AndroidManifest.xml`)
* `namespace = "dev.suragch.scratchpaper"`
* `applicationId = "dev.suragch.scratchpaper"`
* `minSdk = 24`, `targetSdk = 35` (or current Flutter default)
* `AndroidManifest.xml`:
  * `android:label="ScratchPaper"`
  * Remove any unneeded permissions (no `INTERNET` permission needed in release `AndroidManifest.xml`—guarantees "Zero data collected" privacy badge!).
* Enable edge-to-edge rendering in `main.dart`:
  ```dart
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  ```

### 9.2 iOS (`ios/Runner/Info.plist` & Xcode Project)
* `PRODUCT_BUNDLE_IDENTIFIER = dev.suragch.scratchpaper`
* `CFBundleDisplayName`: `ScratchPaper`
* `CFBundleName`: `ScratchPaper`
* `UISupportedInterfaceOrientations`: Enable Portrait, Landscape Left, Landscape Right (table-side landscape play is great for 6+ players!).
* Privacy Manifest (`PrivacyInfo.xcprivacy`): Declare `NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1` (required by Apple for `shared_preferences` / `NSUserDefaults`).

---

## 10. Accessibility & Edge-Case Checklist

1. **Dynamic Font Scaling:**
   * Allow system text scaling across the app, clamping `textScaler` gracefully inside dense keypad buttons and fixed-height header cells (`TextScaler.linear(scale.clamp(1.0, 1.35))`) to prevent overflow while respecting accessibility settings.
2. **Screen Reader (`Semantics`) Support:**
   * Score cells: `Semantics(button: true, label: 'Round ${r+1}, ${player.name}, ${entry.isEmpty ? "blank" : "${entry.total} points"}', hint: 'Tap to enter score')`.
   * Keypad buttons: Explicit labels (`Backspace`, `Plus`, `Minus`, `Clear`, `Done`, `Next player`).
3. **Edge Cases Handled:**
   * **Single player remaining:** Prevent deleting the last player (disable button with helper text `"Need at least 1 player"`).
   * **Deleting the current dealer:** Re-clamp `dealerIndex` (`dealerIndex % newPlayers.length`) so it never goes out of bounds.
   * **Negative running totals:** Fully supported (e.g., *Spades* sets, *Hearts* negative variants, *Golf*). Leader logic handles negative numbers accurately in both `highWins` and `lowWins`.
   * **Large numbers:** `maxDigitsPerTerm = 6` prevents overflow; header total uses `FittedBox(fit: BoxFit.scaleDown)` so a 6-digit score like `125,400` shrinks gracefully inside its column instead of clipping.
   * **Accidental tap on blank cell:** Opening keypad on an empty cell and tapping `Done` or dismissing without typing anything leaves the cell blank (does **not** insert a `0`). Explicitly tapping `0` then `Done` inserts `[0]`.

---

## 11. Testing Plan

### 11.1 Unit Tests (`test/logic/` & `test/models/`)
* **`score_expression_controller_test.dart`:**
  * Empty entry returns `ScoreEntry.empty()`.
  * Single explicit zero (`0`) returns `ScoreEntry([0])`.
  * Multi-term addition (`10 + 10 + 5`) produces `[10, 10, 5]` and `total == 25`.
  * Mixed addition/subtraction (`25 - 10 + 5`) produces `[25, -10, 5]` and `total == 20`.
  * Leading unary minus (`-15 + 5`) produces `[-15, 5]` and `total == -10`.
  * Operator replacement (`10 +` followed by `-` produces `10 -`).
  * Dangling operator on commit (`10 +` committed produces `[10]`).
  * Backspace walking backwards across multiple terms and operators.
  * Loading existing multi-term entry `[10, 5]` and appending `+ 15` produces `[10, 5, 15]`.
  * Overflow guard stops at 6 digits per term.
* **`game_session_test.dart`:**
  * Leader calculation for `highWins`, `lowWins`, ties, negative scores, and zero-score initial state.
  * Full `toJson` / `fromJson` round-trip equality.
* **`game_controller_test.dart` (using fake `InMemoryStorageService` & `FakeWakelockService`):**
  * Add/rename/reorder/remove players (verifying `dealerIndex` updates safely).
  * `clearScoresKeepPlayers()` archives game, preserves roster, advances dealer, and `undoLastDestructiveAction()` restores exact prior state.
  * `pruneEmptyTrailingRound()` removes blank rows without removing rows containing explicit `[0]`.

### 11.2 Widget Tests (`test/ui/`)
* **`scorepad_screen_test.dart`:**
  * Cold start renders 2 default players (`Player 1`, `Player 2`) with `0` totals and no trophy.
  * Tap `+` in header → add `"Alice"` → verify column appears.
  * Tap `Add Round` → enter `10 + 5` → tap `Next →` → verify Player 1 shows `15` and subtext `10 + 5` while sheet advances to Player 2.
  * Tap existing score cell (`15`) → tap `+` `20` → tap `Done` → verify cell updates to `35` (`10 + 5 + 20`).
  * Toggle `High` / `Low` pill → verify trophy moves from highest total to lowest total.
  * Add 6 players → verify horizontal scrolling works without layout overflow errors (`tester.takeException() == null`).

---

## 12. Phased Implementation Roadmap

### Phase 1: Foundation & Pure Logic
1. Run `flutter create --org dev.suragch --project-name scratchpaper`.
2. Configure `pubspec.yaml`, Android `build.gradle.kts`, and iOS `Info.plist` / `PrivacyInfo.xcprivacy`.
3. Implement `models/` (`WinCondition`, `ScoreEntry`, `Player`, `Round`, `GameSession`).
4. Implement `logic/score_expression_controller.dart`.
5. Implement `services/storage_service.dart` and `services/wakelock_service.dart`.
6. Write and pass all Phase 1 unit tests (`flutter test`).

### Phase 2: State Layer & Core Scorepad UI
1. Implement `state/game_controller.dart` and wire initialization in `main.dart`.
2. Implement `app/theme.dart` (Warm Paper Light + Night Table Dark).
3. Build `ScorepadScreen`, `ScorepadGrid`, `PlayerHeaderCell`, `RoundRow`, and `ScoreCell`.
4. Implement `PlayerEditorSheet` (add, rename, reorder, set dealer, remove).

### Phase 3: Calculator Keypad & Round Workflow
1. Build `ScoreKeypadSheet`, `ExpressionDisplay`, and `KeypadGrid` with haptics.
2. Connect cell tap (single-cell / mid-round edit) and FAB tap (sequential round flow).
3. Implement auto-scroll to keep the active cell visible above the bottom sheet.
4. Implement automatic dealer advance on round completion and empty trailing round pruning.

### Phase 4: History, Reset, Undo & Polish
1. Build `ResetOptionsSheet`, `GameHistorySheet`, and Undo snackbar flow.
2. Add optional long-press round labeling and round deletion.
3. Wire `AppLifecycleListener` for reliable wakelock re-assertion.
4. Design adaptive launcher icon (clean paper pad + pencil/tally mark in Ballpoint Blue on Warm Paper) and native splash screen.

### Phase 5: Verification & Release
1. Run full unit + widget test suite across small phone (`360x640`), standard phone, landscape, and tablet viewport sizes.
2. Manual QA with real card games (*Book and Run*, *Tens*, *Hearts*, *Spades*) verifying screen-awake behavior, dark mode glare, and one-handed thumb reach on the keypad.
3. Build release artifacts (`flutter build appbundle` / `flutter build ipa`) under `dev.suragch.scratchpaper`.