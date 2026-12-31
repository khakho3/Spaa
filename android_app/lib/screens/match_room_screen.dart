import 'dart:async';

import 'package:flutter/material.dart';

import '../effects/effects_layer.dart';
import '../game/progress.dart';
import '../game/room.dart';
import '../match/lobby.dart';
import '../match/match_view.dart';
import '../services/game_session.dart';
import '../services/phone_bridge.dart';
import '../theme/spa_theme.dart';
import '../widgets/room_close_confirmation.dart';

/// One table, from its lobby to the end of its last match.
class MatchRoomScreen extends StatefulWidget {
  const MatchRoomScreen({required this.session, super.key});

  /// Must already be at a table.
  final GameSession session;

  @override
  State<MatchRoomScreen> createState() => _MatchRoomScreenState();
}

class _MatchRoomScreenState extends State<MatchRoomScreen> {
  /// The last known table. It stays on show while the screen slides away.
  late Room _room = widget.session.room.value!;
  late final StreamSubscription<String> _closures;
  late final Listenable _changes = Listenable.merge([
    widget.session.room,
    widget.session.isConnected,
    widget.session.progress,
  ]);
  bool _isBusy = false;

  bool get _isLobby => _room.phase == RoomPhase.waiting;

  @override
  void initState() {
    super.initState();
    _changes.addListener(_followSession);
    _closures = widget.session.closures.listen(_exit);
    // A phone that falls asleep drops off the table.
    unawaited(PhoneBridge.keepAwake(true));
  }

  @override
  void dispose() {
    _changes.removeListener(_followSession);
    unawaited(_closures.cancel());
    unawaited(PhoneBridge.keepAwake(false));
    super.dispose();
  }

  void _followSession() =>
      setState(() => _room = widget.session.room.value ?? _room);

  Future<void> _act(Future<void> Function() move) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await move();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// Back from a lobby to where the table was chosen; from a tournament match, to
  /// the tournament; from any other match, to the home screen.
  void _exit([String? reason, bool leavesTournament = false]) {
    // The tournament underneath may have closed this screen already.
    if (!mounted || !(ModalRoute.of(context)?.isActive ?? false)) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (_isLobby || (_room.tournament != null && !leavesTournament)) {
      // An open dialog sits on top and has to go first.
      final here = ModalRoute.of(context);
      navigator
        ..popUntil((route) => route == here)
        ..pop();
    } else {
      navigator.popUntil((route) => route.isFirst);
    }
    if (reason != null) {
      messenger.showSnackBar(SnackBar(content: Text(reason)));
    }
  }

  Future<void> _leave() async {
    if (_isBusy) return;
    final (title, message) = switch (_room) {
      Room(phase: RoomPhase.matchOver) => (null, ''),
      Room(phase: RoomPhase.waiting, isHost: true) => (
        'Close room?',
        'Closing the room clears this table code and returns you to setup.',
      ),
      Room(phase: RoomPhase.waiting) => (
        'Leave table?',
        'Leaving removes you from this seat and returns you to the join page.',
      ),
      Room(isLocal: true) => (
        'Leave the match?',
        'This match is only on your phone, so it cannot be picked up again.',
      ),
      Room(isAiMatch: true) => (
        'Leave the match?',
        'The match counts as a loss.',
      ),
      Room(tournament: _?) => (
        'Leave the tournament?',
        'The AI plays for you from now on. You can come back with the '
            'tournament code.',
      ),
      _ => (
        'Leave the match?',
        'The AI takes over your seat and the match counts as a loss. While the '
            'others are still playing, you can come back with the room code.',
      ),
    };
    if (title != null) {
      final isSure = await showRoomCloseConfirmation(
        context,
        title: title,
        message: message,
      );
      if (isSure != true || !mounted) return;
    }
    if (_isLobby) {
      await _act(() async {
        await (_room.isHost
            ? widget.session.closeRoom()
            : widget.session.leaveRoom());
        _exit();
      });
      return;
    }
    _exit(null, _room.phase != RoomPhase.matchOver);
    unawaited(widget.session.leaveRoom());
  }

  @override
  Widget build(BuildContext context) {
    final MatchProgress? progress = widget.session.progress.value;
    final isConnected = widget.session.isConnected.value;
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: EffectsLayer(
        child: Scaffold(
          backgroundColor: context.spa.page,
          body: _isLobby
              ? TableLobby(
                  room: _room,
                  session: widget.session,
                  isConnected: isConnected,
                  isBusy: _isBusy,
                  act: _act,
                  onLeave: _leave,
                )
              : MatchView(
                  room: _room,
                  session: widget.session,
                  isConnected: isConnected,
                  progress: progress,
                  isBusy: _isBusy,
                  act: _act,
                  onLeave: _leave,
                ),
        ),
      ),
    );
  }
}
