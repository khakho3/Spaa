import 'package:flutter/material.dart';

import '../game/progress.dart';
import '../services/game_server_service.dart';
import '../services/spa_auth_service.dart';
import '../theme/appearance.dart';
import '../theme/spa_theme.dart';
import '../widgets/progress_pieces.dart';
import 'entry_flow_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({required this.server, super.key});

  /// Null for a guest.
  final GameServerService? server;

  /// The entry gate underneath notices, and shows the sign-in choices.
  Future<void> _signOut(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    server?.forgetTable();
    server?.forgetTournament();
    try {
      await SpaAuthService.instance.signOut();
    } on SpaAuthException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final server = this.server;
    return Scaffold(
      backgroundColor: context.spa.page,
      appBar: AppBar(
        backgroundColor: context.spa.page,
        title: const Text('Profile'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (server == null) ...[
              const _PlayerCard(profile: null),
              const SizedBox(height: 16),
              Text(
                'Sign in or create an account to play with friends, earn XP, and '
                'keep your wins.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => AppEntryGate.openSignIn(context),
                child: const Text('Sign in'),
              ),
              const _AppearanceChoice(),
            ] else ...[
              ValueListenableBuilder(
                valueListenable: server.profile,
                builder: (context, profile, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PlayerCard(profile: profile),
                    if (profile != null) ..._record(profile),
                  ],
                ),
              ),
              const _AppearanceChoice(),
              const SizedBox(height: 22),
              OutlinedButton.icon(
                onPressed: () => _signOut(context),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Sign out'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _record(PlayerProfile profile) {
    final earned = profile.achievements.where((goal) => goal.isEarned).length;
    return [
      const _SectionTitle('YOUR RECORD'),
      GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.75,
        children: [
          _Stat(
            'Matches won',
            '${profile.matchesWon}/${profile.matchesPlayed}',
          ),
          _Stat('Best streak', '${profile.bestStreak}'),
          _Stat('Points', '${profile.points}'),
          _Stat('Dry 6 wins', '${profile.dry6}'),
          _Stat('Dry 7 wins', '${profile.dry7}'),
          _Stat('Chains', '${profile.chains}'),
        ],
      ),
      _SectionTitle('ACHIEVEMENTS · $earned/${profile.achievements.length}'),
      for (final achievement in profile.achievements)
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: AchievementRow(achievement),
        ),
    ];
  }
}

class _AppearanceChoice extends StatelessWidget {
  const _AppearanceChoice();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _SectionTitle('APPEARANCE'),
      ValueListenableBuilder(
        valueListenable: SpaAppearance.mode,
        builder: (context, mode, _) => SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Phone')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
          ],
          selected: {mode},
          onSelectionChanged: (choice) => SpaAppearance.choose(choice.first),
        ),
      ),
      const SizedBox(height: 7),
      Text(
        '“Phone” follows the light or dark setting of your phone.',
        style: TextStyle(color: context.spa.muted, fontSize: 11.5),
      ),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 9),
    child: Text(
      text,
      style: TextStyle(
        color: context.spa.muted,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
      ),
    ),
  );
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({required this.profile});

  final PlayerProfile? profile;

  @override
  Widget build(BuildContext context) {
    final profile = this.profile;
    final name = SpaAuthService.playerName;
    final email = SpaAuthService.email;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.spa.panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.spa.line),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: SpaColors.forest,
            child: Text(
              name.characters.first.toUpperCase(),
              style: const TextStyle(
                color: TableColors.gold,
                fontSize: 27,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(name, style: Theme.of(context).textTheme.titleLarge),
          if (email != null) ...[
            const SizedBox(height: 3),
            Text(email, style: Theme.of(context).textTheme.bodyMedium),
          ],
          if (profile != null) ...[
            const SizedBox(height: 14),
            Text(
              '${profile.rank} · ${profile.xp} XP',
              style: TextStyle(
                color: context.spa.accent,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 9),
            RankMeter(profile),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.spa.panel,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: context.spa.line),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          style: TextStyle(
            color: context.spa.text,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(color: context.spa.muted, fontSize: 10.5)),
      ],
    ),
  );
}
