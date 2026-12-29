import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Compact, wrapping, scrollable chip picker for saved player/game suggestions.
class PresetChipsSection<T> extends StatelessWidget {
  const PresetChipsSection({
    super.key,
    required this.label,
    required this.items,
    required this.labelBuilder,
    required this.onTap,
    required this.onLongPress,
    this.maxHeight = 116,
  });

  final String label;
  final List<T> items;
  final String Function(T item) labelBuilder;
  final void Function(T item) onTap;
  final void Function(T item) onLongPress;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    final palette = ScratchPaperColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.inkSecondary,
              ),
            ),
            const Spacer(),
            Text(
              'Hold to remove',
              style: TextStyle(
                fontSize: 11,
                color: palette.inkSecondary.withValues(alpha: 0.75),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in items)
                  _PresetChip(
                    label: labelBuilder(item),
                    onTap: () => onTap(item),
                    onLongPress: () => onLongPress(item),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.onTap,
    required this.onLongPress,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);

    return Material(
      color: palette.headerSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.ruleLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: palette.inkPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> showRemovePresetDialog({
  required BuildContext context,
  required String name,
  required String message,
}) async {
  final palette = ScratchPaperColors.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Remove "$name"?'),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: palette.destructive),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  return confirmed == true;
}
