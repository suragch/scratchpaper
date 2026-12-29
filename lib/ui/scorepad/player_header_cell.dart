import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../models/player.dart';

class PlayerHeaderCell extends StatelessWidget {
  const PlayerHeaderCell({
    super.key,
    required this.player,
    required this.total,
    required this.isLeader,
    required this.width,
    required this.onTap,
  });

  static const double height = 84.0;

  final Player player;
  final int total;
  final bool isLeader;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final mediaScaler = MediaQuery.textScalerOf(context);
    final clampedScaler = mediaScaler.clamp(
      minScaleFactor: 1.0,
      maxScaleFactor: 1.35,
    );

    final semanticsLabel = [
      player.name,
      '$total points',
      if (isLeader) 'leading',
    ].join(', ');

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: semanticsLabel,
      hint: 'Tap to edit player.',
      child: Material(
        color: palette.headerSurface,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: width,
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: palette.ruleLine, width: 1),
              ),
            ),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: clampedScaler),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: ScratchPaperTextStyles.playerName(palette),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              '$total',
                              style: ScratchPaperTextStyles.runningTotal(palette)
                                  .copyWith(
                                color: isLeader
                                    ? palette.leaderGold
                                    : palette.inkPrimary,
                              ),
                            ),
                            if (isLeader) ...[
                              const SizedBox(width: 3),
                              Icon(
                                Icons.emoji_events_rounded,
                                size: 17,
                                color: palette.leaderGold,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
