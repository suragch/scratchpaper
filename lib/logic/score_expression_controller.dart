import 'package:flutter/foundation.dart';

import '../models/score_entry.dart';

/// Pure-Dart calculator state machine backing the inline score keypad.
///
/// Preserves individual signed integer terms so multi-score entries like
/// `10 + 10 - 5` are stored as `[10, 10, -5]`.
class ScoreExpressionController extends ChangeNotifier {
  static const int maxDigitsPerTerm = 6;

  final List<int> _committedTerms = [];
  int _currentSign = 1; // +1 or -1 for the active buffer
  String _currentDigits = '';
  bool _hasExplicitOperator = false;

  List<int> get committedTerms => List.unmodifiable(_committedTerms);
  bool get hasValue => _committedTerms.isNotEmpty || _currentDigits.isNotEmpty;
  bool get isEmpty => !hasValue && !_hasExplicitOperator;
  bool get hasPendingOperator => _hasExplicitOperator && _currentDigits.isEmpty;

  /// True when the expression contains more than one term (including an
  /// active digit term following a committed term).
  bool get hasMultipleTerms =>
      _committedTerms.length > 1 ||
      (_committedTerms.isNotEmpty && _currentDigits.isNotEmpty);

  int get liveTotal {
    var sum = 0;
    for (final term in _committedTerms) {
      sum += term;
    }
    if (_currentDigits.isNotEmpty) {
      sum += _currentSign * int.parse(_currentDigits);
    }
    return sum;
  }

  /// Formatted expression tape for display (e.g. `"10 + 10 - 5"` or `"-15"`).
  String get displayExpression {
    final buffer = StringBuffer();
    for (var i = 0; i < _committedTerms.length; i++) {
      final t = _committedTerms[i];
      if (i == 0) {
        buffer.write('$t');
      } else if (t < 0) {
        buffer.write(' - ${t.abs()}');
      } else {
        buffer.write(' + $t');
      }
    }

    if (_committedTerms.isEmpty) {
      if (_currentDigits.isEmpty) {
        if (_hasExplicitOperator && _currentSign < 0) {
          buffer.write('-');
        }
      } else {
        if (_currentSign < 0) {
          buffer.write('-');
        }
        buffer.write(_currentDigits);
      }
    } else {
      if (_currentSign < 0) {
        buffer.write(' - ');
      } else {
        buffer.write(' + ');
      }
      buffer.write(_currentDigits);
    }

    return buffer.toString();
  }

  void load(ScoreEntry entry) {
    _committedTerms.clear();
    if (entry.isEmpty) {
      _currentSign = 1;
      _currentDigits = '';
      _hasExplicitOperator = false;
    } else {
      final terms = entry.terms;
      if (terms.length > 1) {
        _committedTerms.addAll(terms.sublist(0, terms.length - 1));
      }
      final last = terms.last;
      _currentSign = last < 0 ? -1 : 1;
      _currentDigits = last.abs().toString();
      _hasExplicitOperator = _committedTerms.isNotEmpty || last < 0;
    }
    notifyListeners();
  }

  void appendDigit(String digit) {
    if (digit.length != 1) return;
    final code = digit.codeUnitAt(0);
    if (code < 0x30 || code > 0x39) return;

    if (_currentDigits == '0') {
      if (digit == '0') return;
      _currentDigits = digit;
    } else if (_currentDigits.length < maxDigitsPerTerm) {
      _currentDigits += digit;
    } else {
      return;
    }
    notifyListeners();
  }

  void tapPlus() {
    if (_committedTerms.isEmpty && _currentDigits.isEmpty) {
      if (_currentSign == 1 && !_hasExplicitOperator) return;
      _currentSign = 1;
      _hasExplicitOperator = false;
    } else if (_currentDigits.isNotEmpty) {
      _committedTerms.add(_currentSign * int.parse(_currentDigits));
      _currentSign = 1;
      _currentDigits = '';
      _hasExplicitOperator = true;
    } else {
      if (_currentSign == 1 && _hasExplicitOperator) return;
      _currentSign = 1;
      _hasExplicitOperator = true;
    }
    notifyListeners();
  }

  void tapMinus() {
    if (_committedTerms.isEmpty && _currentDigits.isEmpty) {
      if (_currentSign == -1 && _hasExplicitOperator) return;
      _currentSign = -1;
      _hasExplicitOperator = true;
    } else if (_currentDigits.isNotEmpty) {
      _committedTerms.add(_currentSign * int.parse(_currentDigits));
      _currentSign = -1;
      _currentDigits = '';
      _hasExplicitOperator = true;
    } else {
      if (_currentSign == -1 && _hasExplicitOperator) return;
      _currentSign = -1;
      _hasExplicitOperator = true;
    }
    notifyListeners();
  }

  void backspace() {
    if (_currentDigits.isNotEmpty) {
      _currentDigits = _currentDigits.substring(0, _currentDigits.length - 1);
      notifyListeners();
      return;
    }
    if (!_hasExplicitOperator) return;

    if (_committedTerms.isEmpty) {
      _currentSign = 1;
      _hasExplicitOperator = false;
    } else {
      final last = _committedTerms.removeLast();
      _currentSign = last < 0 ? -1 : 1;
      _currentDigits = last.abs().toString();
      _hasExplicitOperator = _committedTerms.isNotEmpty || last < 0;
    }
    notifyListeners();
  }

  void clear() {
    if (isEmpty) return;
    _committedTerms.clear();
    _currentSign = 1;
    _currentDigits = '';
    _hasExplicitOperator = false;
    notifyListeners();
  }

  /// Converts the current keypad state into an immutable [ScoreEntry].
  ///
  /// Drops any dangling trailing operator gracefully. Returns
  /// [ScoreEntry.empty] if no numeric value has been entered.
  ScoreEntry toScoreEntry() {
    if (_committedTerms.isEmpty && _currentDigits.isEmpty) {
      return const ScoreEntry.empty();
    }
    if (_currentDigits.isNotEmpty) {
      final active = _currentSign * int.parse(_currentDigits);
      return ScoreEntry([..._committedTerms, active]);
    }
    return ScoreEntry(List<int>.of(_committedTerms));
  }
}
