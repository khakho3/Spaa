import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/phone_bridge.dart';
import '../theme/spa_theme.dart';
import 'pieces.dart';

/// Where an invite link leads: the iPhone version, which also runs in any browser.
const _inviteUrl = String.fromEnvironment(
  'SPA_INVITE_URL',
  defaultValue: 'https://ghanaian-spa-card-game.vercel.app',
);

/// The code that lets others in, with the ways to share it.
class CodeCard extends StatelessWidget {
  const CodeCard({
    required this.what,
    required this.code,
    required this.details,
    required this.scale,
    super.key,
  });

  /// "table" or "tournament".
  final String what;
  final String code;

  /// The settings, in one line.
  final String details;
  final double scale;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: code));
    messenger.showSnackBar(
      const SnackBar(content: Text('Code copied. Send it to your friends.')),
    );
  }

  Future<void> _invite(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final text = 'Join my Spa $what. Code: $code\n$_inviteUrl/?room=$code';
    if (await PhoneBridge.share(text)) return;
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(
      const SnackBar(content: Text('Invite copied. Paste it to your friends.')),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(13 * scale),
    decoration: BoxDecoration(
      color: context.spa.panel.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(18 * scale),
      border: Border.all(color: context.spa.accent.withValues(alpha: 0.46)),
    ),
    child: Column(
      children: [
        Text(
          '${what.toUpperCase()} CODE',
          style: TextStyle(
            color: context.spa.accent,
            fontSize: 9.5 * scale,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.1,
          ),
        ),
        SizedBox(height: 7 * scale),
        Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(vertical: 7 * scale),
          decoration: BoxDecoration(
            color: context.spa.well,
            borderRadius: BorderRadius.circular(11 * scale),
            border: Border.all(color: context.spa.line.withValues(alpha: 0.45)),
          ),
          child: Text(
            code.split('').join(' '),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.spa.accent,
              fontSize: 31 * scale,
              fontWeight: FontWeight.w900,
              letterSpacing: 5 * scale,
            ),
          ),
        ),
        SizedBox(height: 9 * scale),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () => _copy(context),
                style: matchButtonStyle(context, isPrimary: false),
                child: const Text('Copy code'),
              ),
            ),
            SizedBox(width: 8 * scale),
            Expanded(
              child: FilledButton(
                onPressed: () => _invite(context),
                style: matchButtonStyle(context),
                child: const Text('Invite friends'),
              ),
            ),
          ],
        ),
        SizedBox(height: 9 * scale),
        Text(
          details,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.spa.muted,
            fontSize: 10.5 * scale,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}
