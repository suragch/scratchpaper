import 'package:flutter/foundation.dart';

@immutable
class Player {
  const Player({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;

  Player copyWith({String? id, String? name}) => Player(
        id: id ?? this.id,
        name: name ?? this.name,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
      };

  factory Player.fromJson(Map<String, dynamic> json) => Player(
        id: json['id'] as String,
        name: json['name'] as String,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Player && id == other.id && name == other.name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'Player(id: $id, name: $name)';
}
