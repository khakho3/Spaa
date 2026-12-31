import 'package:flutter/material.dart';

import '../game/social.dart';
import '../services/game_session.dart';
import '../theme/spa_theme.dart';

/// Sends a friend request to people this player is with, without needing a code.
class AddTablemates extends StatelessWidget {
  const AddTablemates({
    required this.session,
    required this.people,
    required this.myId,
    required this.isBusy,
    required this.act,
    super.key,
  });

  final GameSession session;

  /// Ids and names.
  final List<(String, String)> people;
  final String myId;
  final bool isBusy;
  final Future<void> Function(Future<void> Function() move) act;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Friends?>(
    valueListenable: session.friends,
    builder: (context, friends, _) {
      if (friends == null) return const SizedBox.shrink();
      final others = [
        for (final (id, name) in people)
          if (id != myId && !id.startsWith('ai:') && !friends.knows(id))
            (id, name),
      ];
      if (others.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          Text(
            'ADD AS A FRIEND',
            style: TextStyle(
              color: context.spa.muted,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 7,
            children: [
              for (final (id, name) in others)
                ActionChip(
                  onPressed: isBusy
                      ? null
                      : () => act(() => session.addFriend(id)),
                  avatar: Icon(
                    friends.hasAsked(id)
                        ? Icons.check_rounded
                        : Icons.person_add_alt_1_rounded,
                    size: 16,
                    color: context.spa.accent,
                  ),
                  label: Text(friends.hasAsked(id) ? 'Accept $name' : name),
                  labelStyle: TextStyle(
                    color: context.spa.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                  backgroundColor: context.spa.panel,
                  side: BorderSide(color: context.spa.accentLine),
                  shape: const StadiumBorder(),
                ),
            ],
          ),
        ],
      );
    },
  );
}
