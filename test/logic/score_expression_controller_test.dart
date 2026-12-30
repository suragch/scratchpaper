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

    test('overflow guard caps digits per term at 9', () {
      for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '1']) {
        controller.appendDigit(d);
      }
      expect(controller.displayExpression, '123456789');
      expect(controller.liveTotal, 123456789);
    });

    test('clear resets all state to empty', () {
      controller
        ..load(ScoreEntry([10, -5, 20]))
        ..clear();
      expect(controller.isEmpty, isTrue);
      expect(controller.toScoreEntry(), const ScoreEntry.empty());
    });

    group('cursor-based editing', () {
      test('inserting leading minus before 410 turns it into -410', () {
        controller.load(ScoreEntry([410]));
        controller.setCursor(0);
        controller.tapMinus();

        expect(controller.displayExpression, '-410');
        expect(controller.cursorOffset, 1);
        expect(controller.displayCursorOffset, 1);
        expect(controller.liveTotal, -410);
        expect(controller.toScoreEntry(), ScoreEntry([-410]));
      });

      test('pressing plus at start removes leading minus on -410', () {
        controller.load(ScoreEntry([-410]));
        controller.setCursor(0);
        controller.tapPlus();

        expect(controller.displayExpression, '410');
        expect(controller.cursorOffset, 0);
        expect(controller.toScoreEntry(), ScoreEntry([410]));

        // Pressing plus again on positive |410 is a no-op.
        controller.tapPlus();
        expect(controller.displayExpression, '410');
        expect(controller.cursorOffset, 0);

        // Removing leading minus when cursor is right after it (-|410).
        controller.tapMinus();
        expect(controller.displayExpression, '-410');
        expect(controller.cursorOffset, 1);
        controller.tapPlus();
        expect(controller.displayExpression, '410');
        expect(controller.cursorOffset, 0);
      });

      test('editing middle term 43 to 42 in 34 + 43 + 32', () {
        controller.load(ScoreEntry([34, 43, 32]));
        // Raw: "34+43+32" -> after '3' of 43 is raw offset 5.
        controller.setCursor(5);
        expect(controller.displayCursorOffset, 7); // "34 + 43| + 32"

        controller.backspace();
        expect(controller.displayExpression, '34 + 4 + 32');
        expect(controller.liveTotal, 70);

        controller.appendDigit('2');
        expect(controller.displayExpression, '34 + 42 + 32');
        expect(controller.liveTotal, 108);
        expect(controller.toScoreEntry(), ScoreEntry([34, 42, 32]));
      });

      test('display offset snaps away from spaces around binary operators', () {
        controller.load(ScoreEntry([34, 43]));
        // Display: "34 + 43"
        // Indices: 0:'3', 1:'4', 2:' ', 3:'+', 4:' ', 5:'4', 6:'3'
        expect(controller.rawOffsetFromDisplayOffset(2), 2); // 34| + 43
        expect(controller.rawOffsetFromDisplayOffset(3), 2); // 34| + 43
        expect(controller.rawOffsetFromDisplayOffset(4), 3); // 34 + |43
        expect(controller.rawOffsetFromDisplayOffset(5), 3); // 34 + |43
        expect(controller.rawOffsetFromDisplayOffset(6), 4); // 34 + 4|3
        expect(controller.rawOffsetFromDisplayOffset(7), 5); // 34 + 43|
      });

      test('pressing operator adjacent to existing binary operator replaces it',
          () {
        controller.load(ScoreEntry([34, 43, 32]));

        // After '+': "34 + |43 + 32"
        controller.setCursor(3);
        controller.tapMinus();
        expect(controller.displayExpression, '34 - 43 + 32');
        expect(controller.cursorOffset, 3);
        expect(controller.liveTotal, 23);

        // Before '-': "34| - 43 + 32"
        controller.setCursor(2);
        controller.tapPlus();
        expect(controller.displayExpression, '34 + 43 + 32');
        expect(controller.cursorOffset, 3);
        expect(controller.liveTotal, 109);
      });

      test('deleting a middle term keeps gap live and drops empty term on commit',
          () {
        controller.load(ScoreEntry([34, 43, 32]));
        controller.setCursor(5); // 34 + 43| + 32
        controller
          ..backspace()
          ..backspace();

        expect(controller.displayExpression, '34 +  + 32');
        expect(controller.hasEmptyTermSlot, isTrue);
        expect(controller.liveTotal, 66);
        expect(controller.toScoreEntry(), ScoreEntry([34, 32]));

        // Typing a replacement fills the empty slot directly.
        controller
          ..appendDigit('1')
          ..appendDigit('0');
        expect(controller.displayExpression, '34 + 10 + 32');
        expect(controller.hasEmptyTermSlot, isFalse);
        expect(controller.liveTotal, 76);
        expect(controller.toScoreEntry(), ScoreEntry([34, 10, 32]));
      });

      test('backspacing binary operator merges surrounding digits up to 9 digits',
          () {
        controller.load(ScoreEntry([1234, 5678]));
        controller.setCursor(5); // 1234 + |5678
        controller.backspace();
        expect(controller.displayExpression, '12345678');
        expect(controller.cursorOffset, 4);
        expect(controller.toScoreEntry(), ScoreEntry([12345678]));

        // Merging 5 + 5 = 10 digits is blocked by maxDigitsPerTerm (9).
        controller.load(ScoreEntry([12345, 67890]));
        controller.setCursor(6); // 12345 + |67890
        controller.backspace();
        expect(controller.displayExpression, '12345 + 67890');
        expect(controller.cursorOffset, 6);
      });

      test('blocks leading zero before non-empty number', () {
        controller.load(ScoreEntry([410]));
        controller.setCursor(0);
        controller.appendDigit('0');
        expect(controller.displayExpression, '410');
        expect(controller.cursorOffset, 0);
      });

      test('splitting digits by inserting operator in the middle', () {
        controller.load(ScoreEntry([3443]));
        controller.setCursor(2); // 34|43
        controller.tapPlus();
        expect(controller.displayExpression, '34 + 43');
        expect(controller.toScoreEntry(), ScoreEntry([34, 43]));
      });

      test('cursor arrow helpers step over operators and jump to start/end', () {
        controller.load(ScoreEntry([34, 43]));
        expect(controller.canMoveCursorLeft, isTrue);
        expect(controller.canMoveCursorRight, isFalse);

        // Move past '3' and '4' of 43, then jump over '+' in a single step.
        controller.moveCursorLeft(); // 34 + 4|3
        expect(controller.displayCursorOffset, 6);
        controller.moveCursorLeft(); // 34 + |43
        expect(controller.displayCursorOffset, 5);
        controller.moveCursorLeft(); // 34| + 43
        expect(controller.displayCursorOffset, 2);
        expect(controller.canMoveCursorRight, isTrue);

        controller.moveCursorToStart(); // |34 + 43
        expect(controller.cursorOffset, 0);
        expect(controller.canMoveCursorLeft, isFalse);
        expect(controller.canMoveCursorRight, isTrue);

        controller.moveCursorToEnd(); // 34 + 43|
        expect(controller.displayCursorOffset, 7);
        expect(controller.canMoveCursorLeft, isTrue);
        expect(controller.canMoveCursorRight, isFalse);
      });
    });
  });
}
