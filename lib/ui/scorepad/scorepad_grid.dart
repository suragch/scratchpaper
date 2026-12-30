import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../models/game_session.dart';
import 'player_header_cell.dart';
import 'round_row.dart';

class ScorepadGridController {
  void Function(int roundIndex, int playerIndex, {double bottomObstruction})?
      _scrollToCell;
  void Function()? _scrollToEndHorizontal;
  void Function()? _scrollToBottomVertical;

  void scrollToCell(
    int roundIndex,
    int playerIndex, {
    double bottomObstruction = 0,
  }) {
    _scrollToCell?.call(
      roundIndex,
      playerIndex,
      bottomObstruction: bottomObstruction,
    );
  }

  void scrollToEndHorizontal() {
    _scrollToEndHorizontal?.call();
  }

  void scrollToBottomVertical() {
    _scrollToBottomVertical?.call();
  }

  void _attach({
    required void Function(
      int roundIndex,
      int playerIndex, {
      double bottomObstruction,
    }) scrollToCell,
    required void Function() scrollToEndHorizontal,
    required void Function() scrollToBottomVertical,
  }) {
    _scrollToCell = scrollToCell;
    _scrollToEndHorizontal = scrollToEndHorizontal;
    _scrollToBottomVertical = scrollToBottomVertical;
  }

  void _detach() {
    _scrollToCell = null;
    _scrollToEndHorizontal = null;
    _scrollToBottomVertical = null;
  }
}

class ScorepadGrid extends StatefulWidget {
  const ScorepadGrid({
    super.key,
    required this.game,
    required this.onPlayerTap,
    required this.onAddPlayerTap,
    required this.onCellTap,
    required this.onPlaceholderCellTap,
    required this.onRoundGutterLongPress,
    this.activeRoundIndex,
    this.activePlayerIndex,
    this.bottomPadding = 24.0,
    this.gridController,
    this.onEmptySpaceTap,
  });

  static const double roundGutterWidth = 42.0;
  static const double addPlayerColWidth = 48.0;
  static const double minPlayerColWidth = 88.0;

  final GameSession game;
  final int? activeRoundIndex;
  final int? activePlayerIndex;
  final double bottomPadding;
  final ScorepadGridController? gridController;

  final void Function(int playerIndex) onPlayerTap;
  final VoidCallback onAddPlayerTap;
  final void Function(int roundIndex, int playerIndex) onCellTap;
  final void Function(int playerIndex) onPlaceholderCellTap;
  final void Function(int roundIndex) onRoundGutterLongPress;
  final VoidCallback? onEmptySpaceTap;

  @override
  State<ScorepadGrid> createState() => _ScorepadGridState();
}

class _ScorepadGridState extends State<ScorepadGrid> {
  final ScrollController _horizontalController = ScrollController();
  final ScrollController _verticalController = ScrollController();

  double _lastViewportWidth = 0;
  double _lastPlayerColWidth = ScorepadGrid.minPlayerColWidth;

  @override
  void initState() {
    super.initState();
    widget.gridController?._attach(
      scrollToCell: _scrollToCell,
      scrollToEndHorizontal: _scrollToEndHorizontal,
      scrollToBottomVertical: _scrollToBottomVertical,
    );
  }

  @override
  void didUpdateWidget(ScorepadGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gridController != widget.gridController) {
      oldWidget.gridController?._detach();
      widget.gridController?._attach(
        scrollToCell: _scrollToCell,
        scrollToEndHorizontal: _scrollToEndHorizontal,
        scrollToBottomVertical: _scrollToBottomVertical,
      );
    }
  }

  @override
  void dispose() {
    widget.gridController?._detach();
    _horizontalController.dispose();
    _verticalController.dispose();
    super.dispose();
  }

  void _scrollToEndHorizontal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_horizontalController.hasClients) return;
      final max = _horizontalController.position.maxScrollExtent;
      if (max <= 0) return;
      _horizontalController.animateTo(
        max,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _scrollToBottomVertical() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_verticalController.hasClients) return;
      final max = _verticalController.position.maxScrollExtent;
      if (max <= 0) return;
      _verticalController.animateTo(
        max,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _scrollToCell(
    int roundIndex,
    int playerIndex, {
    double bottomObstruction = 0,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      // Horizontal alignment so the active player column is fully visible.
      if (_horizontalController.hasClients &&
          _horizontalController.position.maxScrollExtent > 0) {
        final colLeft = ScorepadGrid.roundGutterWidth +
            (playerIndex * _lastPlayerColWidth);
        final colRight = colLeft + _lastPlayerColWidth;
        final currentOffset = _horizontalController.offset;
        final visibleLeft = currentOffset + ScorepadGrid.roundGutterWidth;
        final visibleRight = currentOffset + _lastViewportWidth;

        double? targetX;
        if (colLeft < visibleLeft) {
          targetX = colLeft - ScorepadGrid.roundGutterWidth;
        } else if (colRight > visibleRight) {
          targetX = colRight - _lastViewportWidth + 12;
        }

        if (targetX != null) {
          final clampedX = targetX.clamp(
            0.0,
            _horizontalController.position.maxScrollExtent,
          );
          _horizontalController.animateTo(
            clampedX,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      }

      // Vertical alignment so the active row sits visibly above the keypad sheet.
      if (_verticalController.hasClients) {
        final rowTop = roundIndex * RoundRow.height;
        final rowBottom = rowTop + RoundRow.height;
        final viewportHeight = _verticalController.position.viewportDimension;
        final effectiveHeight =
            math.max(RoundRow.height + 16, viewportHeight - bottomObstruction);
        final currentY = _verticalController.offset;

        double? targetY;
        if (rowTop < currentY) {
          targetY = rowTop;
        } else if (rowBottom > currentY + effectiveHeight - 12) {
          targetY = rowBottom - effectiveHeight + 20;
        }

        if (targetY != null) {
          final clampedY = targetY.clamp(
            0.0,
            _verticalController.position.maxScrollExtent,
          );
          _verticalController.animateTo(
            clampedY,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          );
        }
      }
    });
  }

  Widget _buildStickyHeaderRow(
    BuildContext context,
    double playerColWidth,
    Set<String> leaderIds,
  ) {
    final palette = ScratchPaperColors.of(context);
    final players = widget.game.players;

    return Container(
      height: PlayerHeaderCell.height,
      color: palette.headerSurface,
      child: Row(
        children: [
          Container(
            width: ScorepadGrid.roundGutterWidth,
            height: PlayerHeaderCell.height,
            alignment: Alignment.bottomCenter,
            padding: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: palette.marginAccent, width: 1.5),
              ),
            ),
            child: Text(
              '#',
              style: ScratchPaperTextStyles.roundNumber(palette).copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (var i = 0; i < players.length; i++)
            PlayerHeaderCell(
              player: players[i],
              total: widget.game.totalForPlayer(players[i].id),
              isLeader: leaderIds.contains(players[i].id),
              width: playerColWidth,
              onTap: () => widget.onPlayerTap(i),
            ),
          SizedBox(
            width: ScorepadGrid.addPlayerColWidth,
            height: PlayerHeaderCell.height,
            child: Semantics(
              button: true,
              label: 'Add player',
              child: InkWell(
                onTap: widget.onAddPlayerTap,
                child: Icon(
                  Icons.person_add_alt_1_outlined,
                  size: 20,
                  color: palette.brandPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final players = widget.game.players;
    final rounds = widget.game.rounds;
    final leaderIds = widget.game.leaderPlayerIds;
    final playerIds = players.map((p) => p.id).toList(growable: false);
    final showPlaceholderRow =
        rounds.isEmpty || rounds.last.hasAnyScore(playerIds);

    return LayoutBuilder(
      builder: (context, constraints) {
        final playerCount = math.max(1, players.length);
        final availableForPlayers = constraints.maxWidth -
            ScorepadGrid.roundGutterWidth -
            ScorepadGrid.addPlayerColWidth;
        final playerColWidth = math.max(
          ScorepadGrid.minPlayerColWidth,
          availableForPlayers / playerCount,
        );
        final totalContentWidth = ScorepadGrid.roundGutterWidth +
            (playerColWidth * playerCount) +
            ScorepadGrid.addPlayerColWidth;

        _lastViewportWidth = constraints.maxWidth;
        _lastPlayerColWidth = playerColWidth;

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          controller: _horizontalController,
          child: SizedBox(
            width: math.max(totalContentWidth, constraints.maxWidth),
            height: constraints.maxHeight,
            child: Column(
              children: [
                _buildStickyHeaderRow(context, playerColWidth, leaderIds),
                Divider(height: 1, thickness: 1, color: palette.ruleLine),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: widget.onEmptySpaceTap,
                    child: ListView.builder(
                      controller: _verticalController,
                      itemCount: rounds.length + (showPlaceholderRow ? 1 : 0),
                      padding: EdgeInsets.only(bottom: widget.bottomPadding),
                      itemBuilder: (context, index) {
                        if (index == rounds.length) {
                          return RoundRow(
                            roundIndex: index,
                            players: players,
                            playerColWidth: playerColWidth,
                            roundGutterWidth: ScorepadGrid.roundGutterWidth,
                            addPlayerColWidth: ScorepadGrid.addPlayerColWidth,
                            isPlaceholder: true,
                            onCellTap: widget.onPlaceholderCellTap,
                          );
                        }
                        return RoundRow(
                          roundIndex: index,
                          round: rounds[index],
                          players: players,
                          playerColWidth: playerColWidth,
                          roundGutterWidth: ScorepadGrid.roundGutterWidth,
                          addPlayerColWidth: ScorepadGrid.addPlayerColWidth,
                          activePlayerIndex: widget.activeRoundIndex == index
                              ? widget.activePlayerIndex
                              : null,
                          onCellTap: (playerIndex) =>
                              widget.onCellTap(index, playerIndex),
                          onRoundGutterTap: () =>
                              widget.onRoundGutterLongPress(index),
                          onRoundGutterLongPress: () =>
                              widget.onRoundGutterLongPress(index),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
