import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../logic/score_expression_controller.dart';
import '../../models/game_session.dart';
import '../../models/score_entry.dart';
import 'expression_display.dart';
import 'keypad_grid.dart';

/// Tracks the uncommitted score currently open inside [ScoreKeypadSheet] so
/// dismissing the sheet via swipe or scrim tap can still auto-commit safely.
class PendingScoreDraft {
  PendingScoreDraft({
    required this.roundIndex,
    required this.playerId,
    required this.originalEntry,
    required this.entry,
    required this.hasChanged,
  });

  int roundIndex;
  String playerId;
  ScoreEntry originalEntry;
  ScoreEntry entry;
  bool hasChanged;

  bool get isWipeOfExistingScore => originalEntry.isNotEmpty && entry.isEmpty;
}

class ScoreKeypadSheet extends StatefulWidget {
  const ScoreKeypadSheet({
    super.key,
    required this.game,
    required this.roundIndex,
    required this.playerIndex,
    required this.draft,
    required this.onCommit,
    required this.onActiveCellChanged,
    required this.onClose,
    required this.onDismiss,
  });

  final GameSession game;
  final int roundIndex;
  final int playerIndex;
  final PendingScoreDraft draft;
  final void Function(
    int roundIndex,
    String playerId,
    ScoreEntry entry, {
    required bool clearedExisting,
  }) onCommit;
  final void Function(int roundIndex, int playerIndex) onActiveCellChanged;
  final VoidCallback onClose;
  final VoidCallback onDismiss;

  @override
  State<ScoreKeypadSheet> createState() => ScoreKeypadSheetState();
}

class ScoreKeypadSheetState extends State<ScoreKeypadSheet> {
  final ScoreExpressionController _expression = ScoreExpressionController();

  late int _currentRoundIndex;
  late int _currentPlayerIndex;
  late ScoreEntry _originalEntry;
  late int _basePlayerTotal;
  String? _roundLabel;
  final Set<String> _visitedPlayerIds = {};

  double _swipeAccumulatedDx = 0;
  double _dismissDragDy = 0;

  @override
  void initState() {
    super.initState();
    _loadCell(
      widget.roundIndex,
      widget.playerIndex,
      resetVisited: true,
      notifyParent: false,
    );
    _expression.addListener(_syncDraft);
  }

  @override
  void didUpdateWidget(ScoreKeypadSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    final roundChanged = widget.roundIndex != _currentRoundIndex;
    final playerChanged = widget.playerIndex != _currentPlayerIndex;
    if (roundChanged || playerChanged) {
      _loadCell(
        widget.roundIndex,
        widget.playerIndex,
        resetVisited: roundChanged,
        notifyParent: false,
      );
    } else if (_currentRoundIndex < widget.game.rounds.length) {
      _roundLabel = widget.game.rounds[_currentRoundIndex].label;
    }
  }

  @override
  void dispose() {
    _expression.removeListener(_syncDraft);
    _expression.dispose();
    super.dispose();
  }

  void _loadCell(
    int roundIndex,
    int playerIndex, {
    bool resetVisited = false,
    bool notifyParent = true,
  }) {
    final safeRound = roundIndex.clamp(0, widget.game.rounds.length - 1);
    final safePlayer = playerIndex.clamp(0, widget.game.players.length - 1);
    final player = widget.game.players[safePlayer];
    final round = widget.game.rounds[safeRound];
    final existing = round.entryFor(player.id);

    _currentRoundIndex = safeRound;
    _currentPlayerIndex = safePlayer;
    _roundLabel = round.label;
    _originalEntry = existing;
    _basePlayerTotal = widget.game.totalForPlayer(player.id);
    if (resetVisited) {
      _visitedPlayerIds.clear();
    }
    _visitedPlayerIds.add(player.id);

    _expression.load(existing);
    _syncDraft();

    if (notifyParent) {
      widget.onActiveCellChanged(_currentRoundIndex, _currentPlayerIndex);
    }
  }

  void _syncDraft() {
    if (_currentPlayerIndex >= widget.game.players.length) return;
    final player = widget.game.players[_currentPlayerIndex];
    final current = _expression.toScoreEntry();
    widget.draft
      ..roundIndex = _currentRoundIndex
      ..playerId = player.id
      ..originalEntry = _originalEntry
      ..entry = current
      ..hasChanged = current != _originalEntry;
  }

  void commitCurrent() {
    if (_currentPlayerIndex >= widget.game.players.length) return;
    final player = widget.game.players[_currentPlayerIndex];
    final entry = _expression.toScoreEntry();
    final clearedExisting = _originalEntry.isNotEmpty && entry.isEmpty;
    if (entry != _originalEntry) {
      widget.onCommit(
        _currentRoundIndex,
        player.id,
        entry,
        clearedExisting: clearedExisting,
      );
      _originalEntry = entry;
    }
    widget.draft
      ..originalEntry = _originalEntry
      ..hasChanged = false;
  }

  void _switchToPlayer(int nextIndex) {
    final players = widget.game.players;
    if (players.length <= 1) return;
    HapticFeedback.lightImpact();
    commitCurrent();
    final wrapped =
        (nextIndex % players.length + players.length) % players.length;
    setState(() {
      _loadCell(_currentRoundIndex, wrapped);
    });
  }

  bool get _isFinishAction {
    final players = widget.game.players;
    if (players.length <= 1) return true;
    return players.every((p) => _visitedPlayerIds.contains(p.id));
  }

  void _handleDone() {
    HapticFeedback.lightImpact();
    commitCurrent();
    widget.onClose();
  }

  void _handleNextOrFinish() {
    commitCurrent();
    if (_isFinishAction) {
      HapticFeedback.mediumImpact();
      widget.onClose();
      return;
    }
    HapticFeedback.lightImpact();
    final players = widget.game.players;
    final nextIndex = (_currentPlayerIndex + 1) % players.length;
    setState(() {
      _loadCell(_currentRoundIndex, nextIndex);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final players = widget.game.players;
    final safePlayerIndex = _currentPlayerIndex.clamp(0, players.length - 1);
    final player = players[safePlayerIndex];
    final hasMultiplePlayers = players.length > 1;
    final roundLabel = _roundLabel;
    final roundText = (roundLabel != null && roundLabel.isNotEmpty)
        ? 'Round ${_currentRoundIndex + 1} ($roundLabel)'
        : 'Round ${_currentRoundIndex + 1}';

    return Transform.translate(
      offset: Offset(0, _dismissDragDy),
      child: Material(
        color: palette.paperBackground,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle + player switcher header (swipe left/right to switch
              // players, drag down to dismiss).
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => _swipeAccumulatedDx = 0,
                onHorizontalDragUpdate: (details) {
                  _swipeAccumulatedDx += details.delta.dx;
                },
                onHorizontalDragEnd: (_) {
                  if (_swipeAccumulatedDx > 48) {
                    _switchToPlayer(_currentPlayerIndex - 1);
                  } else if (_swipeAccumulatedDx < -48) {
                    _switchToPlayer(_currentPlayerIndex + 1);
                  }
                  _swipeAccumulatedDx = 0;
                },
                onVerticalDragStart: (_) => _dismissDragDy = 0,
                onVerticalDragUpdate: (details) {
                  final next = (_dismissDragDy + details.delta.dy)
                      .clamp(0.0, 220.0);
                  if (next != _dismissDragDy) {
                    setState(() => _dismissDragDy = next);
                  }
                },
                onVerticalDragEnd: (details) {
                  final shouldDismiss = _dismissDragDy > 60 ||
                      (details.primaryVelocity ?? 0) > 300;
                  if (shouldDismiss) {
                    setState(() => _dismissDragDy = 0);
                    widget.onDismiss();
                  } else if (_dismissDragDy != 0) {
                    setState(() => _dismissDragDy = 0);
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 2),
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.ruleLine,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Previous player',
                            onPressed: hasMultiplePlayers
                                ? () => _switchToPlayer(_currentPlayerIndex - 1)
                                : null,
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  player.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: palette.inkPrimary,
                                  ),
                                ),
                                Text(
                                  roundText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: palette.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Next player',
                            onPressed: hasMultiplePlayers
                                ? () => _switchToPlayer(_currentPlayerIndex + 1)
                                : null,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ExpressionDisplay(
                expression: _expression,
                basePlayerTotal: _basePlayerTotal,
                originalCellTotal: _originalEntry.total,
              ),
              KeypadGrid(
                onDigit: _expression.appendDigit,
                onPlus: _expression.tapPlus,
                onMinus: _expression.tapMinus,
                onBackspace: _expression.backspace,
                onClear: _expression.clear,
                onDone: _handleDone,
                onNext: _handleNextOrFinish,
                isFinishAction: _isFinishAction,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
