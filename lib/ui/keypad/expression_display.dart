import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../logic/score_expression_controller.dart';

class ExpressionDisplay extends StatefulWidget {
  const ExpressionDisplay({
    super.key,
    required this.expression,
    required this.basePlayerTotal,
    required this.originalCellTotal,
  });

  final ScoreExpressionController expression;
  final int basePlayerTotal;
  final int originalCellTotal;

  @override
  State<ExpressionDisplay> createState() => _ExpressionDisplayState();
}

class _ExpressionDisplayState extends State<ExpressionDisplay> {
  final ScrollController _tapeScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.expression.addListener(_scrollTapeToEnd);
  }

  @override
  void didUpdateWidget(ExpressionDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expression != widget.expression) {
      oldWidget.expression.removeListener(_scrollTapeToEnd);
      widget.expression.addListener(_scrollTapeToEnd);
    }
  }

  @override
  void dispose() {
    widget.expression.removeListener(_scrollTapeToEnd);
    _tapeScrollController.dispose();
    super.dispose();
  }

  void _scrollTapeToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_tapeScrollController.hasClients) return;
      final max = _tapeScrollController.position.maxScrollExtent;
      if (max > 0) {
        _tapeScrollController.jumpTo(max);
      }
    });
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
        final tape = expr.displayExpression;
        final showEquals = expr.hasMultipleTerms || expr.hasPendingOperator;
        final primaryText = expr.hasValue
            ? (showEquals ? '= $liveTotal' : '$liveTotal')
            : '0';

        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: clampedScaler),
          child: Container(
            height: 80,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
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
                      child: SingleChildScrollView(
                        controller: _tapeScrollController,
                        scrollDirection: Axis.horizontal,
                        reverse: false,
                        child: Container(
                          alignment: Alignment.centerRight,
                          child: Text(
                            tape,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: palette.inkSecondary,
                              fontFeatures: ScratchPaperTextStyles.tabular,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      primaryText,
                      style: ScratchPaperTextStyles.keypadReadout(palette)
                          .copyWith(
                        color: expr.hasValue
                            ? palette.inkPrimary
                            : palette.inkSecondary.withValues(alpha: 0.4),
                      ),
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
