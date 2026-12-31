import 'package:flutter/material.dart';

import '../game/progress.dart';
import '../services/game_server_service.dart';
import '../theme/spa_theme.dart';

class LeaderboardTab extends StatefulWidget {
  const LeaderboardTab({required this.server, super.key});

  /// Null for a guest.
  final GameServerService? server;

  @override
  State<LeaderboardTab> createState() => _LeaderboardTabState();
}

class _LeaderboardTabState extends State<LeaderboardTab> {
  bool _isThisWeek = true;
  late Future<Leaderboard>? _board = _load();

  Future<Leaderboard>? _load() =>
      widget.server?.loadLeaderboard(thisWeek: _isThisWeek);

  void _show({required bool thisWeek}) => setState(() {
    _isThisWeek = thisWeek;
    _board = _load();
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Leaderboard',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 5),
          Text(
            'Ranked by XP. Beating people earns the most.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          if (_board == null)
            const Expanded(
              child: _EmptyBoard(
                title: 'Sign in to take your place',
                detail: 'Guests can play the AI, but only accounts keep XP.',
              ),
            )
          else ...[
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('This week')),
                ButtonSegment(value: false, label: Text('All time')),
              ],
              selected: {_isThisWeek},
              onSelectionChanged: (choice) => _show(thisWeek: choice.first),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder(
                future: _board,
                builder: (context, result) {
                  if (result.connectionState != ConnectionState.done) {
                    return Center(
                      child: CircularProgressIndicator(
                        color: context.spa.accent,
                      ),
                    );
                  }
                  final board = result.data;
                  if (board == null) {
                    return _EmptyBoard(
                      title: 'The leaderboard is not available right now',
                      onRetry: () => _show(thisWeek: _isThisWeek),
                    );
                  }
                  if (board.entries.isEmpty) {
                    return _EmptyBoard(
                      title: 'Nobody has scored yet',
                      detail: _isThisWeek
                          ? 'The week starts on Monday. Win a match to take '
                                'first place.'
                          : 'Win a match to take first place.',
                    );
                  }
                  return _Board(board);
                },
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _Board extends StatelessWidget {
  const _Board(this.board);

  final Leaderboard board;

  @override
  Widget build(BuildContext context) {
    final me = board.me;
    final rows = [
      ...board.entries,
      // A player below the listed places still sees their own.
      if (me != null && !board.entries.any((entry) => entry.isMe)) me,
    ];
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 18),
      itemCount: rows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 7),
      itemBuilder: (context, index) => _BoardRow(rows[index]),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow(this.entry);

  final LeaderboardEntry entry;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: context.spa.panel,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(
        color: entry.isMe ? context.spa.accent : context.spa.line,
      ),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 34,
          child: Text(
            '${entry.position}',
            style: TextStyle(
              color: entry.position <= 3
                  ? context.spa.accent
                  : context.spa.muted,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.isMe ? '${entry.name} (you)' : entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.spa.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${entry.rank} · ${entry.wins} '
                '${entry.wins == 1 ? 'win' : 'wins'}',
                style: TextStyle(color: context.spa.muted, fontSize: 11.5),
              ),
            ],
          ),
        ),
        Text(
          '${entry.xp} XP',
          style: TextStyle(
            color: context.spa.accent,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

class _EmptyBoard extends StatelessWidget {
  const _EmptyBoard({required this.title, this.detail, this.onRetry});

  final String title;
  final String? detail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: context.spa.card,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: context.spa.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 31,
            backgroundColor: context.spa.accent.withValues(alpha: 0.14),
            child: Icon(
              Icons.emoji_events_rounded,
              color: context.spa.accent,
              size: 30,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (detail != null) ...[
            const SizedBox(height: 7),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ],
      ),
    ),
  );
}
