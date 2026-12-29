import 'package:flutter_test/flutter_test.dart';
import 'package:scratchpaper/logic/score_expression_controller.dart';
import 'package:scratchpaper/models/score_entry.dart';

void main() {
  group('ScoreExpressionController', () {
    late ScoreExpressionController controller;

    setUp(() {
      controller = ScoreExpressionController();
    });

    tearDown(() {
      controller.dispose();
    });

    test('empty entry returns ScoreEntry.empty()', () {
      expect(controller.isEmpty, isTrue);
      expect(controller.hasValue, isFalse);
      expect(controller.displayExpression, '');
      expect(controller.liveTotal, 0);
      expect(controller.toScoreEntry(), const ScoreEntry.empty());
    });

    test('explicit zero returns ScoreEntry([0])', () {
      controller.appendDigit('0');
      expect(controller.hasValue, isTrue);
      expect(controller.liveTotal, 0);
      expect(controller.displayExpression, '0');
      expect(controller.toScoreEntry(), ScoreEntry([0]));
    });

    test('leading zero is replaced by subsequent digit', () {
      controller
        ..appendDigit('0')
        ..appendDigit('5');
      expect(controller.displayExpression, '5');
      expect(controller.toScoreEntry(), ScoreEntry([5]));
    });

    test('repeated leading zeros stay single zero', () {
      controller
        ..appendDigit('0')
        ..appendDigit('0');
      expect(controller.displayExpression, '0');
      expect(controller.toScoreEntry(), ScoreEntry([0]));
    });

    test('multi-term addition 10 + 10 + 5 produces [10, 10, 5]', () {
      controller
        ..appendDigit('1')
        ..appendDigit('0')
        ..tapPlus()
        ..appendDigit('1')
        ..appendDigit('0')
        ..tapPlus()
        ..appendDigit('5');
      expect(controller.displayExpression, '10 + 10 + 5');
      expect(controller.hasMultipleTerms, isTrue);
      expect(controller.liveTotal, 25);
      expect(controller.toScoreEntry(), ScoreEntry([10, 10, 5]));
    });

    test('mixed addition and subtraction 25 - 10 + 5 produces [25, -10, 5]', () {
      controller
        ..appendDigit('2')
        ..appendDigit('5')
        ..tapMinus()
        ..appendDigit('1')
        ..appendDigit('0')
        ..tapPlus()
        ..appendDigit('5');
      expect(controller.displayExpression, '25 - 10 + 5');
      expect(controller.liveTotal, 20);
      expect(controller.toScoreEntry(), ScoreEntry([25, -10, 5]));
    });

    test('leading unary minus -15 + 5 produces [-15, 5]', () {
      controller
        ..tapMinus()
        ..appendDigit('1')
        ..appendDigit('5')
        ..tapPlus()
        ..appendDigit('5');
      expect(controller.displayExpression, '-15 + 5');
      expect(controller.liveTotal, -10);
      expect(controller.toScoreEntry(), ScoreEntry([-15, 5]));
    });

    test('operator replacement switches pending + to - and back', () {
      controller
        ..appendDigit('1')
        ..appendDigit('0')
        ..tapPlus();
      expect(controller.displayExpression, '10 + ');
      controller.tapMinus();
      expect(controller.displayExpression, '10 - ');
      controller.tapPlus();
      expect(controller.displayExpression, '10 + ');
      controller.appendDigit('3');
      expect(controller.toScoreEntry(), ScoreEntry([10, 3]));
    });

    test('dangling operator on commit is dropped gracefully', () {
      controller
        ..appendDigit('1')
        ..appendDigit('0')
        ..tapPlus();
      expect(controller.toScoreEntry(), ScoreEntry([10]));
      expect(controller.liveTotal, 10);
    });

    test('tapping plus on empty or unary minus resets to empty', () {
      controller.tapPlus();
      expect(controller.isEmpty, isTrue);

      controller.tapMinus();
      expect(controller.displayExpression, '-');

      controller.tapPlus();
      expect(controller.isEmpty, isTrue);
      expect(controller.displayExpression, '');
    });

    test('backspace walks backwards across digits, operators, and terms', () {
      controller
        ..appendDigit('1')
        ..appendDigit('0')
        ..tapPlus()
        ..appendDigit('2')
        ..appendDigit('5');
      expect(controller.displayExpression, '10 + 25');

      controller.backspace();
      expect(controller.displayExpression, '10 + 2');

      controller.backspace();
      expect(controller.displayExpression, '10 + ');

      controller.backspace();
      expect(controller.displayExpression, '10');

      controller.backspace();
      expect(controller.displayExpression, '1');

      controller.backspace();
      expect(controller.isEmpty, isTrue);
    });

    test('loading existing multi-term entry and appending + 15', () {
      controller.load(ScoreEntry([10, 5]));
      expect(controller.displayExpression, '10 + 5');
      expect(controller.liveTotal, 15);

      controller
        ..tapPlus()
        ..appendDigit('1')
        ..appendDigit('5');
      expect(controller.displayExpression, '10 + 5 + 15');
      expect(controller.toScoreEntry(), ScoreEntry([10, 5, 15]));
      expect(controller.liveTotal, 30);
    });

    test('loading negative single term allows backspacing down to empty', () {
      controller.load(ScoreEntry([-15]));
      expect(controller.displayExpression, '-15');
      controller.backspace();
      expect(controller.displayExpression, '-1');
      controller.backspace();
      expect(controller.displayExpression, '-');
      controller.backspace();
      expect(controller.isEmpty, isTrue);
    });

    test('overflow guard caps digits per term at 6', () {
      for (final d in ['1', '2', '3', '4', '5', '6', '7', '8']) {
        controller.appendDigit(d);
      }
      expect(controller.displayExpression, '123456');
      expect(controller.liveTotal, 123456);
    });

    test('clear resets all state to empty', () {
      controller
        ..load(ScoreEntry([10, -5, 20]))
        ..clear();
      expect(controller.isEmpty, isTrue);
      expect(controller.toScoreEntry(), const ScoreEntry.empty());
    });
  });
}
