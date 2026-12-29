import 'package:flutter/foundation.dart';

import 'score_entry.dart';

@immutable
class Round {
  Round({
    required this.id,
    this.label,
    Map<String, ScoreEntry> scores = const {},
  }) : scores = Map.unmodifiable(scores);

  final String id;
  final String? label;
  final Map<String, ScoreEntry> scores;

  ScoreEntry entryFor(String playerId) =>
      scores[playerId] ?? const ScoreEntry.empty();

  bool hasAnyScore(Iterable<String> playerIds) =>
      playerIds.any((id) => entryFor(id).isNotEmpty);

  bool isCompleteFor(Iterable<String> playerIds) {
    final ids = playerIds.toList(growable: false);
    return ids.isNotEmpty && ids.every((id) => entryFor(id).isNotEmpty);
  }

  /// Returns a copy with [scores] updated for [playerId].
  /// Passing an empty [ScoreEntry] removes the entry from the map.
  Round withScore(String playerId, ScoreEntry entry) {
    final updated = Map<String, ScoreEntry>.of(scores);
    if (entry.isEmpty) {
      updated.remove(playerId);
    } else {
      updated[playerId] = entry;
    }
    return Round(id: id, label: label, scores: updated);
  }

  Round withoutPlayer(String playerId) {
    if (!scores.containsKey(playerId)) return this;
    final updated = Map<String, ScoreEntry>.of(scores)..remove(playerId);
    return Round(id: id, label: label, scores: updated);
  }

  Round copyWith({
    String? id,
    String? label,
    bool clearLabel = false,
    Map<String, ScoreEntry>? scores,
  }) =>
      Round(
        id: id ?? this.id,
        label: clearLabel ? null : (label ?? this.label),
        scores: scores ?? this.scores,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'scores': scores.map((key, value) => MapEntry(key, value.toJson())),
      };

  factory Round.fromJson(Map<String, dynamic> json) {
    final rawScores = json['scores'] as Map<String, dynamic>? ?? const {};
    return Round(
      id: json['id'] as String,
      label: json['label'] as String?,
      scores: rawScores.map(
        (key, value) => MapEntry(
          key,
          ScoreEntry.fromJson(value as List<dynamic>),
        ),
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Round &&
          id == other.id &&
          label == other.label &&
          mapEquals(scores, other.scores);

  @override
  int get hashCode => Object.hash(
        id,
        label,
        Object.hashAllUnordered(
          scores.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  @override
  String toString() => 'Round(id: $id, label: $label, scores: $scores)';
}
