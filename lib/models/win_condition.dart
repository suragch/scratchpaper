enum WinCondition {
  highWins,
  lowWins;

  String toJson() => name;

  static WinCondition fromJson(String? value) =>
      value == 'lowWins' ? WinCondition.lowWins : WinCondition.highWins;
}
