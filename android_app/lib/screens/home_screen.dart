import 'package:flutter/material.dart';

import '../services/spa_auth_service.dart';
import '../theme/spa_theme.dart';
import 'create_room_screen.dart';
import 'join_room_screen.dart';
import 'quick_match_screen.dart';

const _lobbyGold = Color(0xFFFFC21C);
const _lobbyGreen = Color(0xFF063D31);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  bool _soundEnabled = true;

  void _openProfile() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const _ProfileTab()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _lobbyGreen,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _HomeTab(
            soundEnabled: _soundEnabled,
            onToggleSound: () => setState(() => _soundEnabled = !_soundEnabled),
            onOpenProfile: _openProfile,
            onOpenHowToPlay: () => setState(() => _selectedIndex = 2),
          ),
          const _LeaderboardTab(),
          const _HowToPlayTab(),
        ],
      ),
      bottomNavigationBar: _SpaBottomNavigationBar(
        selectedIndex: _selectedIndex,
        onSelected: (index) => setState(() => _selectedIndex = index),
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({
    required this.soundEnabled,
    required this.onToggleSound,
    required this.onOpenProfile,
    required this.onOpenHowToPlay,
  });

  final bool soundEnabled;
  final VoidCallback onToggleSound;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenHowToPlay;

  void _openCreateRoom(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const CreateRoomScreen()));
  }

  void _openJoinRoom(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const JoinRoomScreen()));
  }

  void _openQuickMatch(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const QuickMatchScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 650;
          final cardWidth = constraints.maxWidth < 350 ? 60.0 : 72.0;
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
                  soundEnabled: soundEnabled,
                  onToggleSound: onToggleSound,
                  onOpenProfile: onOpenProfile,
                  onOpenHowToPlay: onOpenHowToPlay,
                ),
                Expanded(
                  child: Center(child: _LobbyArtwork(cardWidth: cardWidth)),
                ),
                _QuickMatchCard(onTap: () => _openQuickMatch(context)),
                const SizedBox(height: 9),
                SizedBox(
                  height: compact ? 96 : 108,
                  child: Row(
                    children: [
                      Expanded(
                        child: _LobbyActionCard(
                          icon: Icons.tune_rounded,
                          title: 'Create Table',
                          subtitle: 'Set rules, 10/12 pts\n& invite friends',
                          buttonLabel: 'Create',
                          onTap: () => _openCreateRoom(context),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: _LobbyActionCard(
                          icon: Icons.key_rounded,
                          title: 'Join Table',
                          subtitle: 'Enter a room code',
                          buttonLabel: 'Join',
                          onTap: () => _openJoinRoom(context),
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
    );
  }
}

class _LeaderboardTab extends StatelessWidget {
  const _LeaderboardTab();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Leaderboard',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 5),
            Text(
              'See who is leading at the Spa table.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            Expanded(
              child: Center(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(26),
                  decoration: BoxDecoration(
                    color: SpaColors.forest,
                    borderRadius: BorderRadius.circular(25),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          color: _lobbyGold.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.emoji_events_rounded,
                          color: _lobbyGold,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No standings yet',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 7),
                      Text(
                        'Play a match and your results will be ready to climb the leaderboard.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HowToPlayTab extends StatelessWidget {
  const _HowToPlayTab();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How to Play',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 5),
            Text(
              'A quick guide before you join the table.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            const _RuleCard(
              number: '01',
              title: 'Get your hand',
              detail:
                  'The dealer shuffles and deals 3 cards, then 2 more to each player.',
            ),
            const SizedBox(height: 10),
            const _RuleCard(
              number: '02',
              title: 'Play anticlockwise',
              detail:
                  'Take turns around the table. Follow the suit that was led whenever you can.',
            ),
            const SizedBox(height: 10),
            const _RuleCard(
              number: '03',
              title: 'Win the trick',
              detail:
                  'There are no trumps. The highest card in the suit led wins the trick.',
            ),
            const SizedBox(height: 10),
            const _RuleCard(
              number: '04',
              title: 'Score on the last trick',
              detail:
                  'Trick 5 scores: a 6 earns 3 points, a 7 earns 2, and an 8 or higher earns 1.',
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab();

  Future<void> _signOut(BuildContext context) async {
    try {
      await SpaAuthService.instance.signOut();
    } on SpaAuthException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = SpaAuthService.isSignedIn;
    final name =
        SpaAuthService.displayName ??
        (signedIn ? 'Spa player' : 'Guest player');
    final email = SpaAuthService.email;
    final initial = name.trim().isEmpty ? 'S' : name.trim()[0].toUpperCase();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Profile', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              'Your player account.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: SpaColors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: SpaColors.line),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: SpaColors.forest,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: SpaColors.gold,
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(name, style: Theme.of(context).textTheme.titleLarge),
                  if (email != null) ...[
                    const SizedBox(height: 4),
                    Text(email, style: Theme.of(context).textTheme.bodyMedium),
                  ],
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: (signedIn ? SpaColors.leaf : SpaColors.gold)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      signedIn ? 'ACCOUNT CONNECTED' : 'GUEST MODE',
                      style: TextStyle(
                        color: signedIn ? SpaColors.leaf : SpaColors.gold,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (signedIn)
              OutlinedButton.icon(
                onPressed: () => _signOut(context),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Sign out'),
              )
            else
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: SpaColors.raisedSurface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  'Sign in or create an account to save your player profile.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerHeader extends StatelessWidget {
  const _PlayerHeader({
    required this.soundEnabled,
    required this.onToggleSound,
    required this.onOpenProfile,
    required this.onOpenHowToPlay,
  });

  final bool soundEnabled;
  final VoidCallback onToggleSound;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenHowToPlay;

  @override
  Widget build(BuildContext context) {
    final metadataName = SpaAuthService.displayName?.trim();
    final emailName = SpaAuthService.email?.split('@').first;
    final name = metadataName?.isNotEmpty == true
        ? metadataName!
        : (emailName?.isNotEmpty == true ? emailName! : 'Spa Player');

    return SizedBox(
      height: 43,
      child: Row(
        children: [
          InkWell(
            onTap: onOpenProfile,
            borderRadius: BorderRadius.circular(24),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 35,
                  height: 35,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: SpaColors.forest,
                    border: Border.all(color: _lobbyGold, width: 1.2),
                  ),
                  child: Text(
                    name.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      color: _lobbyGold,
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
                      color: SpaColors.leaf,
                      shape: BoxShape.circle,
                      border: Border.all(color: _lobbyGreen, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _lobbyGold.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _lobbyGold.withValues(alpha: 0.6),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.emoji_events_rounded,
                            size: 9,
                            color: _lobbyGold,
                          ),
                          SizedBox(width: 2),
                          Text(
                            '0 WINS',
                            style: TextStyle(
                              color: _lobbyGold,
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text(
                  'ACCRA TABLE • READY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFF9AC7B5),
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _HeaderButton(
            icon: soundEnabled
                ? Icons.volume_up_rounded
                : Icons.volume_off_rounded,
            label: soundEnabled ? 'Mute sound' : 'Turn sound on',
            onTap: onToggleSound,
          ),
          const SizedBox(width: 5),
          _HeaderButton(
            label: 'How to play',
            onTap: onOpenHowToPlay,
            child: const Text(
              '?',
              style: TextStyle(
                color: _lobbyGold,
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
            color: Colors.white.withValues(alpha: 0.035),
            border: Border.all(color: _lobbyGold.withValues(alpha: 0.52)),
          ),
          child: child ?? Icon(icon, color: _lobbyGold, size: 16),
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
        const Text(
          'SPA',
          style: TextStyle(
            color: _lobbyGold,
            fontSize: 31,
            fontWeight: FontWeight.w900,
            height: 1,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'GHANA MULTIPLAYER CARDS',
          style: TextStyle(
            color: _lobbyGold,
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
                    suit: '\u2660',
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
                    suit: '\u2660',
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
                  suit: '\u2665',
                  red: true,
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
    this.red = false,
  });

  final double width;
  final double height;
  final String rank;
  final String suit;
  final bool red;

  @override
  Widget build(BuildContext context) {
    final ink = red ? const Color(0xFFB8242E) : const Color(0xFF142820);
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
                Text(
                  suit,
                  style: TextStyle(
                    color: ink,
                    fontSize: width * 0.18,
                    height: 0.95,
                  ),
                ),
              ],
            ),
          ),
          Center(
            child: Text(
              suit,
              style: TextStyle(color: ink, fontSize: width * 0.43, height: 1),
            ),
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
                  Text(
                    suit,
                    style: TextStyle(
                      color: ink,
                      fontSize: width * 0.14,
                      height: 0.95,
                    ),
                  ),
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
      color: _lobbyGold,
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
                                color: _lobbyGreen,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Jump into a live online table',
                              style: TextStyle(
                                color: _lobbyGreen.withValues(alpha: 0.82),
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
                          color: _lobbyGreen.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: _lobbyGreen,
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
                      backgroundColor: _lobbyGreen,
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
    required this.onTap,
    this.buttonLabel,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? buttonLabel;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: SpaColors.forest,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 9, 9, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: const Color(0xFF1E624A)),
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
                      color: _lobbyGold.withValues(alpha: 0.12),
                      border: Border.all(
                        color: _lobbyGold.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Icon(icon, color: _lobbyGold, size: 13),
                  ),
                  const Spacer(),
                  Icon(
                    buttonLabel == null
                        ? Icons.arrow_forward_ios_rounded
                        : Icons.circle,
                    color: const Color(0xFF8AB9A3),
                    size: buttonLabel == null ? 10 : 5,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
              if (buttonLabel == null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFA9C9BC),
                    fontSize: 9,
                    height: 1.15,
                  ),
                ),
              ] else ...[
                const Spacer(),
                Container(
                  width: double.infinity,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _lobbyGold,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    buttonLabel!,
                    style: const TextStyle(
                      color: _lobbyGreen,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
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
          color: const Color(0xFF052F27),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: _lobbyGold.withValues(alpha: 0.37)),
        ),
        child: Row(
          children: List.generate(items.length, (index) {
            final selected = index == selectedIndex;
            final (icon, label) = items[index];
            final color = selected ? _lobbyGold : const Color(0xFF89B5A4);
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
        color: SpaColors.forest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _lobbyGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              number,
              style: const TextStyle(
                color: _lobbyGold,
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
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: const TextStyle(
                    color: Color(0xFFA9C9BC),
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
