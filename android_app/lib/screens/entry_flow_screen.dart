import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/spa_auth_service.dart';
import '../theme/spa_theme.dart';
import '../widgets/spa_card_logo.dart';
import '../widgets/card_table_illustration.dart';
import 'auth_screens.dart';
import 'home_screen.dart';

const _onboardingCompleteKey = 'spa_onboarding_complete';

/// The way in: onboarding, then an account, then the home screen. It stays at the
/// bottom of the stack so that signing in or out always lands on the right one.
class AppEntryGate extends StatefulWidget {
  const AppEntryGate({this.hasCompletedOnboarding, super.key});

  /// Null to look it up on this phone.
  final bool? hasCompletedOnboarding;

  /// Leaves whatever is open and lets a guest choose an account.
  static void openSignIn(BuildContext context) =>
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => const AppEntryGate(hasCompletedOnboarding: true),
        ),
        (_) => false,
      );

  @override
  State<AppEntryGate> createState() => _AppEntryGateState();
}

class _AppEntryGateState extends State<AppEntryGate> {
  late bool? _hasCompletedOnboarding = widget.hasCompletedOnboarding;
  String? _userId = SpaAuthService.userId;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    if (_hasCompletedOnboarding == null) _loadOnboardingStatus();
    _authSubscription = SpaAuthService.authStateChanges?.listen((_) {
      // Renewed sessions report here too, and must not close an open match.
      if (!mounted || _userId == SpaAuthService.userId) return;
      setState(() => _userId = SpaAuthService.userId);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      });
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadOnboardingStatus() async {
    try {
      final prefs = SharedPreferencesAsync();
      final complete = await prefs.getBool(_onboardingCompleteKey) ?? false;
      if (mounted) setState(() => _hasCompletedOnboarding = complete);
    } catch (_) {
      if (mounted) setState(() => _hasCompletedOnboarding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (SpaAuthService.isSignedIn) return HomeScreen(key: ValueKey(_userId));

    if (_hasCompletedOnboarding == null) {
      return const Scaffold(
        backgroundColor: SpaColors.deepForest,
        body: Center(child: CircularProgressIndicator(color: SpaColors.gold)),
      );
    }

    return _hasCompletedOnboarding!
        ? const AccountChoiceScreen()
        : const WelcomeScreen();
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  void _start(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const OnboardingScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0B0C10), Color(0xFF111B17), Color(0xFF101116)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 46,
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        const _BrandLockup(),
                        const SizedBox(height: 18),
                        const _WelcomeCardArtwork(),
                        const SizedBox(height: 18),
                        Text(
                          'Welcome to Spa',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontSize: 32,
                                height: 1.1,
                              ),
                        ),
                        const SizedBox(height: 11),
                        Text(
                          'The Ghanaian card game, ready to play with your people.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: const Color(0xFFB0B1B9),
                                fontSize: 14,
                                height: 1.55,
                              ),
                        ),
                        const Spacer(),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _start(context),
                            icon: const Icon(Icons.arrow_forward_rounded),
                            label: const Text('Continue'),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF171821),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 54),
                              shape: const StadiumBorder(),
                              textStyle: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 17),
                        Text(
                          'GHANAIAN SPA • PLAY TOGETHER',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: const Color(0xFF8A8996),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.3,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WelcomeCardArtwork extends StatelessWidget {
  const _WelcomeCardArtwork();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 228,
      width: 260,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 210,
            height: 210,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [
                  Color(0x6642A879),
                  Color(0x33253F34),
                  Color(0x00101512),
                ],
                stops: [0, 0.58, 1],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4AA77B).withValues(alpha: 0.24),
                  blurRadius: 38,
                  spreadRadius: 8,
                ),
              ],
            ),
          ),
          Transform.rotate(
            angle: -0.035,
            child: Container(
              width: 205,
              height: 184,
              decoration: BoxDecoration(
                color: const Color(0xFFFFFEFA),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF42435B).withValues(alpha: 0.16),
                    blurRadius: 28,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(23),
                child: Image.asset(
                  'assets/images/welcome_card_fan.jpeg',
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  int _page = 0;

  static const _slides = [
    _OnboardingData(
      eyebrow: 'A GHANAIAN CLASSIC',
      title: 'A classic worth sharing.',
      description:
          'Gather around for Spa, a Ghanaian game of cards, tricks, and friendly competition.',
    ),
    _OnboardingData(
      eyebrow: 'YOUR PEOPLE',
      title: 'Your table. Your people.',
      description:
          'Create a private room, set the winning score, and invite friends to play.',
    ),
    _OnboardingData(
      eyebrow: 'PLAY TOGETHER',
      title: 'Every phone. One table.',
      description:
          'Bring Android and iPhone players together for the same hand of Spa.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    try {
      final prefs = SharedPreferencesAsync();
      await prefs.setBool(_onboardingCompleteKey, true);
    } catch (_) {
      // Continue to account entry even if the preference store is unavailable.
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => const AppEntryGate(hasCompletedOnboarding: true),
      ),
    );
  }

  void _next() {
    if (_page == _slides.length - 1) {
      _finish();
    } else {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0C10),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
          child: Column(
            children: [
              Row(
                children: [
                  for (var index = 0; index < _slides.length; index++) ...[
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        height: 4,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: index <= _page
                              ? const Color(0xFFE7B85A)
                              : const Color(0xFF35363E),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ],
                  TextButton(
                    onPressed: _finish,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFCFD0D6),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Skip'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '${_page + 1} / ${_slides.length}',
                  style: const TextStyle(
                    color: Color(0xFF81838D),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (value) => setState(() => _page = value),
                  itemBuilder: (context, index) =>
                      _OnboardingPage(data: _slides[index], page: index),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton(
                  onPressed: _next,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: const Color(0xFF17181E),
                    side: const BorderSide(color: Color(0xFF383A43)),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(
                    _page == _slides.length - 1 ? 'Continue' : 'Next',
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

class _OnboardingData {
  const _OnboardingData({
    required this.eyebrow,
    required this.title,
    required this.description,
  });

  final String eyebrow;
  final String title;
  final String description;
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({required this.data, required this.page});

  final _OnboardingData data;
  final int page;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Text(
            data.eyebrow,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFFE7B85A),
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            data.title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontSize: 28,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 9),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              data.description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: const Color(0xFFB0B1B9),
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Expanded(child: CardTableIllustration(page: page)),
        ],
      ),
    );
  }
}

class AccountChoiceScreen extends StatelessWidget {
  const AccountChoiceScreen({super.key});

  void _openGuest(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _BrandLockup(),
                  const SizedBox(height: 32),
                  Container(
                    height: 182,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFEFA),
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.all(Radius.circular(26)),
                      child: Image.asset(
                        'assets/images/ace_and_card_backs.jpeg',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 27),
                  Text(
                    'Let’s get you\nto the table.',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 9),
                  Text(
                    'Sign in to play with friends and keep your wins. Guests can play the AI on this phone.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LoginScreen(),
                      ),
                    ),
                    child: const Text('Log in'),
                  ),
                  const SizedBox(height: 11),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SignUpScreen(),
                      ),
                    ),
                    child: const Text('Create an account'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => _openGuest(context),
                    child: const Text('Continue as guest'),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    SpaAuthService.isConfigured
                        ? 'Use an email you can access to keep your player profile.'
                        : 'Connect the Supabase project to enable accounts. Guests can still play the AI.',
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandLockup extends StatelessWidget {
  const _BrandLockup();

  @override
  Widget build(BuildContext context) {
    const foreground = SpaColors.ink;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SpaCardLogo(size: 43),
        const SizedBox(width: 11),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SPA',
              style: TextStyle(
                color: foreground,
                fontSize: 17,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
              ),
            ),
            Text(
              'GHANAIAN CARD GAME',
              style: TextStyle(
                color: foreground.withValues(alpha: 0.65),
                fontSize: 8,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
