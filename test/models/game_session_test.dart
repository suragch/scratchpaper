import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scratchpaper/models/game_session.dart';
import 'package:scratchpaper/models/player.dart';
import 'package:scratchpaper/models/round.dart';
import 'package:scratchpaper/models/score_entry.dart';
import 'package:scratchpaper/models/win_condition.dart';

void main() {
  group('ScoreEntry', () {
    test('formats positive and negative terms cleanly', () {
      expect(const ScoreEntry.empty().formattedExpression, '');
      expect(ScoreEntry([0]).formattedExpression, '0');
      expect(ScoreEntry([10, 10, -5]).formattedExpression, '10 + 10 - 5');
      expect(ScoreEntry([-5, 10]).formattedExpression, '-5 + 10');
      expect(ScoreEntry([10, 10, -5]).total, 15);
    });
  });

  group('GameSession', () {
    const alice = Player(id: 'p1', name: 'Alice');
    const bob = Player(id: 'p2', name: 'Bob');
    const carol = Player(id: 'p3', name: 'Carol');

    GameSession makeGame({
      required List<Round> rounds,
      WinCondition winCondition = WinCondition.highWins,
      String? title,
    }) {
      final now = DateTime.utc(2026, 12, 28, 22, 56);
      return GameSession(
        id: 'g1',
        title: title,
        createdAt: now,
        updatedAt: now,
        players: const [alice, bob, carol],
        rounds: rounds,
        winCondition: winCondition,
      );
    }

    test('returns no leaders when no scores have been entered', () {
      final game = makeGame(rounds: [Round(id: 'r1')]);
      expect(game.hasAnyScores, isFalse);
      expect(game.leaderPlayerIds, isEmpty);
    });

    test('explicit zero counts as scored and highlights leader', () {
      final game = makeGame(
        winCondition: WinCondition.lowWins,
        rounds: [
          Round(
            id: 'r1',
            scores: {
              'p1': ScoreEntry([0]),
              'p2': ScoreEntry([10]),
              'p3': ScoreEntry([5]),
            },
          ),
        ],
      );
      expect(game.hasAnyScores, isTrue);
      expect(game.leaderPlayerIds, {'p1'});
    });

    test('calculates leaders accurately for highWins, lowWins, ties, and negatives', () {
      final rounds = [
        Round(
          id: 'r1',
          scores: {
            'p1': ScoreEntry([10, -20]), // -10
            'p2': ScoreEntry([15]), // 15
            'p3': ScoreEntry([10, 5]), // 15
          },
        ),
      ];

      final highGame = makeGame(rounds: rounds, winCondition: WinCondition.highWins);
      expect(highGame.leaderPlayerIds, {'p2', 'p3'});

      final lowGame = makeGame(rounds: rounds, winCondition: WinCondition.lowWins);
      expect(lowGame.leaderPlayerIds, {'p1'});
    });

    test('JSON round-trip preserves full equality', () {
      final original = makeGame(
        title: 'Book & Run',
        winCondition: WinCondition.lowWins,
        rounds: [
          Round(
            id: 'r1',
            label: '2 Books',
            scores: {
              'p1': ScoreEntry([0]),
              'p2': ScoreEntry([10, 10, -5, 15]),
            },
          ),
        ],
      );

      final encoded = jsonEncode(original.toJson());
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;
      expect(decoded['schemaVersion'], GameSession.currentSchemaVersion);

      final restored = GameSession.fromJson(decoded);
      expect(restored, original);
    });
  });
}
