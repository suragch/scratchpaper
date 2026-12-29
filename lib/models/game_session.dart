import 'package:flutter/foundation.dart';

import 'player.dart';
import 'round.dart';
import 'win_condition.dart';

@immutable
class GameSession {
  static const int currentSchemaVersion = 1;

  GameSession({
    required this.id,
    this.title,
    required this.createdAt,
    required this.updatedAt,
    required List<Player> players,
    required List<Round> rounds,
    this.winCondition = WinCondition.highWins,
  })  : players = List.unmodifiable(players),
        rounds = List.unmodifiable(rounds);

  final String id;
  final String? title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<Player> players;
  final List<Round> rounds;
  final WinCondition winCondition;

  bool get hasAnyScores {
    final playerIds = players.map((p) => p.id).toList(growable: false);
    return rounds.any((r) => r.hasAnyScore(playerIds));
  }

  /// True if the game has a custom title, any labeled round, or players other
  /// than the untouched default `Player 1` / `Player 2` roster.
  bool get hasCustomSetup {
    if (title != null && title!.trim().isNotEmpty) return true;
    if (rounds.any((r) => r.label != null && r.label!.trim().isNotEmpty)) {
      return true;
    }
    if (players.length != 2) return true;
    return players[0].name != 'Player 1' || players[1].name != 'Player 2';
  }

  bool get hasIncompleteLastRound {
    if (rounds.isEmpty || players.isEmpty) return false;
    final playerIds = players.map((p) => p.id);
    final last = rounds.last;
    return !last.isCompleteFor(playerIds);
  }

  int totalForPlayer(String playerId) => rounds.fold(
        0,
        (sum, round) => sum + round.entryFor(playerId).total,
      );

  /// Returns IDs of all players tied for first place.
  /// Returns an empty set when no scores have been entered yet.
  Set<String> get leaderPlayerIds {
    if (players.isEmpty || !hasAnyScores) return const {};
    int? bestScore;
    final leaders = <String>{};

    for (final player in players) {
      final score = totalForPlayer(player.id);
      if (bestScore == null) {
        bestScore = score;
        leaders.add(player.id);
      } else {
        final isBetter = winCondition == WinCondition.highWins
            ? score > bestScore
            : score < bestScore;
        if (isBetter) {
          bestScore = score;
          leaders
            ..clear()
            ..add(player.id);
        } else if (score == bestScore) {
          leaders.add(player.id);
        }
      }
    }
    return leaders;
  }

  GameSession copyWith({
    String? id,
    String? title,
    bool clearTitle = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<Player>? players,
    List<Round>? rounds,
    WinCondition? winCondition,
  }) =>
      GameSession(
        id: id ?? this.id,
        title: clearTitle ? null : (title ?? this.title),
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        players: players ?? this.players,
        rounds: rounds ?? this.rounds,
        winCondition: winCondition ?? this.winCondition,
      );

  Map<String, dynamic> toJson() => {
        'schemaVersion': currentSchemaVersion,
        'id': id,
        'title': title,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'winCondition': winCondition.toJson(),
        'players': players.map((p) => p.toJson()).toList(growable: false),
        'rounds': rounds.map((r) => r.toJson()).toList(growable: false),
      };

  factory GameSession.fromJson(Map<String, dynamic> json) {
    final rawPlayers = json['players'] as List<dynamic>? ?? const [];
    final rawRounds = json['rounds'] as List<dynamic>? ?? const [];
    return GameSession(
      id: json['id'] as String,
      title: json['title'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      winCondition: WinCondition.fromJson(json['winCondition'] as String?),
      players: rawPlayers
          .map((e) => Player.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      rounds: rawRounds
          .map((e) => Round.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GameSession &&
          id == other.id &&
          title == other.title &&
          createdAt.isAtSameMomentAs(other.createdAt) &&
          updatedAt.isAtSameMomentAs(other.updatedAt) &&
          listEquals(players, other.players) &&
          listEquals(rounds, other.rounds) &&
          winCondition == other.winCondition;

  @override
  int get hashCode => Object.hash(
        id,
        title,
        createdAt.toUtc(),
        updatedAt.toUtc(),
        Object.hashAll(players),
        Object.hashAll(rounds),
        winCondition,
      );

  @override
  String toString() =>
      'GameSession(id: $id, players: ${players.length}, rounds: ${rounds.length})';
}
