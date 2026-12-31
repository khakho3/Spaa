import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'effects/feedback.dart';
import 'services/spa_auth_service.dart';
import 'screens/entry_flow_screen.dart';
import 'theme/appearance.dart';
import 'theme/spa_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  if (supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty) {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(
        // The game connection refreshes the session when needed. Skipping the
        // background refresh avoids an uncaught retry loop when the phone is offline.
        autoRefreshToken: false,
        localStorage: SpaSecureAuthStorage(),
      ),
    );
    SpaAuthService.configure(Supabase.instance.client);
  }

  unawaited(SpaFeedback.load());
  // Before the first frame, so that the wrong mode never flashes up.
  await SpaAppearance.load();
  runApp(const SpaApp());
}

class SpaApp extends StatelessWidget {
  const SpaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: SpaAppearance.mode,
      builder: (context, mode, _) => MaterialApp(
        title: 'Spa',
        debugShowCheckedModeBanner: false,
        theme: SpaTheme.light,
        darkTheme: SpaTheme.dark,
        themeMode: mode,
        builder: (context, child) => SystemBars(child: child!),
        home: const AppEntryGate(),
      ),
    );
  }
}
