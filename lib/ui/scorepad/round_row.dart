import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../models/player.dart';
import '../../models/round.dart';
import '../../models/score_entry.dart';
import 'score_cell.dart';

class RoundRow extends StatelessWidget {
  const RoundRow({
    super.key,
    required this.roundIndex,
    required this.players,
    required this.playerColWidth,
    required this.roundGutterWidth,
    required this.addPlayerColWidth,
    required this.onCellTap,
    this.round,
    this.activePlayerIndex,
    this.isPlaceholder = false,
    this.onRoundGutterLongPress,
    this.onRoundGutterTap,
  });

  static const double height = 56.0;

  final int roundIndex;
  final Round? round;
  final List<Player> players;
  final double playerColWidth;
  final double roundGutterWidth;
  final double addPlayerColWidth;
  final int? activePlayerIndex;
  final bool isPlaceholder;
  final void Function(int playerIndex) onCellTap;
  final VoidCallback? onRoundGutterLongPress;
  final VoidCallback? onRoundGutterTap;

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final label = round?.label;
    final hasCustomLabel = label != null && label.isNotEmpty;

    final gutterContent = SizedBox(
      width: roundGutterWidth,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(color: palette.marginAccent, width: 1.5),
          ),
        ),
        child: Center(
          child: hasCustomLabel
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${roundIndex + 1}',
                        style: ScratchPaperTextStyles.roundNumber(palette)
                            .copyWith(fontSize: 11, height: 1.0),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8.5,
                          color: palette.brandPrimary,
                          fontWeight: FontWeight.w600,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                )
              : Text(
                  '${roundIndex + 1}',
                  style: ScratchPaperTextStyles.roundNumber(palette).copyWith(
                    color: isPlaceholder
                        ? palette.inkSecondary.withValues(alpha: 0.45)
                        : palette.inkSecondary,
                  ),
                ),
        ),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isPlaceholder
            ? Colors.transparent
            : (roundIndex.isOdd
                ? palette.headerSurface.withValues(alpha: 0.25)
                : Colors.transparent),
        border: Border(
          bottom: BorderSide(
            color: isPlaceholder
                ? palette.ruleLine.withValues(alpha: 0.6)
                : palette.ruleLine,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          if (isPlaceholder)
            gutterContent
          else
            Semantics(
              button: true,
              label: hasCustomLabel
                  ? 'Round ${roundIndex + 1}, $label'
                  : 'Round ${roundIndex + 1}',
              hint: 'Long-press for round options',
              child: InkWell(
                onTap: onRoundGutterTap,
                onLongPress: onRoundGutterLongPress,
                child: gutterContent,
              ),
            ),
          for (var i = 0; i < players.length; i++)
            ScoreCell(
              entry: round?.entryFor(players[i].id) ?? const ScoreEntry.empty(),
              roundIndex: roundIndex,
              playerName: players[i].name,
              width: playerColWidth,
              height: height,
              isActive: activePlayerIndex == i,
              isPlaceholder: isPlaceholder,
              onTap: () => onCellTap(i),
            ),
          SizedBox(width: addPlayerColWidth, height: height),
        ],
      ),
    );
  }
}
