import 'dart:async';

import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../effects/feedback.dart';
import '../game/progress.dart';
import '../game/room.dart' show Suit;
import '../services/game_server_service.dart';
import '../services/spa_auth_service.dart';
import '../theme/appearance.dart';
import '../theme/spa_theme.dart';
import '../widgets/progress_pieces.dart';
import 'create_room_screen.dart';
import 'entry_flow_screen.dart';
import 'friends_screen.dart';
import 'join_room_screen.dart';
import 'leaderboard_tab.dart';
import 'match_room_screen.dart';
import 'profile_screen.dart';
import 'quick_match_screen.dart';
import 'tournament_screen.dart';

/// The home screen holds the player's one connection to the game server, and opens
/// the table whenever they have a seat at one.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Null for a guest, who can only play on this phone.
  final GameServerService? _server = SpaAuthService.isSignedIn
      ? GameServerService()
      : null;
  StreamSubscription<String>? _closures;
  int _selectedIndex = 0;
  bool _isTableOpen = false;
  bool _isTournamentOpen = false;

  @override
  void initState() {
    super.initState();
    final server = _server;
    if (server == null) return;
    server.room.addListener(_openTable);
    server.tournament.addListener(_openTournament);
    // The table screen says so itself while it is open.
    _closures = server.closures.listen((reason) {
      if (!_isTableOpen && !_isTournamentOpen) _say(reason);
    });
    unawaited(server.resume());
  }

  @override
  void dispose() {
    unawaited(_closures?.cancel());
    _server?.dispose();
    super.dispose();
  }

  Future<void> _openTable() async {
    final server = _server!;
    if (_isTableOpen || server.room.value == null) return;
    _isTableOpen = true;
    await _open(MatchRoomScreen(session: server));
    _isTableOpen = false;
    if (mounted) unawaited(_openTournament());
  }

  /// A tournament's matches open on top of it, so it never opens over a table.
  Future<void> _openTournament() async {
    final server = _server!;
    if (_isTournamentOpen || _isTableOpen || server.tournament.value == null) {
      return;
    }
    _isTournamentOpen = true;
    await _open(TournamentScreen(server: server));
    _isTournamentOpen = false;
  }

  Future<void> _open(Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _say(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  /// Playing with friends needs an account, so guests are offered one.
  Future<void> _openOnline(Widget Function(GameServerService server) screen) {
    final server = _server;
    return server == null ? _offerSignIn() : _open(screen(server));
  }

  Future<void> _offerSignIn() async {
    final wantsTo = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Play with friends'),
        content: const Text(
          'Tables with other people need an account. Signing in also keeps your '
          'wins and XP.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign in'),
          ),
        ],
      ),
    );
    if (wantsTo == true && mounted) AppEntryGate.openSignIn(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.spa.page,
      body: switch (_selectedIndex) {
        0 => _HomeTab(
          server: _server,
          onOpenProfile: () => _open(ProfileScreen(server: _server)),
          onOpenHowToPlay: () => setState(() => _selectedIndex = 2),
          onOpenFriends: () =>
              _openOnline((server) => FriendsScreen(server: server)),
          onQuickMatch: () => _open(QuickMatchScreen(server: _server)),
          onCreate: () =>
              _openOnline((server) => CreateRoomScreen(server: server)),
          onJoin: () => _openOnline((server) => JoinRoomScreen(server: server)),
          onSignIn: () => AppEntryGate.openSignIn(context),
        ),
        1 => LeaderboardTab(server: _server),
        _ => const _HowToPlayTab(),
      },
      bottomNavigationBar: _SpaBottomNavigationBar(
        selectedIndex: _selectedIndex,
        onSelected: (index) => setState(() => _selectedIndex = index),
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({
    required this.server,
    required this.onOpenProfile,
    required this.onOpenHowToPlay,
    required this.onOpenFriends,
    required this.onQuickMatch,
    required this.onCreate,
    required this.onJoin,
    required this.onSignIn,
  });

  final GameServerService? server;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenHowToPlay;
  final VoidCallback onOpenFriends;
  final VoidCallback onQuickMatch;
  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      server?.profile,
      server?.isConnected,
      server?.friends,
      SpaFeedback.isOn,
    ]),
    builder: (context, _) => SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 650;
          final cardWidth = constraints.maxWidth < 350 ? 60.0 : 72.0;
          final profile = server?.profile.value;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              13,
              compact ? 6 : 12,
              13,
              compact ? 8 : 14,
            ),
            child: Column(
              children: [
                _PlayerHeader(
                  profile: profile,
                  isGuest: server == null,
                  isConnected: server?.isConnected.value ?? false,
                  onOpenProfile: onOpenProfile,
                  onOpenHowToPlay: onOpenHowToPlay,
                  onOpenFriends: onOpenFriends,
                  requests: server?.friends.value?.incoming.length ?? 0,
                ),
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _LobbyArtwork(cardWidth: cardWidth),
                    ),
                  ),
                ),
                if (server == null)
                  _HomeNote(
                    onTap: onSignIn,
                    child: Text.rich(
                      TextSpan(
                        text: 'Playing as a guest. ',
                        children: [
                          TextSpan(
                            text: 'Sign in',
                            style: TextStyle(
                              color: context.spa.accent,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const TextSpan(
                            text: ' to play with friends and keep your wins.',
                          ),
                        ],
                      ),
                      style: TextStyle(color: context.spa.muted, fontSize: 12),
                    ),
                  )
                else if (profile != null)
                  _GoalCard(profile: profile, onTap: onOpenProfile),
                const SizedBox(height: 9),
                _QuickMatchCard(onTap: onQuickMatch),
                const SizedBox(height: 9),
                SizedBox(
                  height: compact ? 102 : 110,
                  child: Row(
                    children: [
                      Expanded(
                        child: _LobbyActionCard(
                          icon: Icons.tune_rounded,
                          title: 'Create Table',
                          subtitle: 'Set rules, invite friends',
                          buttonLabel: 'Create',
                          onTap: onCreate,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: _LobbyActionCard(
                          icon: Icons.key_rounded,
                          title: 'Join Table',
                          subtitle: 'Enter a room code',
                          buttonLabel: 'Join',
                          onTap: onJoin,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _HomeNote extends StatelessWidget {
  const _HomeNote({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.spa.panel,
    borderRadius: BorderRadius.circular(15),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: context.spa.line),
        ),
        child: child,
      ),
    ),
  );
}

/// Rank, and the one thing worth trying next.
class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.profile, required this.onTap});

  final PlayerProfile profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final goal = profile.nextGoal;
    return _HomeNote(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  profile.rank,
                  style: TextStyle(
                    color: context.spa.accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (profile.streak > 1)
                Text(
                  '${profile.streak} wins in a row',
                  style: TextStyle(
                    color: context.spa.positive,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          RankMeter(profile),
          if (goal != null) ...[
            const SizedBox(height: 5),
            Text.rich(
              TextSpan(
                text: 'Next goal: ',
                style: const TextStyle(fontWeight: FontWeight.w800),
                children: [
                  TextSpan(
                    text: goal.goal > 1
                        ? '${goal.description} (${goal.progress}/${goal.goal})'
                        : goal.description,
                    style: const TextStyle(fontWeight: FontWeight.w400),
                  ),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.spa.text,
                fontSize: 11.5,
                height: 1.25,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HowToPlayTab extends StatelessWidget {
  const _HowToPlayTab();

  static const _rules = [
    (
      'Get your hand',
      'The dealer shuffles, the next player cuts, and everyone gets 3 cards, then 2 '
          'more. If a hand is all one suit, or has nothing above a 10, everyone is '
          'dealt again.',
    ),
    (
      'Play anticlockwise',
      'Follow the suit that was led whenever you can. If you cannot, play any card, '
          'but it cannot win.',
    ),
    (
      'Win the trick',
      'There are no trumps. The highest card in the suit led wins, and the winner '
          'leads next.',
    ),
    (
      'Score on the last trick',
      'Win trick 5 with a 6 for 3 points, a 7 for 2, or an 8 or higher for 1. So '
          'keep a low card, and find a way to win with it.',
    ),
    (
      'Build a chain',
      'Win trick 4 and trick 5, both with a 6 or 7, and both cards count: 7 then 7 '
          'is 4 points, 7 and 6 is 5, and 6 then 6 is 6.',
    ),
    (
      'Reach the target',
      'The first player or team to the target wins the match. The winner of each '
          'round deals the next one.',
    ),
    (
      'Play as a team (2v2)',
      'You and your partner play at two tables from the same deck. When both are '
          'done, your points are added together.',
    ),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 28),
      children: [
        Text('How to Play', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 5),
        Text(
          'Five cards, five tricks. Only the last trick scores.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        for (final (index, (title, detail)) in _rules.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _RuleCard(
              number: '0${index + 1}',
              title: title,
              detail: detail,
            ),
          ),
      ],
    ),
  );
}

class _PlayerHeader extends StatelessWidget {
  const _PlayerHeader({
    required this.profile,
    required this.isGuest,
    required this.isConnected,
    required this.onOpenProfile,
    required this.onOpenHowToPlay,
    required this.onOpenFriends,
    required this.requests,
  });

  final PlayerProfile? profile;
  final bool isGuest;
  final bool isConnected;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenHowToPlay;
  final VoidCallback onOpenFriends;

  /// Friend requests waiting for an answer.
  final int requests;

  @override
  Widget build(BuildContext context) {
    final name = SpaAuthService.playerName;
    final wins = profile?.matchesWon;
    final isSoundOn = SpaFeedback.isOn.value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 43,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpenProfile,
              borderRadius: BorderRadius.circular(24),
              child: Row(
                children: [
                  _Avatar(name: name, isOnline: isConnected),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.spa.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                isGuest
                                    ? 'Playing on this phone'
                                    : isConnected
                                    ? 'Online'
                                    : 'Connecting…',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: context.spa.muted,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (wins != null) ...[
                              const SizedBox(width: 6),
                              _WinsBadge(wins),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          Badge(
            isLabelVisible: requests > 0,
            label: Text('$requests'),
            backgroundColor: TableColors.danger,
            textColor: Colors.white,
            child: _HeaderButton(
              icon: Icons.group_rounded,
              label: requests > 0 ? 'Friends, $requests new' : 'Friends',
              onTap: onOpenFriends,
            ),
          ),
          const SizedBox(width: 5),
          _HeaderButton(
            icon: isSoundOn
                ? Icons.volume_up_rounded
                : Icons.volume_off_rounded,
            label: isSoundOn ? 'Mute sound' : 'Turn sound on',
            onTap: SpaFeedback.toggle,
          ),
          const SizedBox(width: 5),
          _HeaderButton(
            icon: isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            label: isDark ? 'Use light mode' : 'Use dark mode',
            onTap: () => SpaAppearance.toggle(context),
          ),
          const SizedBox(width: 5),
          _HeaderButton(
            label: 'How to play',
            onTap: onOpenHowToPlay,
            child: Text(
              '?',
              style: TextStyle(
                color: context.spa.accent,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.isOnline});

  final String name;
  final bool isOnline;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        width: 35,
        height: 35,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: SpaColors.forest,
          border: Border.all(color: TableColors.gold, width: 1.2),
        ),
        child: Text(
          name.characters.first.toUpperCase(),
          style: const TextStyle(
            color: TableColors.gold,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      Positioned(
        right: -1,
        bottom: 0,
        child: Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: isOnline ? SpaColors.leaf : const Color(0xFF7A8A82),
            shape: BoxShape.circle,
            border: Border.all(color: context.spa.page, width: 1.5),
          ),
        ),
      ),
    ],
  );
}

class _WinsBadge extends StatelessWidget {
  const _WinsBadge(this.wins);

  final int wins;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: context.spa.accent.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: context.spa.accent.withValues(alpha: 0.6)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.emoji_events_rounded, size: 9, color: context.spa.accent),
        const SizedBox(width: 2),
        Text(
          wins == 1 ? '1 WIN' : '$wins WINS',
          style: TextStyle(
            color: context.spa.accent,
            fontSize: 8.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    this.icon,
    required this.label,
    required this.onTap,
    this.child,
  });

  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 31,
          height: 31,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: context.spa.option.withValues(alpha: 0.5),
            border: Border.all(
              color: context.spa.accent.withValues(alpha: 0.52),
            ),
          ),
          child: child ?? Icon(icon, color: context.spa.accent, size: 16),
        ),
      ),
    );
  }
}

class _LobbyArtwork extends StatelessWidget {
  const _LobbyArtwork({required this.cardWidth});

  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final fanWidth = cardWidth * 3.2;
    final cardHeight = cardWidth * 1.43;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'SPA',
          style: TextStyle(
            color: context.spa.accent,
            fontSize: 31,
            fontWeight: FontWeight.w900,
            height: 1,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'GHANA MULTIPLAYER CARDS',
          style: TextStyle(
            color: context.spa.accent,
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 9),
        SizedBox(
          width: fanWidth,
          height: cardHeight + 13,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: cardWidth * 0.16,
                top: cardWidth * 0.24,
                child: Transform.rotate(
                  angle: -0.18,
                  child: _PlayingCardFace(
                    width: cardWidth,
                    height: cardHeight,
                    rank: '6',
                    suit: Suit.spades,
                  ),
                ),
              ),
              Positioned(
                right: cardWidth * 0.15,
                top: cardWidth * 0.22,
                child: Transform.rotate(
                  angle: 0.18,
                  child: _PlayingCardFace(
                    width: cardWidth,
                    height: cardHeight,
                    rank: 'A',
                    suit: Suit.spades,
                  ),
                ),
              ),
              Positioned(
                left: cardWidth * 1.08,
                top: 0,
                child: _PlayingCardFace(
                  width: cardWidth,
                  height: cardHeight,
                  rank: '7',
                  suit: Suit.hearts,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlayingCardFace extends StatelessWidget {
  const _PlayingCardFace({
    required this.width,
    required this.height,
    required this.rank,
    required this.suit,
  });

  final double width;
  final double height;
  final String rank;
  final Suit suit;

  @override
  Widget build(BuildContext context) {
    final ink = suit.isRed ? const Color(0xFFB8242E) : const Color(0xFF142820);
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFEF8),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: const Color(0xFFE9E2CD), width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 13,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  rank,
                  style: TextStyle(
                    color: ink,
                    fontSize: width * 0.22,
                    fontWeight: FontWeight.w900,
                    height: 0.95,
                  ),
                ),
                SuitSign(suit, size: width * 0.17, color: ink),
              ],
            ),
          ),
          Center(
            child: SuitSign(suit, size: width * 0.42, color: ink),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: RotatedBox(
              quarterTurns: 2,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    rank,
                    style: TextStyle(
                      color: ink,
                      fontSize: width * 0.17,
                      fontWeight: FontWeight.w900,
                      height: 0.95,
                    ),
                  ),
                  SuitSign(suit, size: width * 0.13, color: ink),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickMatchCard extends StatelessWidget {
  const _QuickMatchCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: TableColors.gold,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: SizedBox(
          height: 96,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 8, 13, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Quick Match',
                              style: TextStyle(
                                color: TableColors.green,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Play the AI right away',
                              style: TextStyle(
                                color: TableColors.green.withValues(
                                  alpha: 0.82,
                                ),
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 25,
                        height: 25,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: TableColors.green.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: TableColors.green,
                          size: 16,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                SizedBox(
                  height: 28,
                  child: FilledButton(
                    onPressed: onTap,
                    style: FilledButton.styleFrom(
                      backgroundColor: TableColors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 0),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Play Now'),
                        SizedBox(width: 5),
                        Icon(Icons.arrow_forward_rounded, size: 14),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LobbyActionCard extends StatelessWidget {
  const _LobbyActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.spa.card,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 9, 9, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: context.spa.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: context.spa.accent.withValues(alpha: 0.12),
                      border: Border.all(
                        color: context.spa.accent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Icon(icon, color: context.spa.accent, size: 13),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: context.spa.muted,
                    size: 10,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.spa.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.spa.muted,
                  fontSize: 10,
                  height: 1,
                ),
              ),
              const Spacer(),
              Container(
                width: double.infinity,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: TableColors.gold,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  buttonLabel,
                  style: const TextStyle(
                    color: TableColors.green,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpaBottomNavigationBar extends StatelessWidget {
  const _SpaBottomNavigationBar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.home_rounded, 'Lobby'),
      (Icons.emoji_events_outlined, 'Leaderboard'),
      (Icons.style_outlined, 'How to Play'),
    ];

    return SafeArea(
      top: false,
      child: Container(
        height: 52,
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 7),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        decoration: BoxDecoration(
          color: context.spa.row,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: context.spa.accent.withValues(alpha: 0.37)),
        ),
        child: Row(
          children: List.generate(items.length, (index) {
            final selected = index == selectedIndex;
            final (icon, label) = items[index];
            final color = selected ? context.spa.accent : context.spa.muted;
            return Expanded(
              child: InkWell(
                onTap: () => onSelected(index),
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: color, size: 17),
                    const SizedBox(height: 1),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontSize: 9,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.number,
    required this.title,
    required this.detail,
  });

  final String number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: context.spa.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.spa.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.spa.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              number,
              style: TextStyle(
                color: context.spa.accent,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: context.spa.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: TextStyle(
                    color: context.spa.muted,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
