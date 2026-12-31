import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../effects/feedback.dart';
import '../game/game_clock.dart';
import '../game/room.dart';
import '../game/table_view.dart';
import '../theme/spa_theme.dart';

/// Sends a move, and tells the player if it was refused.
typedef Act = Future<void> Function(Future<void> Function() move);

/// Springs a little past its goal, like something put down with a snap.
const Curve popCurve = Cubic(0.2, 1.6, 0.4, 1);

/// Rebuilds whenever the whole seconds left until [endsAt] change. The builder
/// gets null when nothing is due.
class Countdown extends StatefulWidget {
  const Countdown({
    required this.endsAt,
    required this.builder,
    this.onSecond,
    super.key,
  });

  /// A moment on the server's clock.
  final int? endsAt;
  final Widget Function(BuildContext context, int? seconds) builder;
  final ValueChanged<int>? onSecond;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late int? _seconds = _read();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void didUpdateWidget(Countdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endsAt == widget.endsAt) return;
    _seconds = _read();
    _run();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int? _read() {
    final endsAt = widget.endsAt;
    return endsAt == null
        ? null
        : math.max(0, GameClock.secondsUntil(endsAt).ceil());
  }

  void _run() {
    _timer?.cancel();
    if (widget.endsAt == null) return;
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final seconds = _read();
      if (seconds == _seconds) return;
      setState(() => _seconds = seconds);
      if (seconds != null) widget.onSecond?.call(seconds);
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _seconds);
}

/// The wooden table. It heats up for the trick that scores.
class WoodTable extends StatelessWidget {
  const WoodTable({required this.child, this.isHot = false, super.key});

  final Widget child;
  final bool isHot;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: isHot ? 1 : 0),
    duration: const Duration(milliseconds: 500),
    builder: (context, heat, child) =>
        CustomPaint(painter: _WoodPainter(heat), child: child),
    child: Padding(padding: const EdgeInsets.all(11), child: child),
  );
}

class _WoodPainter extends CustomPainter {
  const _WoodPainter(this.heat);

  final double heat;

  static const _planks = [
    Color(0xFF754629),
    Color(0xFF63391F),
    Color(0xFF80502E),
    Color(0xFF60371F),
    Color(0xFF78482A),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final outline = RRect.fromRectAndRadius(bounds, const Radius.circular(18));
    canvas
      ..drawRRect(
        outline.shift(Offset(0, 8 * (1 - heat))),
        Paint()
          ..color = Color.lerp(
            const Color(0x6600170F),
            const Color(0x66FFB020),
            heat,
          )!
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..save()
      ..clipRRect(outline);
    final height = size.height / _planks.length;
    for (final (index, color) in _planks.indexed) {
      final top = index * height;
      canvas
        ..drawRect(
          Rect.fromLTWH(0, top, size.width, height + 1),
          Paint()..color = color,
        )
        ..drawRect(
          Rect.fromLTWH(0, top + height - 2, size.width, 2),
          Paint()..color = const Color(0xFF2B180F),
        );
    }
    final grain = Paint()..color = const Color(0x12000000);
    for (var x = 46.0; x < size.width; x += 48) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1.5, size.height), grain);
    }
    // The light hangs over the middle, so the corners fall into shadow.
    canvas
      ..drawRect(
        bounds,
        Paint()
          ..shader = ui.Gradient.radial(
            bounds.center,
            size.longestSide * 0.62,
            [
              const Color(0x00000000),
              Color.lerp(
                const Color(0xB0160C07),
                const Color(0xA07A2B06),
                heat,
              )!,
            ],
            const [0.45, 1],
          ),
      )
      ..restore()
      ..drawRRect(
        outline.deflate(1.5),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF301B11),
            const Color(0xFFC98512),
            heat,
          )!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }

  @override
  bool shouldRepaint(_WoodPainter oldDelegate) => oldDelegate.heat != heat;
}

class SeatLabel extends StatelessWidget {
  const SeatLabel({
    required this.player,
    required this.room,
    this.isActive = false,
    this.turnBar,
    super.key,
  });

  final TablePlayer player;
  final Room room;
  final bool isActive;
  final Widget? turnBar;

  @override
  Widget build(BuildContext context) {
    final status = seatStatus(room, player);
    final name = player.id == room.myPlayerId ? 'You' : player.name;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFF4A3010) : const Color(0xE62D1B10),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: isActive ? TableColors.gold : const Color(0xFF96713B),
        ),
        boxShadow: [
          if (isActive)
            const BoxShadow(color: Color(0x70FFC21C), blurRadius: 16),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(3, 3, 9, 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 9,
                  backgroundColor: isActive
                      ? TableColors.gold
                      : const Color(0xFFD9B071),
                  child: Text(
                    player.name.characters.firstOrNull?.toUpperCase() ?? '?',
                    style: const TextStyle(
                      color: Color(0xFF2D1B10),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isActive ? TableColors.gold : Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (status != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    status,
                    style: const TextStyle(
                      color: Color(0xFFFFCF6B),
                      fontSize: 9,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (turnBar != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 3,
              child: turnBar!,
            ),
        ],
      ),
    );
  }
}

/// Runs down once started, without rebuilding anything else at the table.
class TurnBar extends StatefulWidget {
  const TurnBar({required this.endsAt, required this.seconds, super.key});

  final int endsAt;
  final int seconds;

  @override
  State<TurnBar> createState() => _TurnBarState();
}

class _TurnBarState extends State<TurnBar> with SingleTickerProviderStateMixin {
  late final double _share =
      (GameClock.secondsUntil(widget.endsAt) / widget.seconds).clamp(0.0, 1.0);
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: _share,
    duration: Duration(seconds: widget.seconds),
    // The time left is a fact, not decoration, so it runs for everybody.
    animationBehavior: AnimationBehavior.preserve,
  )..animateTo(0, duration: Duration(seconds: widget.seconds) * _share);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: _controller,
    alignment: Alignment.centerLeft,
    child: const ColoredBox(color: TableColors.gold),
  );
}

class SoundButton extends StatelessWidget {
  const SoundButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: SpaFeedback.isOn,
    builder: (context, isOn, _) => IconButton(
      onPressed: SpaFeedback.toggle,
      tooltip: isOn ? 'Mute sound' : 'Turn sound on',
      visualDensity: VisualDensity.compact,
      iconSize: 19,
      color: isOn ? context.spa.accent : context.spa.muted,
      icon: Icon(isOn ? Icons.volume_up_rounded : Icons.volume_off_rounded),
    ),
  );
}

/// A line across the screen for something the player should know.
class MatchNote extends StatelessWidget {
  const MatchNote(this.text, {this.isCalm = false, super.key});

  final String text;
  final bool isCalm;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isCalm ? context.spa.panel : context.spa.highlight,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: isCalm ? context.spa.line : context.spa.accentLine,
        ),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: isCalm ? context.spa.muted : context.spa.accent,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

ButtonStyle matchButtonStyle(BuildContext context, {bool isPrimary = true}) =>
    FilledButton.styleFrom(
      backgroundColor: isPrimary ? TableColors.gold : context.spa.panel,
      foregroundColor: isPrimary ? TableColors.input : context.spa.accent,
      disabledBackgroundColor: isPrimary
          ? TableColors.gold.withValues(alpha: 0.45)
          : context.spa.panel,
      disabledForegroundColor: isPrimary
          ? TableColors.input.withValues(alpha: 0.75)
          : context.spa.muted,
      side: isPrimary ? null : BorderSide(color: context.spa.accentLine),
      minimumSize: const Size.fromHeight(46),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );

/// Every finished trick of the round, for anyone who wants to check it.
Future<void> showPlayedCards(BuildContext context, List<Trick> tricks) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.spa.panel,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 460),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            children: [
              Text(
                'Played cards',
                style: TextStyle(
                  color: context.spa.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (tricks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'No trick has been finished yet.',
                    style: TextStyle(color: context.spa.muted),
                  ),
                ),
              for (final trick in tricks) _TrickRecord(trick),
            ],
          ),
        ),
      ),
    );

class _TrickRecord extends StatelessWidget {
  const _TrickRecord(this.trick);

  final Trick trick;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 9),
    padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
    decoration: BoxDecoration(
      color: context.spa.row,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Trick ${trick.trickNumber} · ${trick.winnerName} won'
          '${trick.points > 0 ? ' · +${trick.points}' : ''}',
          style: TextStyle(
            color: context.spa.accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        for (final play in trick.plays)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    play.playerName,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.spa.muted, fontSize: 13),
                  ),
                ),
                SuitText(
                  play.card.label,
                  style: TextStyle(
                    color: play.card.suit.isRed
                        ? context.spa.negative
                        : context.spa.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
