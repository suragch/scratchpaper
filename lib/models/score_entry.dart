import 'package:flutter/foundation.dart';

/// Immutable score cell storing each individual signed integer term.
///
/// An empty [terms] list means the cell has not been scored yet (blank),
/// whereas `[0]` represents an explicit score of zero.
@immutable
class ScoreEntry {
  ScoreEntry(List<int> terms) : terms = List.unmodifiable(terms);
  const ScoreEntry.empty() : terms = const [];

  final List<int> terms;

  bool get isEmpty => terms.isEmpty;
  bool get isNotEmpty => terms.isNotEmpty;
  bool get hasMultipleTerms => terms.length > 1;

  int get total => terms.fold(0, (sum, term) => sum + term);

  /// Formats `[10, 10, -5]` as `"10 + 10 - 5"` and `[-5, 10]` as `"-5 + 10"`.
  String get formattedExpression {
    if (terms.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < terms.length; i++) {
      final t = terms[i];
      if (i == 0) {
        buffer.write('$t');
      } else if (t < 0) {
        buffer.write(' - ${t.abs()}');
      } else {
        buffer.write(' + $t');
      }
    }
    return buffer.toString();
  }

  /// Compact version for narrow score cells, e.g. `"10+10-5"`.
  String get compactExpression {
    if (terms.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < terms.length; i++) {
      final t = terms[i];
      if (i == 0) {
        buffer.write('$t');
      } else if (t < 0) {
        buffer.write('-${t.abs()}');
      } else {
        buffer.write('+$t');
      }
    }
    return buffer.toString();
  }

  List<int> toJson() => List<int>.of(terms);

  factory ScoreEntry.fromJson(List<dynamic> json) =>
      ScoreEntry(json.map((e) => (e as num).toInt()).toList(growable: false));

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScoreEntry && listEquals(terms, other.terms);

  @override
  int get hashCode => Object.hashAll(terms);

  @override
  String toString() => 'ScoreEntry($terms)';
}
