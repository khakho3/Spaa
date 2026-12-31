import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/room.dart';
import '../game/table_view.dart';
import '../services/game_session.dart';
import '../services/phone_bridge.dart';
import '../theme/spa_theme.dart';
import 'pieces.dart';

/// Where an invite link leads: the iPhone version, which also runs in any browser.
const _inviteUrl = String.fromEnvironment(
  'SPA_INVITE_URL',
  defaultValue: 'https://ghanaian-spa-card-game.vercel.app',
);

/// A table before its match: the code to share, and who has sat down.
class TableLobby extends StatelessWidget {
  const TableLobby({
    required this.room,
    required this.session,
    required this.isConnected,
    required this.isBusy,
    required this.act,
    required this.onLeave,
    super.key,
  });

  final Room room;
  final GameSession session;
  final bool isConnected;
  final bool isBusy;
  final Act act;
  final VoidCallback onLeave;

  Future<void> _copyCode(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: room.roomCode));
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Room code copied. Send it to your friend.'),
      ),
    );
  }

  Future<void> _invite(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final text =
        'Join my Spa table. Code: ${room.roomCode}\n'
        '$_inviteUrl/?room=${room.roomCode}';
    if (await PhoneBridge.share(text)) return;
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(
      const SnackBar(content: Text('Invite copied. Paste it to your friends.')),
    );
  }

  String get _format => switch (room.maxPlayers) {
    2 => '1v1',
    3 => '1v2',
    _ => room.isTeamGame ? '2v2' : '1v3',
  };

  /// In 2v2 each row is one team: partners sit opposite each other at the table.
  List<(int, int)> get _seatRows => room.isTeamGame
      ? const [(0, 2), (1, 3)]
      : [
          for (var seat = 0; seat < room.maxPlayers; seat += 2)
            (seat, seat + 1),
        ];

  @override
  Widget build(BuildContext context) {
    final connected = room.players.where((player) => player.connected).length;
    final isFull = connected == room.maxPlayers;
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, viewport) {
          final scale = (viewport.maxWidth / 390).clamp(0.88, 1.15).toDouble();
          return Column(
            children: [
              _header(context),
              if (!isConnected)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: MatchNote('Connection lost. Reconnecting…'),
                ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    14 * scale,
                    8 * scale,
                    14 * scale,
                    14 * scale,
                  ),
                  child: Column(
                    children: [
                      _codeCard(context, scale),
                      if (room.maxPlayers == 4) ...[
                        SizedBox(height: 12 * scale),
                        _modeSwitch(),
                      ],
                      SizedBox(height: 30 * scale),
                      Text(
                        isFull
                            ? 'Everyone is connected'
                            : 'Waiting for participants',
                        style: TextStyle(
                          color: context.spa.text,
                          fontSize: 14 * scale,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 4 * scale),
                      _quietText(
                        context,
                        '$connected/${room.maxPlayers} connected',
                        scale,
                      ),
                      SizedBox(height: 12 * scale),
                      if (room.isTeamGame && room.players.length > 1) ...[
                        _quietText(
                          context,
                          'Tap a player to choose them as your partner.',
                          scale,
                        ),
                        SizedBox(height: 10 * scale),
                      ],
                      for (final (left, right) in _seatRows)
                        Padding(
                          padding: EdgeInsets.only(bottom: 7 * scale),
                          child: Row(
                            children: [
                              Expanded(child: _seat(left)),
                              SizedBox(width: 7 * scale),
                              Expanded(
                                child: right < room.maxPlayers
                                    ? _seat(right)
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(14 * scale, 5, 14 * scale, 5),
                child: FilledButton.icon(
                  onPressed: room.isHost && isFull && !isBusy
                      ? () => act(session.startRoom)
                      : null,
                  style: matchButtonStyle(context),
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: const Text('Start Match'),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16 * scale, 2, 16 * scale, 10),
                child: _quietText(
                  context,
                  !room.isHost
                      ? 'Waiting for the host to start the match.'
                      : isFull
                      ? 'All seats are ready. You can start the match.'
                      : 'Invite friends, or tell them the code.',
                  scale,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _quietText(BuildContext context, String text, double scale) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      color: context.spa.muted,
      fontSize: 10.5 * scale,
      fontWeight: FontWeight.w500,
    ),
  );

  Widget _header(BuildContext context) => SizedBox(
    height: 44,
    child: Row(
      children: [
        const SizedBox(width: 6),
        IconButton(
          onPressed: isBusy ? null : onLeave,
          tooltip: 'Back',
          style: IconButton.styleFrom(
            foregroundColor: context.spa.accent,
            side: BorderSide(color: context.spa.ring),
            minimumSize: const Size.square(34),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
        ),
        Expanded(
          child: Text(
            'Table Lobby',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.spa.text,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.25,
            ),
          ),
        ),
        const SizedBox(width: 54),
      ],
    ),
  );

  Widget _codeCard(BuildContext context, double scale) => Container(
    padding: EdgeInsets.all(13 * scale),
    decoration: BoxDecoration(
      color: context.spa.panel.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(18 * scale),
      border: Border.all(color: context.spa.accent.withValues(alpha: 0.46)),
    ),
    child: Column(
      children: [
        Text(
          'TABLE CODE',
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
            room.roomCode.split('').join(' '),
            semanticsLabel: room.roomCode.split('').join(' '),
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
                onPressed: () => _copyCode(context),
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
        _quietText(
          context,
          '${room.deckSize} Cards · ${room.aces == AceRule.none ? 'No aces · ' : ''}$_format · ${room.targetScore} Pts · '
          '${room.turnTimerSeconds == 0 ? 'No timer' : '${room.turnTimerSeconds}s turns'}',
          scale,
        ),
      ],
    ),
  );

  Widget _modeSwitch() => SegmentedButton<bool>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(value: false, label: Text('1v3 Solo')),
      ButtonSegment(value: true, label: Text('2v2 Teams')),
    ],
    selected: {room.isTeamGame},
    onSelectionChanged: !room.isHost || isBusy
        ? null
        : (choice) => act(
            () => session.setScoringMode(
              choice.first ? 'TEAM_2V2' : 'INDIVIDUAL',
            ),
          ),
  );

  Widget _seat(int index) {
    final player = room.players
        .where((player) => player.seatIndex == index)
        .firstOrNull;
    if (player == null) {
      return _LobbySeat(
        name: 'Open seat',
        status: room.isTeamGame
            ? '${teamName(index % 2)} · Tap to sit here'
            : 'Tap to sit here',
        isOpen: true,
        onTap: isBusy ? null : () => act(() => session.chooseSeat(index)),
      );
    }
    final isMe = player.id == room.myPlayerId;
    final isHost = player.id == room.hostId;
    final isPartner =
        !isMe && room.isTeamGame && player.teamId == room.me?.teamId;
    final canPair = room.isTeamGame && !isMe && !isPartner;
    final status = [
      if (room.isTeamGame) teamName(player.teamId),
      if (isHost) 'Host' else if (!room.isTeamGame) 'Player',
      if (!player.connected)
        'Disconnected'
      else if (isPartner)
        'Your partner'
      else if (!canPair)
        'Connected'
      else
        'Tap to pair',
    ];
    return _LobbySeat(
      name: isMe ? 'You' : player.name,
      status: status.join(' · '),
      isMe: isMe,
      isPartner: isPartner,
      onTap: canPair && !isBusy
          ? () => act(() => session.choosePartner(player.id))
          : null,
    );
  }
}

class _LobbySeat extends StatelessWidget {
  const _LobbySeat({
    required this.name,
    required this.status,
    this.isMe = false,
    this.isPartner = false,
    this.isOpen = false,
    this.onTap,
  });

  final String name;
  final String status;
  final bool isMe;
  final bool isPartner;
  final bool isOpen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: isOpen ? context.spa.panel : context.spa.row,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isMe || isPartner || isOpen
                ? context.spa.accent.withValues(alpha: 0.6)
                : context.spa.line,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isOpen ? context.spa.option : SpaColors.forest,
                border: Border.all(
                  color: context.spa.accent.withValues(alpha: 0.5),
                ),
              ),
              child: isOpen
                  ? Icon(Icons.add_rounded, color: context.spa.accent, size: 17)
                  : Text(
                      name.characters.firstOrNull?.toUpperCase() ?? '?',
                      style: const TextStyle(
                        color: TableColors.gold,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
            const SizedBox(width: 8),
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
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isOpen || onTap != null
                          ? context.spa.accent
                          : context.spa.muted,
                      fontSize: 9.5,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
