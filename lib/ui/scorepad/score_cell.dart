import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../models/score_entry.dart';

class ScoreCell extends StatelessWidget {
  const ScoreCell({
    super.key,
    required this.entry,
    required this.roundIndex,
    required this.playerName,
    required this.width,
    required this.height,
    required this.isActive,
    required this.isPlaceholder,
    required this.onTap,
  });

  final ScoreEntry entry;
  final int roundIndex;
  final String playerName;
  final double width;
  final double height;
  final bool isActive;
  final bool isPlaceholder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final mediaScaler = MediaQuery.textScalerOf(context);
    final clampedScaler = mediaScaler.clamp(
      minScaleFactor: 1.0,
      maxScaleFactor: 1.35,
    );

    final scoreDescription =
        entry.isEmpty ? 'blank' : '${entry.total} points';
    final label = 'Round ${roundIndex + 1}, $playerName, $scoreDescription';

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: label,
      hint: 'Tap to enter score',
      child: Material(
        color: isActive
            ? palette.brandPrimary.withValues(alpha: 0.09)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: width,
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: palette.ruleLine, width: 1),
              ),
            ),
            foregroundDecoration: isActive
                ? BoxDecoration(
                    border: Border.all(
                      color: palette.brandPrimary,
                      width: 2,
                    ),
                  )
                : null,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: clampedScaler),
              child: Center(
                child: entry.isEmpty
                    ? (isPlaceholder
                        ? const SizedBox.shrink()
                        : Text(
                            '·',
                            style: TextStyle(
                              fontSize: 20,
                              color: palette.inkSecondary.withValues(alpha: 0.35),
                            ),
                          ))
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${entry.total}',
                                style:
                                    ScratchPaperTextStyles.cellScore(palette),
                              ),
                            ),
                          ),
                          if (entry.hasMultipleTerms)
                            Text(
                              entry.formattedExpression,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style:
                                  ScratchPaperTextStyles.cellSubtext(palette),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
