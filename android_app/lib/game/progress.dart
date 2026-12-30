import 'room.dart' show Json;

int _int(Object? value) => value is num ? value.toInt() : 0;
String _text(Object? value) => value is String ? value : '';
List<T> _list<T>(Object? value, T Function(Json) read) => [
  if (value is List)
    for (final item in value)
      if (item is Map) read(Json.from(item)),
];

class Achievement {
  Achievement.fromJson(Json json)
    : title = _text(json['title']),
      description = _text(json['description']),
      goal = _int(json['goal']),
      progress = _int(json['progress']),
      isEarned = json['earnedAt'] != null;

  final String title;
  final String description;
  final int goal;
  final int progress;
  final bool isEarned;
}

/// A player's record on the server.
class PlayerProfile {
  PlayerProfile.fromJson(Json json)
    : xp = _int(json['xp']),
      rank = _text(json['rank']),
      rankXp = _int(json['rankXp']),
      nextRankTitle = json['nextRank'] is Map
          ? _text((json['nextRank'] as Map)['title'])
          : null,
      nextRankXp = json['nextRank'] is Map
          ? _int((json['nextRank'] as Map)['xp'])
          : 0,
      matchesPlayed = _int(json['matchesPlayed']),
      matchesWon = _int(json['matchesWon']),
      streak = _int(json['streak']),
      bestStreak = _int(json['bestStreak']),
      points = _int(json['points']),
      dry6 = _int(json['dry6']),
      dry7 = _int(json['dry7']),
      chains = _int(json['chains']),
      achievements = _list(json['achievements'], Achievement.fromJson);

  final int xp;
  final String rank;

  /// The XP this rank starts at.
  final int rankXp;

  /// Null at the highest rank.
  final String? nextRankTitle;
  final int nextRankXp;
  final int matchesPlayed;
  final int matchesWon;
  final int streak;
  final int bestStreak;
  final int points;
  final int dry6;
  final int dry7;
  final int chains;
  final List<Achievement> achievements;

  /// How far through this rank the player is, from 0 to 1.
  double get rankShare => nextRankTitle == null
      ? 1
      : ((xp - rankXp) / (nextRankXp - rankXp)).clamp(0.0, 1.0);

  /// The unfinished achievement this player is closest to.
  Achievement? get nextGoal {
    Achievement? best;
    double share(Achievement goal) => goal.progress / goal.goal;
    for (final candidate in achievements) {
      if (candidate.isEarned) continue;
      if (best == null || share(candidate) > share(best)) best = candidate;
    }
    return best;
  }
}

/// What one finished match was worth beyond the score.
class MatchProgress {
  MatchProgress.fromJson(Json json)
    : xpEarned = _int(json['xpEarned']),
      rankUp = json['rankUp'] is String ? json['rankUp'] as String : null,
      newAchievements = _list(json['newAchievements'], Achievement.fromJson),
      profile = PlayerProfile.fromJson(Json.from(json['profile'] as Map));

  final int xpEarned;

  /// The new rank, when this match earned one.
  final String? rankUp;
  final List<Achievement> newAchievements;
  final PlayerProfile profile;
}

class LeaderboardEntry {
  LeaderboardEntry.fromJson(Json json)
    : position = _int(json['position']),
      name = _text(json['name']),
      rank = _text(json['rank']),
      xp = _int(json['xp']),
      wins = _int(json['wins']),
      isMe = json['isMe'] == true;

  final int position;
  final String name;
  final String rank;
  final int xp;
  final int wins;
  final bool isMe;
}

class Leaderboard {
  Leaderboard.fromJson(Json json)
    : entries = _list(json['entries'], LeaderboardEntry.fromJson),
      me = json['me'] is Map
          ? LeaderboardEntry.fromJson(Json.from(json['me'] as Map))
          : null,
      playerCount = _int(json['playerCount']);

  final List<LeaderboardEntry> entries;

  /// This player's own place, also when it is too low for the list.
  final LeaderboardEntry? me;
  final int playerCount;
}
