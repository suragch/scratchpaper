import 'package:flutter/foundation.dart';

import '../models/score_entry.dart';

/// Pure-Dart cursor-based calculator state machine backing the inline score
/// keypad.
///
/// Preserves individual signed integer terms so multi-score entries like
/// `10 + 10 - 5` are stored as `[10, 10, -5]`.
class ScoreExpressionController extends ChangeNotifier {
  static const int maxDigitsPerTerm = 9;

  /// Compact canonical buffer containing only `'0'..'9'`, `'+'`, and `'-'`.
  ///
  /// Formatted for display via [displayExpression] with spaces around binary
  /// operators (`"34 + 43 + 32"`) and no space after a leading unary operator
  /// (`"-410"`).
  String _raw = '';
  int _cursor = 0;

  static bool _isOperator(String ch) => ch == '+' || ch == '-';

  static bool _isDigit(String ch) {
    if (ch.length != 1) return false;
    final code = ch.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }

  /// Cursor offset within the compact raw expression (`0..rawLength`).
  int get cursorOffset => _cursor;

  bool get canMoveCursorLeft => _cursor > 0;
  bool get canMoveCursorRight => _cursor < _raw.length;

  void moveCursorLeft() => setCursor(_cursor - 1);
  void moveCursorRight() => setCursor(_cursor + 1);
  void moveCursorToStart() => setCursor(0);
  void moveCursorToEnd() => setCursor(_raw.length);

  /// Cursor offset within [displayExpression].
  int get displayCursorOffset {
    var offset = 0;
    for (var i = 0; i < _cursor; i++) {
      final ch = _raw[i];
      if (_isOperator(ch) && i > 0) {
        offset += 3; // ' + ' or ' - '
      } else {
        offset += 1;
      }
    }
    return offset;
  }

  /// Maps an offset inside [displayExpression] back to the nearest valid
  /// cursor offset in the raw expression, snapping away from operator spaces.
  int rawOffsetFromDisplayOffset(int displayOffset) {
    if (displayOffset <= 0 || _raw.isEmpty) return 0;
    var pos = 0;
    for (var i = 0; i < _raw.length; i++) {
      final ch = _raw[i];
      if (_isOperator(ch) && i > 0) {
        // Binary operator occupies [pos, pos + 3): ' ', op, ' '.
        // Snap <= pos + 1 before the operator, >= pos + 2 after it.
        if (displayOffset <= pos + 1) return i;
        if (displayOffset < pos + 3) return i + 1;
        pos += 3;
      } else {
        if (displayOffset <= pos) return i;
        pos += 1;
      }
    }
    return _raw.length;
  }

  List<int> _parseTerms() {
    if (_raw.isEmpty) return const [];
    final terms = <int>[];
    var i = 0;
    while (i < _raw.length) {
      var sign = 1;
      if (_isOperator(_raw[i])) {
        sign = _raw[i] == '-' ? -1 : 1;
        i += 1;
      }
      final start = i;
      while (i < _raw.length && _isDigit(_raw[i])) {
        i += 1;
      }
      if (i > start) {
        terms.add(sign * int.parse(_raw.substring(start, i)));
      }
    }
    return terms;
  }

  bool get hasValue => _parseTerms().isNotEmpty;
  bool get isEmpty => _raw.isEmpty;
  bool get hasPendingOperator =>
      _raw.isNotEmpty && _isOperator(_raw[_raw.length - 1]);

  /// True when the expression contains a leading `+`, consecutive operators
  /// (e.g. `34 +  + 32`), or a dangling trailing operator.
  bool get hasEmptyTermSlot {
    if (_raw.isEmpty) return false;
    if (_raw[0] == '+') return true;
    if (_isOperator(_raw[_raw.length - 1])) return true;
    for (var i = 1; i < _raw.length; i++) {
      if (_isOperator(_raw[i]) && _isOperator(_raw[i - 1])) {
        return true;
      }
    }
    return false;
  }

  /// True when the expression contains more than one numeric term.
  bool get hasMultipleTerms => _parseTerms().length > 1;

  int get liveTotal {
    var sum = 0;
    for (final term in _parseTerms()) {
      sum += term;
    }
    return sum;
  }

  /// Formatted expression for display (e.g. `"10 + 10 - 5"` or `"-410"`).
  String get displayExpression {
    if (_raw.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < _raw.length; i++) {
      final ch = _raw[i];
      if (_isOperator(ch) && i > 0) {
        buffer
          ..write(' ')
          ..write(ch)
          ..write(' ');
      } else {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  void setCursor(int rawOffset) {
    final clamped = rawOffset.clamp(0, _raw.length);
    if (clamped == _cursor) return;
    _cursor = clamped;
    notifyListeners();
  }

  void setCursorFromDisplayOffset(int displayOffset) {
    setCursor(rawOffsetFromDisplayOffset(displayOffset));
  }

  void load(ScoreEntry entry) {
    if (entry.isEmpty) {
      _raw = '';
      _cursor = 0;
    } else {
      final buffer = StringBuffer();
      final terms = entry.terms;
      for (var i = 0; i < terms.length; i++) {
        final t = terms[i];
        if (i == 0) {
          buffer.write('$t');
        } else if (t < 0) {
          buffer
            ..write('-')
            ..write(t.abs());
        } else {
          buffer
            ..write('+')
            ..write(t);
        }
      }
      _raw = buffer.toString();
      _cursor = _raw.length;
    }
    notifyListeners();
  }

  (int start, int end) _digitRunBounds(int pos) {
    var start = pos;
    while (start > 0 && _isDigit(_raw[start - 1])) {
      start -= 1;
    }
    var end = pos;
    while (end < _raw.length && _isDigit(_raw[end])) {
      end += 1;
    }
    return (start, end);
  }

  void appendDigit(String digit) {
    if (!_isDigit(digit)) return;

    final (runStart, runEnd) = _digitRunBounds(_cursor);
    final runText = _raw.substring(runStart, runEnd);

    // Replace a lone '0' with a non-zero digit; ignore extra leading zeros.
    if (runText == '0') {
      if (digit == '0') return;
      _raw = _raw.replaceRange(runStart, runEnd, digit);
      _cursor = runStart + 1;
      notifyListeners();
      return;
    }

    // Avoid inserting a leading zero before a non-empty number (e.g. 0410).
    if (_cursor == runStart && digit == '0' && runText.isNotEmpty) {
      return;
    }

    if (runText.length >= maxDigitsPerTerm) {
      return;
    }

    _raw = _raw.replaceRange(_cursor, _cursor, digit);
    _cursor += 1;
    notifyListeners();
  }

  void tapPlus() => _tapOperator('+');

  void tapMinus() => _tapOperator('-');

  void _tapOperator(String op) {
    // At the start of the expression: manage leading unary sign only.
    if (_cursor == 0) {
      if (_raw.isNotEmpty && _isOperator(_raw[0])) {
        if (op == '+') {
          _raw = _raw.substring(1);
          notifyListeners();
        } else if (_raw[0] != '-') {
          _raw = '-${_raw.substring(1)}';
          _cursor = 1;
          notifyListeners();
        } else {
          _cursor = 1;
          notifyListeners();
        }
        return;
      }
      if (op == '+') return;
      _raw = '-$_raw';
      _cursor = 1;
      notifyListeners();
      return;
    }

    // Immediately after a leading unary operator (e.g. "-|410" or "-|").
    if (_cursor == 1 && _isOperator(_raw[0])) {
      if (op == '+') {
        _raw = _raw.substring(1);
        _cursor = 0;
        notifyListeners();
      } else if (_raw[0] != '-') {
        _raw = '-${_raw.substring(1)}';
        notifyListeners();
      }
      return;
    }

    // Adjacent to an existing operator: replace it in place.
    if (_isOperator(_raw[_cursor - 1])) {
      if (_raw[_cursor - 1] == op) return;
      _raw = _raw.replaceRange(_cursor - 1, _cursor, op);
      notifyListeners();
      return;
    }
    if (_cursor < _raw.length && _isOperator(_raw[_cursor])) {
      if (_raw[_cursor] != op) {
        _raw = _raw.replaceRange(_cursor, _cursor + 1, op);
      }
      _cursor += 1;
      notifyListeners();
      return;
    }

    // Between digits or at the end after a digit: insert the operator.
    _raw = _raw.replaceRange(_cursor, _cursor, op);
    _cursor += 1;
    notifyListeners();
  }

  void backspace() {
    if (_cursor <= 0 || _raw.isEmpty) return;

    final removeIndex = _cursor - 1;
    final removed = _raw[removeIndex];

    // Prevent deleting a binary operator if it would merge two digit runs
    // past maxDigitsPerTerm.
    if (_isOperator(removed) &&
        removeIndex > 0 &&
        removeIndex + 1 < _raw.length &&
        _isDigit(_raw[removeIndex - 1]) &&
        _isDigit(_raw[removeIndex + 1])) {
      final (leftStart, leftEnd) = _digitRunBounds(removeIndex);
      final (rightStart, rightEnd) = _digitRunBounds(removeIndex + 1);
      final mergedLength = (leftEnd - leftStart) + (rightEnd - rightStart);
      if (mergedLength > maxDigitsPerTerm) {
        return;
      }
    }

    _raw = _raw.replaceRange(removeIndex, _cursor, '');
    _cursor -= 1;
    notifyListeners();
  }

  void clear() {
    if (isEmpty) return;
    _raw = '';
    _cursor = 0;
    notifyListeners();
  }

  /// Converts the current keypad state into an immutable [ScoreEntry].
  ///
  /// Drops any dangling operators or empty middle terms gracefully. Returns
  /// [ScoreEntry.empty] if no numeric value has been entered.
  ScoreEntry toScoreEntry() {
    final terms = _parseTerms();
    if (terms.isEmpty) return const ScoreEntry.empty();
    return ScoreEntry(terms);
  }
}
