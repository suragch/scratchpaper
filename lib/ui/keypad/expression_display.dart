import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../logic/score_expression_controller.dart';

class ExpressionDisplay extends StatefulWidget {
  const ExpressionDisplay({
    super.key,
    required this.expression,
    required this.basePlayerTotal,
    required this.originalCellTotal,
    required this.onClear,
  });

  final ScoreExpressionController expression;
  final int basePlayerTotal;
  final int originalCellTotal;
  final VoidCallback onClear;

  @override
  State<ExpressionDisplay> createState() => _ExpressionDisplayState();
}

class _ExpressionDisplayState extends State<ExpressionDisplay> {
  static const double _horizontalPadding = 3.0;
  static const double _caretWidth = 2.2;
  static const double _caretScrollMargin = 16.0;
  static const Duration _blinkInterval = Duration(milliseconds: 530);

  final ScrollController _scrollController = ScrollController();

  Timer? _blinkTimer;
  bool _cursorVisible = true;

  // Cached layout geometry from the latest build for accurate tap/drag hit tests.
  double _lastViewportWidth = 0;
  double _lastTextLeft = 0;
  double _lastCaretX = 0;
  String _lastText = '';
  TextStyle? _lastTextStyle;
  TextScaler _lastTextScaler = TextScaler.noScaling;

  @override
  void initState() {
    super.initState();
    widget.expression.addListener(_onExpressionChanged);
    _resetCursorBlink();
  }

  @override
  void didUpdateWidget(ExpressionDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expression != widget.expression) {
      oldWidget.expression.removeListener(_onExpressionChanged);
      widget.expression.addListener(_onExpressionChanged);
      _resetCursorBlink();
      _scheduleEnsureCaretVisible();
    }
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    widget.expression.removeListener(_onExpressionChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onExpressionChanged() {
    _resetCursorBlink();
    _scheduleEnsureCaretVisible();
  }

  void _resetCursorBlink() {
    _blinkTimer?.cancel();
    if (!_cursorVisible && mounted) {
      setState(() => _cursorVisible = true);
    } else {
      _cursorVisible = true;
    }
    _blinkTimer = Timer.periodic(_blinkInterval, (_) {
      if (!mounted) return;
      setState(() => _cursorVisible = !_cursorVisible);
    });
  }

  void _scheduleEnsureCaretVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (maxExtent <= 0) return;

      final currentOffset = _scrollController.offset;
      final visibleLeft = currentOffset + _caretScrollMargin;
      final visibleRight =
          currentOffset + _lastViewportWidth - _caretScrollMargin;

      double? target;
      if (_lastCaretX < visibleLeft) {
        target = _lastCaretX - _caretScrollMargin;
      } else if (_lastCaretX > visibleRight) {
        target = _lastCaretX - _lastViewportWidth + _caretScrollMargin;
      }

      if (target != null) {
        _scrollController.jumpTo(target.clamp(0.0, maxExtent));
      }
    });
  }

  void _updateCursorFromLocalX(double localDx) {
    final text = _lastText;
    if (text.isEmpty) {
      widget.expression.setCursor(0);
      return;
    }
    final style = _lastTextStyle;
    if (style == null) return;

    final scrollOffset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final contentX = scrollOffset + localDx;
    final textX = contentX - _lastTextLeft;

    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: _lastTextScaler,
    )..layout();
    final position = painter.getPositionForOffset(Offset(textX, 0));
    painter.dispose();

    widget.expression.setCursorFromDisplayOffset(position.offset);
    _resetCursorBlink();
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    final localDx = details.localPosition.dx;
    if (_scrollController.hasClients &&
        _scrollController.position.maxScrollExtent > 0) {
      const edgeZone = 24.0;
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (localDx < edgeZone) {
        final step = ((edgeZone - localDx).clamp(1.0, edgeZone)) * 0.6;
        _scrollController.jumpTo(
          (_scrollController.offset - step).clamp(0.0, maxExtent),
        );
      } else if (localDx > _lastViewportWidth - edgeZone) {
        final step =
            ((localDx - (_lastViewportWidth - edgeZone)).clamp(1.0, edgeZone)) *
                0.6;
        _scrollController.jumpTo(
          (_scrollController.offset + step).clamp(0.0, maxExtent),
        );
      }
    }
    _updateCursorFromLocalX(localDx);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final mediaScaler = MediaQuery.textScalerOf(context);
    final clampedScaler = mediaScaler.clamp(
      minScaleFactor: 1.0,
      maxScaleFactor: 1.3,
    );

    return ListenableBuilder(
      listenable: widget.expression,
      builder: (context, _) {
        final expr = widget.expression;
        final liveTotal = expr.liveTotal;
        final projectedTotal =
            (widget.basePlayerTotal - widget.originalCellTotal) + liveTotal;
        final text = expr.displayExpression;
        final showEquals = expr.hasValue &&
            (expr.hasMultipleTerms ||
                expr.hasPendingOperator ||
                expr.hasEmptyTermSlot);

        final expressionStyle = ScratchPaperTextStyles.keypadReadout(palette);

        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: clampedScaler),
          child: Container(
            height: 82,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            decoration: BoxDecoration(
              color: palette.paperBackground,
              border: Border(
                top: BorderSide(color: palette.ruleLine, width: 1),
                bottom: BorderSide(color: palette.ruleLine, width: 1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.headerSurface,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        projectedTotal == widget.basePlayerTotal
                            ? 'Total: ${widget.basePlayerTotal}'
                            : 'Total: ${widget.basePlayerTotal} → $projectedTotal',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: projectedTotal == widget.basePlayerTotal
                              ? palette.inkSecondary
                              : palette.brandPrimary,
                          fontFeatures: ScratchPaperTextStyles.tabular,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: showEquals
                          ? Align(
                              alignment: Alignment.centerRight,
                              child: Text(
                                '= $liveTotal',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: palette.inkSecondary,
                                  fontFeatures: ScratchPaperTextStyles.tabular,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _ClearInputButton(
                        enabled: !expr.isEmpty,
                        onTap: () {
                          widget.onClear();
                          _resetCursorBlink();
                        },
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final viewportWidth = constraints.maxWidth;
                            final displayForMeasure =
                                text.isEmpty ? '0' : text;
                            final painter = TextPainter(
                              text: TextSpan(
                                text: displayForMeasure,
                                style: expressionStyle,
                              ),
                              textDirection: TextDirection.ltr,
                              textScaler: clampedScaler,
                            )..layout();

                            final textWidth = painter.width;
                            final textHeight = painter.height;
                            final contentWidth = math.max(
                              viewportWidth,
                              textWidth + (_horizontalPadding * 2),
                            );
                            final textLeft =
                                contentWidth - _horizontalPadding - textWidth;

                            final caretLocalX = text.isEmpty
                                ? 0.0
                                : painter
                                    .getOffsetForCaret(
                                      TextPosition(
                                        offset: expr.displayCursorOffset,
                                      ),
                                      Rect.zero,
                                    )
                                    .dx;
                            painter.dispose();

                            final caretX = textLeft + caretLocalX;

                            _lastViewportWidth = viewportWidth;
                            _lastTextLeft = textLeft;
                            _lastCaretX = caretX;
                            _lastText = text;
                            _lastTextStyle = expressionStyle;
                            _lastTextScaler = clampedScaler;

                            final caretTop = math.max(
                              0.0,
                              (constraints.maxHeight - textHeight) / 2,
                            );
                            final caretLeft = (caretX - (_caretWidth / 2))
                                .clamp(0.0, contentWidth - _caretWidth);

                            return Semantics(
                              textField: true,
                              readOnly: true,
                              label: text.isEmpty ? '0' : text,
                              hint: 'Tap or drag to move cursor',
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapUp: (details) => _updateCursorFromLocalX(
                                  details.localPosition.dx,
                                ),
                                onHorizontalDragStart: (details) =>
                                    _updateCursorFromLocalX(
                                  details.localPosition.dx,
                                ),
                                onHorizontalDragUpdate:
                                    _handleHorizontalDragUpdate,
                                child: SingleChildScrollView(
                                  controller: _scrollController,
                                  scrollDirection: Axis.horizontal,
                                  physics: const NeverScrollableScrollPhysics(),
                                  child: SizedBox(
                                    width: contentWidth,
                                    height: constraints.maxHeight,
                                    child: Stack(
                                      children: [
                                        Positioned(
                                          right: _horizontalPadding,
                                          top: 0,
                                          bottom: 0,
                                          child: Align(
                                            alignment: Alignment.centerRight,
                                            child: Text(
                                              text.isEmpty ? '0' : text,
                                              maxLines: 1,
                                              softWrap: false,
                                              style: text.isEmpty
                                                  ? expressionStyle.copyWith(
                                                      color: palette
                                                          .inkSecondary
                                                          .withValues(
                                                        alpha: 0.4,
                                                      ),
                                                    )
                                                  : expressionStyle,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          left: caretLeft,
                                          top: caretTop + 1,
                                          width: _caretWidth,
                                          height:
                                              math.max(16.0, textHeight - 2),
                                          child: IgnorePointer(
                                            child: Opacity(
                                              opacity:
                                                  _cursorVisible ? 1.0 : 0.0,
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: palette.brandPrimary,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    1.5,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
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

class _ClearInputButton extends StatelessWidget {
  const _ClearInputButton({
    required this.enabled,
    required this.onTap,
  });

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final foregroundColor = enabled
        ? palette.destructive
        : palette.inkSecondary.withValues(alpha: 0.35);
    final borderColor = enabled
        ? palette.destructive.withValues(alpha: 0.35)
        : palette.ruleLine.withValues(alpha: 0.7);
    final backgroundColor = enabled
        ? palette.destructive.withValues(alpha: 0.07)
        : palette.headerSurface.withValues(alpha: 0.5);

    return Semantics(
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      label: 'Clear',
      child: Tooltip(
        message: 'Clear',
        child: Material(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: enabled ? onTap : null,
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Text(
                'C',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: foregroundColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
