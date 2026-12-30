import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../models/score_entry.dart';
import '../../models/win_condition.dart';
import '../../state/game_controller.dart';
import '../keypad/score_keypad_sheet.dart';
import '../sheets/game_history_sheet.dart';
import '../sheets/game_name_sheet.dart';
import '../sheets/player_editor_sheet.dart';
import '../sheets/reset_options_sheet.dart';
import 'scorepad_grid.dart';

enum _OverflowAction {
  newGame,
  pastGames,
}

class ScorepadScreen extends StatefulWidget {
  const ScorepadScreen({
    super.key,
    required this.controller,
  });

  final GameController controller;

  @override
  State<ScorepadScreen> createState() => _ScorepadScreenState();
}

class _ScorepadScreenState extends State<ScorepadScreen>
    with SingleTickerProviderStateMixin {
  final ScorepadGridController _gridController = ScorepadGridController();
  final GlobalKey<ScoreKeypadSheetState> _keypadKey =
      GlobalKey<ScoreKeypadSheetState>();

  late final AnimationController _sheetAnimationController;
  late final Animation<Offset> _sheetSlideAnimation;

  PendingScoreDraft? _draft;
  int? _activeRoundIndex;
  int? _activePlayerIndex;
  int? _sheetRoundIndex;
  int? _sheetPlayerIndex;
  bool _isKeypadOpen = false;
  bool _isNewRoundOpen = false;

  @override
  void initState() {
    super.initState();
    _sheetAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _sheetSlideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _sheetAnimationController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _sheetAnimationController.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && !_isKeypadOpen && mounted) {
        setState(() {
          _sheetRoundIndex = null;
          _sheetPlayerIndex = null;
          _draft = null;
        });
      }
    });
    widget.controller.saveError.addListener(_onSaveError);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notice = widget.controller.consumeStartupNotice();
      if (notice != null) {
        _showSnackBar(notice, duration: const Duration(seconds: 6));
      }
    });
  }

  @override
  void dispose() {
    _sheetAnimationController.dispose();
    widget.controller.saveError.removeListener(_onSaveError);
    super.dispose();
  }

  void _onSaveError() {
    final error = widget.controller.saveError.value;
    if (error == null || !mounted) return;
    _showSnackBar(error, duration: const Duration(seconds: 4));
    widget.controller.clearSaveError();
  }

  void _showSnackBar(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        action: (actionLabel != null && onAction != null)
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
    );
  }

  double _estimatedSheetHeight(BuildContext context) {
    return MediaQuery.sizeOf(context).height < 620 ? 382.0 : 422.0;
  }

  void _handleKeypadCommit(
    int rIndex,
    String playerId,
    ScoreEntry entry, {
    required bool clearedExisting,
  }) {
    widget.controller.setScore(
      roundIndex: rIndex,
      playerId: playerId,
      entry: entry,
      recordUndo: clearedExisting,
    );
    if (clearedExisting && mounted) {
      _showSnackBar(
        'Score cleared',
        actionLabel: 'Undo',
        onAction: widget.controller.undoLastDestructiveAction,
        duration: const Duration(seconds: 5),
      );
    }
  }

  void _handleActiveCellChanged(int rIndex, int pIndex) {
    if (!mounted) return;
    final estimatedSheetHeight = _estimatedSheetHeight(context);
    setState(() {
      _activeRoundIndex = rIndex;
      _activePlayerIndex = pIndex;
      _sheetRoundIndex = rIndex;
      _sheetPlayerIndex = pIndex;
    });
    _gridController.scrollToCell(
      rIndex,
      pIndex,
      bottomObstruction: estimatedSheetHeight,
    );
  }

  void _openKeypad({
    required int roundIndex,
    required int playerIndex,
    bool isNewRound = false,
    bool pruneTrailingEmpty = true,
  }) {
    var game = widget.controller.activeGame;
    if (game.players.isEmpty ||
        roundIndex < 0 ||
        roundIndex >= game.rounds.length) {
      return;
    }

    final clampedPlayer = playerIndex.clamp(0, game.players.length - 1);
    final estimatedSheetHeight = _estimatedSheetHeight(context);

    // If the keypad is already open, transition immediately to the tapped cell.
    if (_isKeypadOpen) {
      if (roundIndex == _activeRoundIndex &&
          clampedPlayer == _activePlayerIndex) {
        return;
      }
      _keypadKey.currentState?.commitCurrent();
      if (pruneTrailingEmpty && roundIndex != _activeRoundIndex) {
        widget.controller.pruneEmptyTrailingRound();
      }
      game = widget.controller.activeGame;
      if (roundIndex >= game.rounds.length) {
        _closeKeypad(commitDraft: false);
        return;
      }

      setState(() {
        _activeRoundIndex = roundIndex;
        _activePlayerIndex = clampedPlayer;
        _sheetRoundIndex = roundIndex;
        _sheetPlayerIndex = clampedPlayer;
        _isNewRoundOpen = isNewRound;
      });
      _gridController.scrollToCell(
        roundIndex,
        clampedPlayer,
        bottomObstruction: estimatedSheetHeight,
      );
      return;
    }

    final player = game.players[clampedPlayer];
    final initialEntry = game.rounds[roundIndex].entryFor(player.id);
    final draft = PendingScoreDraft(
      roundIndex: roundIndex,
      playerId: player.id,
      originalEntry: initialEntry,
      entry: initialEntry,
      hasChanged: false,
    );

    setState(() {
      _draft = draft;
      _isKeypadOpen = true;
      _isNewRoundOpen = isNewRound;
      _activeRoundIndex = roundIndex;
      _activePlayerIndex = clampedPlayer;
      _sheetRoundIndex = roundIndex;
      _sheetPlayerIndex = clampedPlayer;
    });

    _sheetAnimationController.forward();
    _gridController.scrollToCell(
      roundIndex,
      clampedPlayer,
      bottomObstruction: estimatedSheetHeight,
    );
  }

  void _dismissKeypad() {
    _closeKeypad(commitDraft: true);
  }

  void _closeKeypad({required bool commitDraft}) {
    if (!_isKeypadOpen) return;

    final draft = _draft;
    final wasNewRound = _isNewRoundOpen;
    final lastRoundIndex = _activeRoundIndex;

    // Auto-commit non-empty edits on dismiss, but never auto-commit wiping an
    // existing score to blank unless the user tapped Done/Next or switched cells.
    if (commitDraft &&
        draft != null &&
        draft.hasChanged &&
        !draft.isWipeOfExistingScore) {
      widget.controller.setScore(
        roundIndex: draft.roundIndex,
        playerId: draft.playerId,
        entry: draft.entry,
      );
    }

    // Clean up empty trailing round so blank ghost rows never accumulate.
    widget.controller.pruneEmptyTrailingRound();

    setState(() {
      _isKeypadOpen = false;
      _isNewRoundOpen = false;
      _activeRoundIndex = null;
      _activePlayerIndex = null;
    });

    _sheetAnimationController.reverse();

    if (wasNewRound &&
        lastRoundIndex != null &&
        widget.controller.activeGame.rounds.length > lastRoundIndex) {
      _gridController.scrollToBottomVertical();
    }
  }

  void _handlePlaceholderCellTap(int playerIndex) {
    if (_isKeypadOpen) {
      _keypadKey.currentState?.commitCurrent();
      final game = widget.controller.activeGame;
      final rounds = game.rounds;
      if (rounds.isNotEmpty) {
        final playerIds = game.players.map((p) => p.id).toList(growable: false);
        final last = rounds.last;
        final hasLabel = last.label != null && last.label!.trim().isNotEmpty;
        if (!last.hasAnyScore(playerIds) && !hasLabel) {
          _openKeypad(
            roundIndex: rounds.length - 1,
            playerIndex: playerIndex,
            isNewRound: true,
            pruneTrailingEmpty: false,
          );
          return;
        }
      }
    }
    final roundIndex = widget.controller.appendRound();
    _openKeypad(
      roundIndex: roundIndex,
      playerIndex: playerIndex,
      isNewRound: true,
      pruneTrailingEmpty: false,
    );
  }

  void _openAddPlayerSheet() {
    if (_isKeypadOpen) {
      _dismissKeypad();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => PlayerEditorSheet.add(
        controller: widget.controller,
        onPlayerAdded: _gridController.scrollToEndHorizontal,
      ),
    );
  }

  void _openEditPlayerSheet(int playerIndex) {
    if (_isKeypadOpen) {
      _dismissKeypad();
      return;
    }
    final players = widget.controller.activeGame.players;
    if (playerIndex < 0 || playerIndex >= players.length) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => PlayerEditorSheet.edit(
        controller: widget.controller,
        player: players[playerIndex],
        playerIndex: playerIndex,
        onPlayerRemoved: (player) {
          _showSnackBar(
            '${player.name} removed',
            actionLabel: 'Undo',
            onAction: widget.controller.undoLastDestructiveAction,
            duration: const Duration(seconds: 5),
          );
        },
      ),
    );
  }

  Future<void> _openRoundOptionsSheet(int roundIndex) async {
    if (_isKeypadOpen) {
      _dismissKeypad();
      return;
    }
    final rounds = widget.controller.activeGame.rounds;
    if (roundIndex < 0 || roundIndex >= rounds.length) return;
    HapticFeedback.mediumImpact();
    final palette = ScratchPaperColors.of(context);

    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.ruleLine,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'Round ${roundIndex + 1}',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.inkPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              ListTile(
                leading: const Icon(Icons.label_outline_rounded),
                title: const Text('Edit Round Label'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _editRoundLabel(roundIndex);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: palette.destructive,
                ),
                title: Text(
                  'Delete Round',
                  style: TextStyle(color: palette.destructive),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  widget.controller.deleteRound(roundIndex);
                  _showSnackBar(
                    'Round ${roundIndex + 1} deleted',
                    actionLabel: 'Undo',
                    onAction: widget.controller.undoLastDestructiveAction,
                    duration: const Duration(seconds: 5),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editRoundLabel(int roundIndex) async {
    final rounds = widget.controller.activeGame.rounds;
    if (roundIndex < 0 || roundIndex >= rounds.length) return;

    final result = await showDialog<String>(
      context: context,
      builder: (context) => _TextPromptDialog(
        title: 'Round ${roundIndex + 1} Label',
        initialValue: rounds[roundIndex].label ?? '',
        hintText: 'e.g., 2 Books',
        maxLength: GameController.maxRoundLabelLength,
        textCapitalization: TextCapitalization.sentences,
      ),
    );
    if (result != null && mounted) {
      widget.controller.setRoundLabel(roundIndex, result);
    }
  }

  void _editGameTitle() {
    if (_isKeypadOpen) {
      _dismissKeypad();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => GameNameSheet(
        controller: widget.controller,
      ),
    );
  }

  Future<void> _openResetSheet() async {
    final option = await showModalBottomSheet<ResetOption>(
      context: context,
      builder: (_) => const ResetOptionsSheet(),
    );
    if (!mounted || option == null) return;
    if (option == ResetOption.clearScoresKeepPlayers) {
      _clearScoresKeepPlayers();
    } else {
      _startNewBlankGame();
    }
  }

  void _clearScoresKeepPlayers() {
    HapticFeedback.mediumImpact();
    widget.controller.clearScoresKeepPlayers();
    _showSnackBar(
      'Scores cleared',
      actionLabel: 'Undo',
      onAction: widget.controller.undoLastDestructiveAction,
      duration: const Duration(seconds: 5),
    );
  }

  void _startNewBlankGame() {
    HapticFeedback.mediumImpact();
    widget.controller.startNewBlankGame();
    _showSnackBar(
      'Started a new game',
      actionLabel: 'Undo',
      onAction: widget.controller.undoLastDestructiveAction,
      duration: const Duration(seconds: 5),
    );
  }

  void _openHistorySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => GameHistorySheet(
        controller: widget.controller,
        onGameDeleted: (game) {
          _showSnackBar(
            'Removed from history',
            actionLabel: 'Undo',
            onAction: widget.controller.undoLastDestructiveAction,
            duration: const Duration(seconds: 5),
          );
        },
        onHistoryCleared: () {
          _showSnackBar(
            'Past games cleared',
            actionLabel: 'Undo',
            onAction: widget.controller.undoLastDestructiveAction,
            duration: const Duration(seconds: 5),
          );
        },
        onGameResumed: (game, previousSaved) {
          final title = (game.title != null && game.title!.isNotEmpty)
              ? game.title!
              : 'game';
          final message = previousSaved
              ? 'Resumed $title (previous game saved)'
              : 'Resumed $title';
          _showSnackBar(
            message,
            actionLabel: 'Undo',
            onAction: widget.controller.undoLastDestructiveAction,
            duration: const Duration(seconds: 5),
          );
        },
      ),
    );
  }

  void _toggleWinCondition() {
    if (_isKeypadOpen) {
      _dismissKeypad();
      return;
    }
    HapticFeedback.selectionClick();
    widget.controller.toggleWinCondition();
    final nowLow =
        widget.controller.activeGame.winCondition == WinCondition.lowWins;
    _showSnackBar(
      nowLow ? 'Lowest score wins' : 'Highest score wins',
      duration: const Duration(seconds: 2),
    );
  }

  void _handleOverflowAction(_OverflowAction action) {
    if (_isKeypadOpen) {
      _dismissKeypad();
      return;
    }
    switch (action) {
      case _OverflowAction.newGame:
        _openResetSheet();
      case _OverflowAction.pastGames:
        _openHistorySheet();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final game = widget.controller.activeGame;
        final isLowWins = game.winCondition == WinCondition.lowWins;
        final titleText = (game.title != null && game.title!.isNotEmpty)
            ? game.title!
            : 'ScratchPaper';

        return PopScope(
          canPop: !_isKeypadOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _isKeypadOpen) {
              _dismissKeypad();
            }
          },
          child: Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: Semantics(
              button: true,
              label: '$titleText, tap to rename game',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _editGameTitle,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Text(
                    titleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: isLowWins ? 'Lowest score wins' : 'Highest score wins',
                onPressed: _toggleWinCondition,
                icon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isLowWins
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      size: 16,
                      color: palette.inkSecondary,
                    ),
                    Icon(
                      Icons.emoji_events_rounded,
                      size: 20,
                      color: palette.leaderGold,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_OverflowAction>(
                tooltip: 'More options',
                onSelected: _handleOverflowAction,
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _OverflowAction.newGame,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.note_add_outlined),
                      title: Text('New Game'),
                    ),
                  ),
                  PopupMenuItem(
                    value: _OverflowAction.pastGames,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.history_rounded),
                      title: Text('Past Games'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showSheet = _sheetRoundIndex != null &&
                    _sheetPlayerIndex != null &&
                    _draft != null;
                final sheetBottomPadding =
                    _isKeypadOpen ? _estimatedSheetHeight(context) + 16 : 24.0;

                return Stack(
                  children: [
                    ScorepadGrid(
                      game: game,
                      gridController: _gridController,
                      activeRoundIndex: _activeRoundIndex,
                      activePlayerIndex: _activePlayerIndex,
                      bottomPadding: sheetBottomPadding,
                      onPlayerTap: _openEditPlayerSheet,
                      onAddPlayerTap: _openAddPlayerSheet,
                      onCellTap: (roundIndex, playerIndex) => _openKeypad(
                        roundIndex: roundIndex,
                        playerIndex: playerIndex,
                      ),
                      onPlaceholderCellTap: _handlePlaceholderCellTap,
                      onRoundGutterLongPress: _openRoundOptionsSheet,
                      onEmptySpaceTap: _isKeypadOpen ? _dismissKeypad : null,
                    ),
                    if (showSheet)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          ignoring: !_isKeypadOpen,
                          child: SlideTransition(
                            position: _sheetSlideAnimation,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: constraints.maxHeight,
                              ),
                              child: SingleChildScrollView(
                                physics: const ClampingScrollPhysics(),
                                child: ScoreKeypadSheet(
                                  key: _keypadKey,
                                  game: game,
                                  roundIndex: _sheetRoundIndex!,
                                  playerIndex: _sheetPlayerIndex!,
                                  draft: _draft!,
                                  onCommit: _handleKeypadCommit,
                                  onActiveCellChanged: _handleActiveCellChanged,
                                  onClose: () =>
                                      _closeKeypad(commitDraft: false),
                                  onDismiss: _dismissKeypad,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          ),
        );
      },
    );
  }
}

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.initialValue,
    required this.hintText,
    required this.maxLength,
    required this.textCapitalization,
  });

  final String title;
  final String initialValue;
  final String hintText;
  final int maxLength;
  final TextCapitalization textCapitalization;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        textCapitalization: widget.textCapitalization,
        decoration: InputDecoration(
          hintText: widget.hintText,
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
