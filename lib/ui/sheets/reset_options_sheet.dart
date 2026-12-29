import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

enum ResetOption { clearScoresKeepPlayers, newBlankGame }

class ResetOptionsSheet extends StatelessWidget {
  const ResetOptionsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Start a New Game',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.inkPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(Icons.refresh_rounded, color: palette.brandPrimary),
              title: const Text('Clear Scores (Keep Players)'),
              onTap: () => Navigator.of(context)
                  .pop(ResetOption.clearScoresKeepPlayers),
            ),
            ListTile(
              leading: Icon(
                Icons.note_add_outlined,
                color: palette.inkPrimary,
              ),
              title: const Text('Start Fresh'),
              onTap: () =>
                  Navigator.of(context).pop(ResetOption.newBlankGame),
            ),
          ],
        ),
      ),
    );
  }
}
