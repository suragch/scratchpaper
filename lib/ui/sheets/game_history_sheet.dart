import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../models/game_session.dart';
import '../../state/game_controller.dart';

class GameHistorySheet extends StatelessWidget {
  const GameHistorySheet({
    super.key,
    required this.controller,
    required this.onGameDeleted,
    required this.onHistoryCleared,
    required this.onGameResumed,
  });

  final GameController controller;
  final void Function(GameSession game) onGameDeleted;
  final VoidCallback onHistoryCleared;
  final void Function(GameSession game, bool previousSaved) onGameResumed;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _formatDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    final month = _months[local.month - 1];
    return '$month ${local.day}, ${local.year}';
  }

  String _winnerSummary(GameSession game) {
    final leaderIds = game.leaderPlayerIds;
    if (leaderIds.isEmpty) return 'No scores';
    final winners = game.players
        .where((p) => leaderIds.contains(p.id))
        .toList(growable: false);
    if (winners.isEmpty) return 'No scores';
    final score = game.totalForPlayer(winners.first.id);
    if (winners.length == 1) {
      return '${winners.first.name} ($score)';
    }
    return 'Tie: ${winners.map((w) => w.name).join(', ')} ($score)';
  }

  Future<bool> _confirmDeleteGame(
    BuildContext context,
    GameSession game,
  ) async {
    final title =
        (game.title != null && game.title!.isNotEmpty) ? game.title! : 'Card Game';
    final palette = ScratchPaperColors.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete game?'),
        content: Text(
          'Remove "$title" from Past Games? You can undo briefly right after deleting.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: palette.destructive),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _confirmClearAll(BuildContext context, int count) async {
    final palette = ScratchPaperColors.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all past games?'),
        content: Text(
          count == 1
              ? 'This will remove 1 saved game from Past Games.'
              : 'This will remove all $count saved games from Past Games.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: palette.destructive),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (result == true) {
      controller.clearHistory();
      onHistoryCleared();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final games = controller.history;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.ruleLine,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Past Games',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: palette.inkPrimary,
                          ),
                        ),
                      ),
                      if (games.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              _confirmClearAll(context, games.length),
                          style: TextButton.styleFrom(
                            foregroundColor: palette.destructive,
                          ),
                          child: const Text('Clear All'),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (games.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 40,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 40,
                          color: palette.inkSecondary.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No archived games yet',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: palette.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Games are saved here automatically when you start a new game or switch games.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: palette.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: games.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final game = games[index];
                        final title =
                            (game.title != null && game.title!.isNotEmpty)
                                ? game.title!
                                : 'Card Game';
                        final roundCount = game.rounds.length;
                        final roundLabel =
                            roundCount == 1 ? '1 round' : '$roundCount rounds';

                        return Dismissible(
                          key: ValueKey('history_${game.id}'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: palette.destructive,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: const Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.white,
                            ),
                          ),
                          confirmDismiss: (_) =>
                              _confirmDeleteGame(context, game),
                          onDismissed: (_) {
                            controller.deleteFromHistory(game.id);
                            onGameDeleted(game);
                          },
                          child: ListTile(
                            contentPadding:
                                const EdgeInsets.fromLTRB(20, 6, 8, 6),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: palette.inkPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.headerSurface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: palette.leaderGold
                                          .withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.emoji_events_rounded,
                                        size: 13,
                                        color: palette.leaderGold,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _winnerSummary(game),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: palette.inkPrimary,
                                          fontFeatures:
                                              ScratchPaperTextStyles.tabular,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '${_formatDate(game.updatedAt)} · $roundLabel · ${game.players.length} players',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: palette.inkSecondary,
                                ),
                              ),
                            ),
                            trailing: IconButton(
                              tooltip: 'Delete game',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: palette.inkSecondary,
                                size: 20,
                              ),
                              onPressed: () async {
                                final confirmed =
                                    await _confirmDeleteGame(context, game);
                                if (!confirmed) return;
                                controller.deleteFromHistory(game.id);
                                onGameDeleted(game);
                              },
                            ),
                            onTap: () {
                              Navigator.of(context).pop();
                              final savedPrevious =
                                  controller.resumeFromHistory(game.id);
                              onGameResumed(game, savedPrevious);
                            },
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
