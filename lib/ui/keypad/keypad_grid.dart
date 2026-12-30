import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

class KeypadGrid extends StatelessWidget {
  const KeypadGrid({
    super.key,
    required this.onDigit,
    required this.onPlus,
    required this.onMinus,
    required this.onBackspace,
    required this.onClear,
    required this.onCursorLeft,
    required this.onCursorRight,
    required this.onCursorStart,
    required this.onCursorEnd,
    required this.canMoveCursorLeft,
    required this.canMoveCursorRight,
    required this.onDone,
  });

  final void Function(String digit) onDigit;
  final VoidCallback onPlus;
  final VoidCallback onMinus;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final VoidCallback onCursorLeft;
  final VoidCallback onCursorRight;
  final VoidCallback onCursorStart;
  final VoidCallback onCursorEnd;
  final bool canMoveCursorLeft;
  final bool canMoveCursorRight;
  final VoidCallback onDone;

  static const double _spacing = 8.0;

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final mediaScaler = MediaQuery.textScalerOf(context);
    final clampedScaler = mediaScaler.clamp(
      minScaleFactor: 1.0,
      maxScaleFactor: 1.35,
    );

    final isCompactHeight = MediaQuery.sizeOf(context).height < 620;
    final keyHeight = isCompactHeight ? 48.0 : 58.0;

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: clampedScaler),
      child: Container(
        color: palette.keypadSurface,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _row([
              _digitKey(context, '7', keyHeight),
              _digitKey(context, '8', keyHeight),
              _digitKey(context, '9', keyHeight),
              _operatorKey(
                context,
                height: keyHeight,
                semanticsLabel: 'Backspace',
                tooltip: 'Tap to delete, hold to clear',
                onTap: onBackspace,
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  onClear();
                },
                child: Icon(
                  Icons.backspace_outlined,
                  size: 22,
                  color: palette.inkPrimary,
                ),
              ),
            ]),
            const SizedBox(height: _spacing),
            _row([
              _digitKey(context, '4', keyHeight),
              _digitKey(context, '5', keyHeight),
              _digitKey(context, '6', keyHeight),
              _operatorKey(
                context,
                height: keyHeight,
                semanticsLabel: 'Plus',
                onTap: onPlus,
                child: Icon(
                  Icons.add_rounded,
                  size: 28,
                  color: palette.inkPrimary,
                ),
              ),
            ]),
            const SizedBox(height: _spacing),
            _row([
              _digitKey(context, '1', keyHeight),
              _digitKey(context, '2', keyHeight),
              _digitKey(context, '3', keyHeight),
              _operatorKey(
                context,
                height: keyHeight,
                semanticsLabel: 'Minus',
                onTap: onMinus,
                child: Icon(
                  Icons.remove_rounded,
                  size: 28,
                  color: palette.inkPrimary,
                ),
              ),
            ]),
            const SizedBox(height: _spacing),
            _row([
              _operatorKey(
                context,
                height: keyHeight,
                semanticsLabel: 'Cursor left',
                tooltip: 'Tap to move left, hold for start',
                onTap: canMoveCursorLeft ? onCursorLeft : null,
                onLongPress: canMoveCursorLeft
                    ? () {
                        HapticFeedback.mediumImpact();
                        onCursorStart();
                      }
                    : null,
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 28,
                  color: canMoveCursorLeft
                      ? palette.inkPrimary
                      : palette.inkSecondary.withValues(alpha: 0.35),
                ),
              ),
              _digitKey(context, '0', keyHeight),
              _operatorKey(
                context,
                height: keyHeight,
                semanticsLabel: 'Cursor right',
                tooltip: 'Tap to move right, hold for end',
                onTap: canMoveCursorRight ? onCursorRight : null,
                onLongPress: canMoveCursorRight
                    ? () {
                        HapticFeedback.mediumImpact();
                        onCursorEnd();
                      }
                    : null,
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 28,
                  color: canMoveCursorRight
                      ? palette.inkPrimary
                      : palette.inkSecondary.withValues(alpha: 0.35),
                ),
              ),
              _actionKey(
                context,
                height: keyHeight,
                semanticsLabel: 'Done',
                label: 'Done',
                backgroundColor: palette.brandPrimary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                onTap: onDone,
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _row(List<Widget> children) {
    return Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: _spacing),
          Expanded(child: children[i]),
        ],
      ],
    );
  }

  Widget _digitKey(BuildContext context, String digit, double height) {
    final palette = ScratchPaperColors.of(context);
    return _KeypadButton(
      height: height,
      backgroundColor: palette.keySurface,
      semanticsLabel: digit,
      onTap: () {
        HapticFeedback.selectionClick();
        onDigit(digit);
      },
      child: Text(
        digit,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: palette.inkPrimary,
          fontFeatures: ScratchPaperTextStyles.tabular,
        ),
      ),
    );
  }

  Widget _operatorKey(
    BuildContext context, {
    required double height,
    required String semanticsLabel,
    required VoidCallback? onTap,
    VoidCallback? onLongPress,
    String? tooltip,
    required Widget child,
  }) {
    final palette = ScratchPaperColors.of(context);
    final button = _KeypadButton(
      height: height,
      backgroundColor: palette.operatorSurface,
      semanticsLabel: semanticsLabel,
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap();
            },
      onLongPress: onLongPress,
      child: child,
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip, child: button);
  }

  Widget _actionKey(
    BuildContext context, {
    required double height,
    required String semanticsLabel,
    required String label,
    required Color backgroundColor,
    required Color foregroundColor,
    required VoidCallback onTap,
  }) {
    return _KeypadButton(
      height: height,
      backgroundColor: backgroundColor,
      semanticsLabel: semanticsLabel,
      onTap: onTap,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: foregroundColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    required this.height,
    required this.backgroundColor,
    required this.semanticsLabel,
    required this.onTap,
    required this.child,
    this.onLongPress,
  });

  final double height;
  final Color backgroundColor;
  final String semanticsLabel;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      excludeSemantics: true,
      label: semanticsLabel,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          splashColor: palette.brandPrimary.withValues(alpha: 0.12),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            height: height,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: palette.ruleLine.withValues(alpha: 0.65),
                width: 1,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
