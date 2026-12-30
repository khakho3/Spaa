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
              _header(scale),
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
                          color: Colors.white,
                          fontSize: 14 * scale,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 4 * scale),
                      _quietText(
                        '$connected/${room.maxPlayers} connected',
                        scale,
                      ),
                      SizedBox(height: 12 * scale),
                      for (var seat = 0; seat < room.maxPlayers; seat += 2)
                        Padding(
                          padding: EdgeInsets.only(bottom: 7 * scale),
                          child: Row(
                            children: [
                              Expanded(child: _seat(seat)),
                              SizedBox(width: 7 * scale),
                              Expanded(
                                child: seat + 1 < room.maxPlayers
                                    ? _seat(seat + 1)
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
                  style: matchButtonStyle(),
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: const Text('Start Match'),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16 * scale, 2, 16 * scale, 10),
                child: _quietText(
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

  Widget _quietText(String text, double scale) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      color: TableColors.muted,
      fontSize: 10.5 * scale,
      fontWeight: FontWeight.w500,
    ),
  );

  Widget _header(double scale) => SizedBox(
    height: 44,
    child: Row(
      children: [
        const SizedBox(width: 6),
        IconButton(
          onPressed: isBusy ? null : onLeave,
          tooltip: 'Back',
          style: IconButton.styleFrom(
            foregroundColor: TableColors.gold,
            side: const BorderSide(color: Color(0xFF3C705B)),
            minimumSize: const Size.square(34),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
        ),
        const Expanded(
          child: Text(
            'Table Lobby',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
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
      color: TableColors.panel.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(18 * scale),
      border: Border.all(color: TableColors.gold.withValues(alpha: 0.46)),
    ),
    child: Column(
      children: [
        Text(
          'TABLE CODE',
          style: TextStyle(
            color: TableColors.gold,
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
            color: TableColors.input,
            borderRadius: BorderRadius.circular(11 * scale),
            border: Border.all(color: TableColors.line.withValues(alpha: 0.45)),
          ),
          child: Text(
            room.roomCode.split('').join(' '),
            semanticsLabel: room.roomCode.split('').join(' '),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: TableColors.gold,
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
                style: matchButtonStyle(isPrimary: false),
                child: const Text('Copy code'),
              ),
            ),
            SizedBox(width: 8 * scale),
            Expanded(
              child: FilledButton(
                onPressed: () => _invite(context),
                style: matchButtonStyle(),
                child: const Text('Invite friends'),
              ),
            ),
          ],
        ),
        SizedBox(height: 9 * scale),
        _quietText(
          '${room.deckSize} Cards · $_format · ${room.targetScore} Pts · '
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
        status: 'Tap to sit here',
        isOpen: true,
        onTap: isBusy ? null : () => act(() => session.chooseSeat(index)),
      );
    }
    final isMe = player.id == room.myPlayerId;
    final role = player.id == room.hostId
        ? 'Host'
        : player.teamId == null
        ? 'Player'
        : teamName(player.teamId);
    return _LobbySeat(
      name: isMe ? 'You' : player.name,
      status: '$role · ${player.connected ? 'Connected' : 'Disconnected'}',
      isMe: isMe,
    );
  }
}

class _LobbySeat extends StatelessWidget {
  const _LobbySeat({
    required this.name,
    required this.status,
    this.isMe = false,
    this.isOpen = false,
    this.onTap,
  });

  final String name;
  final String status;
  final bool isMe;
  final bool isOpen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: isOpen ? TableColors.panel : const Color(0xFF052F25),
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
            color: isMe || isOpen
                ? TableColors.gold.withValues(alpha: 0.6)
                : TableColors.line,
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
                color: const Color(0xFF174A39),
                border: Border.all(
                  color: TableColors.gold.withValues(alpha: 0.5),
                ),
              ),
              child: isOpen
                  ? const Icon(
                      Icons.add_rounded,
                      color: TableColors.gold,
                      size: 17,
                    )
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
                    style: const TextStyle(
                      color: Colors.white,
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
                      color: isOpen ? TableColors.gold : TableColors.muted,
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
