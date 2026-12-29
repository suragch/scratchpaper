# ScratchPaper

A simple, intuitive digital scorepad for card games built with Flutter.

## Features

- **Scorepad Grid** — Track players across columns with live running totals and a trophy indicator for the current leader.
- **Inline Calculator Keypad** — Tap any score cell (or start a new round row) to enter single or multi-term scores like `10 + 10 - 5`. Displays the expression tape, live total, and projected player total as you type.
  - Swipe left/right on the keypad header (or use the arrow buttons / `Next →`) to move between players.
  - Hold backspace to clear, or swipe down on the header to dismiss.
- **High / Low Win Mode** — Toggle between highest score wins and lowest score wins directly from the app bar.
- **Player & Round Management** — Add, rename, reorder (Move Left / Move Right), or remove players. Long-press a round number to edit its label or delete the round.
- **Saved Presets** — Recent player names and game titles appear as quick-select chips. Selecting a remembered game title automatically restores its saved win mode. Long-press a chip to remove it.
- **Past Games & Undo** — Starting a new game (*Clear Scores (Keep Players)* or *Start Fresh*) automatically saves games to **Past Games**, where you can resume or delete them. Destructive actions provide an Undo snackbar.
- **Offline Local Storage** — Automatically persists the active game, history, and presets on-device with SQLite (`sqflite`), with one-time migration from legacy `SharedPreferences` data and backup handling if a saved active game cannot be read.
- **Light & Dark Mode** — Follows your device's system theme.
- **Keep Screen Awake** — Uses `wakelock_plus` to keep the screen on while playing (reasserted when resuming the app).

## Supported Platforms

Project configurations are included for:

- Android
- iOS
- macOS

## Getting Started

Requires a Flutter SDK matching the Dart constraint in [`pubspec.yaml`](pubspec.yaml) (`sdk: ^3.14.4`).

```sh
flutter pub get
flutter run
```

### Tests and Analysis

```sh
flutter test
flutter analyze
```

## Project Structure

```text
lib/
├── app/       # App widget, light/dark themes, and service locator
├── logic/     # Score expression calculator state machine
├── models/    # Game session, player, round, score entry, win condition, and preset models
├── services/  # SQLite storage service and wakelock wrapper
├── state/     # GameController state management, undo, and serialized writes
└── ui/
    ├── keypad/    # Inline calculator keypad sheet and expression display
    ├── scorepad/  # Main scorepad screen, grid, headers, and cells
    └── sheets/    # Modals for players, game name, presets, reset options, and history
test/          # Unit and widget tests
```

## License

This project is dedicated to the public domain under the [CC0 1.0 Universal](LICENSE) license.
