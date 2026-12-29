import 'package:flutter/foundation.dart';

import 'win_condition.dart';

@immutable
class SavedGamePreset {
  const SavedGamePreset({
    required this.name,
    required this.winCondition,
    required this.lastUsedAt,
  });

  final String name;
  final WinCondition winCondition;
  final DateTime lastUsedAt;

  String get normalizedKey => normalizeKey(name);

  static String normalizeKey(String raw) => raw.trim().toLowerCase();

  SavedGamePreset copyWith({
    String? name,
    WinCondition? winCondition,
    DateTime? lastUsedAt,
  }) =>
      SavedGamePreset(
        name: name ?? this.name,
        winCondition: winCondition ?? this.winCondition,
        lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedGamePreset &&
          name == other.name &&
          winCondition == other.winCondition &&
          lastUsedAt.isAtSameMomentAs(other.lastUsedAt);

  @override
  int get hashCode => Object.hash(name, winCondition, lastUsedAt.toUtc());

  @override
  String toString() =>
      'SavedGamePreset(name: $name, winCondition: $winCondition, lastUsedAt: $lastUsedAt)';
}
