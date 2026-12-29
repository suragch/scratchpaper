import 'package:flutter/foundation.dart';

@immutable
class SavedPlayerName {
  const SavedPlayerName({
    required this.name,
    required this.lastUsedAt,
  });

  final String name;
  final DateTime lastUsedAt;

  String get normalizedKey => normalizeKey(name);

  static String normalizeKey(String raw) => raw.trim().toLowerCase();

  SavedPlayerName copyWith({
    String? name,
    DateTime? lastUsedAt,
  }) =>
      SavedPlayerName(
        name: name ?? this.name,
        lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedPlayerName &&
          name == other.name &&
          lastUsedAt.isAtSameMomentAs(other.lastUsedAt);

  @override
  int get hashCode => Object.hash(name, lastUsedAt.toUtc());

  @override
  String toString() => 'SavedPlayerName(name: $name, lastUsedAt: $lastUsedAt)';
}
