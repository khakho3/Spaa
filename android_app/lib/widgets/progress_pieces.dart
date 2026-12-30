import 'package:flutter/material.dart';

import '../game/progress.dart';
import '../theme/spa_theme.dart';

class Meter extends StatelessWidget {
  const Meter({required this.share, this.from = 0, super.key});

  /// How full it is, from 0 to 1.
  final double share;

  /// Where it starts filling from when it first appears.
  final double from;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: from, end: share.clamp(0.0, 1.0)),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 1100),
    curve: Curves.easeOutCubic,
    builder: (context, share, _) => Container(
      height: 7,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: TableColors.input,
        borderRadius: BorderRadius.circular(9),
      ),
      child: FractionallySizedBox(
        widthFactor: share,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            gradient: const LinearGradient(
              colors: [Color(0xFFD99B16), TableColors.gold],
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
}

/// How far a player is through their rank, and what the next one needs.
class RankMeter extends StatelessWidget {
  const RankMeter(this.profile, {super.key});

  final PlayerProfile profile;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Meter(share: profile.rankShare),
      const SizedBox(height: 5),
      Text(
        profile.nextRankTitle == null
            ? 'Highest rank reached'
            : '${profile.nextRankXp - profile.xp} XP to ${profile.nextRankTitle}',
        style: const TextStyle(color: TableColors.muted, fontSize: 11),
      ),
    ],
  );
}

class AchievementRow extends StatelessWidget {
  const AchievementRow(this.achievement, {super.key});

  final Achievement achievement;

  @override
  Widget build(BuildContext context) {
    final Achievement(:title, :description, :goal, :progress, :isEarned) =
        achievement;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF052F27),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: isEarned ? const Color(0xFF8A6517) : TableColors.line,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isEarned ? Icons.star_rounded : Icons.star_border_rounded,
            color: isEarned ? TableColors.gold : const Color(0xFF9DB9AD),
            size: 21,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: isEarned ? TableColors.gold : Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    color: Color(0xFF9DB9AD),
                    fontSize: 11,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          if (!isEarned && goal > 1)
            Text(
              '${progress < goal ? progress : goal}/$goal',
              style: const TextStyle(
                color: Color(0xFF9DB9AD),
                fontSize: 11,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}
