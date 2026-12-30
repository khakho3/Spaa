'use client';

import type { Achievement, PlayerProfile } from '@/game/types';

/** How far a player is through their rank, and what the next one needs. */
export function RankMeter({ profile }: { profile: PlayerProfile }) {
  const { nextRank, rankXp, xp } = profile;
  const share = nextRank ? (xp - rankXp) / (nextRank.xp - rankXp) : 1;
  return <div className="rank-meter">
    <span className="meter"><i style={{ width: `${share * 100}%` }} /></span>
    <small>{nextRank ? `${nextRank.xp - xp} XP to ${nextRank.title}` : 'Highest rank reached'}</small>
  </div>;
}

export function AchievementRow({ achievement }: { achievement: Achievement }) {
  const { title, description, goal, progress, earnedAt } = achievement;
  return <div className={`achievement ${earnedAt ? 'earned' : ''}`}>
    <i aria-hidden="true">{earnedAt ? '★' : '☆'}</i>
    <span><b>{title}</b><small>{description}</small></span>
    {!earnedAt && goal > 1 && <em>{Math.min(progress, goal)}/{goal}</em>}
  </div>;
}

/** The unfinished achievement this player is closest to. */
export function nextGoal(profile: PlayerProfile): Achievement | null {
  const open = profile.achievements.filter((achievement) => !achievement.earnedAt);
  const share = ({ progress, goal }: Achievement) => progress / goal;
  return open.reduce<Achievement | null>(
    (best, candidate) => (best === null || share(candidate) > share(best) ? candidate : best),
    null,
  );
}
