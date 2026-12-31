import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../game/room.dart' show AceRule;
import '../theme/spa_theme.dart';
import 'spa_setup_widgets.dart';

class RoomPreviewCard extends StatelessWidget {
  const RoomPreviewCard({
    super.key,
    required this.preview,
    required this.scale,
  });

  final Map<String, dynamic> preview;
  final double scale;

  String _formatLabel(int maxPlayers, String scoringMode) {
    if (maxPlayers == 2) return '1v1 · 2 Players';
    if (maxPlayers == 3) return '1v2 · 3 Players';
    if (maxPlayers == 4 && scoringMode == 'TEAM_2V2') {
      return '2v2 · 4 Players';
    }
    if (maxPlayers == 4) return '1v3 · 4 Players';
    return '$maxPlayers Players';
  }

  Widget _seatCard(
    List<Map<String, dynamic>> players,
    String hostId,
    int seat,
  ) {
    Map<String, dynamic>? player;
    for (final candidate in players) {
      if (candidate['seatIndex'] == seat) {
        player = candidate;
        break;
      }
    }
    if (player == null) {
      return _PreviewPlayerCard(
        initial: '+',
        name: 'Open seat',
        status: 'Available to join',
        scale: scale,
        isOpen: true,
      );
    }
    final name = player['name'] as String? ?? 'Player';
    final isHost = player['id'] == hostId;
    final isConnected = player['connected'] == true;
    return _PreviewPlayerCard(
      initial: name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
      name: name,
      status:
          '${isHost ? 'Host · ' : ''}${isConnected ? 'Connected' : 'Reconnecting'}',
      scale: scale,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rawPlayers = preview['players'];
    final players = rawPlayers is List
        ? rawPlayers
              .whereType<Map>()
              .map((player) => Map<String, dynamic>.from(player))
              .toList()
        : <Map<String, dynamic>>[];
    final hostId = preview['hostId'] as String? ?? '';
    final hostName = preview['hostName'] as String? ?? 'Host';
    final maxPlayers = preview['maxPlayers'] as int? ?? 2;
    final scoringMode = preview['scoringMode'] as String? ?? 'INDIVIDUAL';
    final targetScore = preview['targetScore'] as int? ?? 10;
    final timerSeconds = preview['turnTimerSeconds'] as int? ?? 12;
    final aces = AceRule.fromJson(preview);
    final connectedCount = players
        .where((player) => player['connected'] == true)
        .length;
    final roomStarted = preview['phase'] != 'WAITING_FOR_PLAYERS';
    final seatRows = <Widget>[];
    for (var firstSeat = 0; firstSeat < maxPlayers; firstSeat += 2) {
      final seatCount = (maxPlayers - firstSeat).clamp(1, 2);
      seatRows.add(
        Row(
          children: [
            for (var offset = 0; offset < seatCount; offset++) ...[
              if (offset > 0) SizedBox(width: 5 * scale),
              Expanded(child: _seatCard(players, hostId, firstSeat + offset)),
            ],
          ],
        ),
      );
      if (firstSeat + 2 < maxPlayers) {
        seatRows.add(SizedBox(height: 5 * scale));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 10 * scale),
          child: SpaSetupLabel(text: 'Table Preview', scale: scale),
        ),
        SizedBox(height: 5 * scale),
        Container(
          margin: EdgeInsets.symmetric(horizontal: 10 * scale),
          padding: EdgeInsets.all(10 * scale),
          decoration: BoxDecoration(
            color: context.spa.panel,
            borderRadius: BorderRadius.circular(14 * scale),
            border: Border.all(color: context.spa.accentLine),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 38 * scale,
                    height: 38 * scale,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: SpaColors.forest,
                      border: Border.all(
                        color: context.spa.accent.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Text(
                      hostName.isEmpty
                          ? '?'
                          : hostName.substring(0, 1).toUpperCase(),
                      style: TextStyle(
                        color: TableColors.gold,
                        fontSize: 14 * scale,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  SizedBox(width: 8 * scale),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "$hostName's Table",
                          style: spaSetupCardTitleStyle(context, scale),
                        ),
                        Text(
                          roomStarted
                              ? 'Game already started'
                              : 'Host · Waiting for players',
                          style: spaSetupCardSubtitleStyle(
                            context,
                            scale,
                            color: roomStarted
                                ? context.spa.accent
                                : context.spa.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 9 * scale),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 8 * scale,
                  vertical: 7 * scale,
                ),
                decoration: BoxDecoration(
                  color: context.spa.highlight,
                  borderRadius: BorderRadius.circular(8 * scale),
                  border: Border.all(color: context.spa.line),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.groups_rounded,
                      size: 15 * scale,
                      color: context.spa.accent,
                    ),
                    SizedBox(width: 5 * scale),
                    Expanded(
                      child: Text(
                        _formatLabel(maxPlayers, scoringMode),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.spa.accent,
                          fontSize: 10.5 * scale,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '$connectedCount/$maxPlayers connected',
                      style: TextStyle(
                        color: context.spa.muted,
                        fontSize: 9.5 * scale,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 9 * scale),
              SpaSetupLabel(
                text: 'Players · $connectedCount/$maxPlayers',
                scale: scale,
              ),
              SizedBox(height: 5 * scale),
              ...seatRows,
              SizedBox(height: 8 * scale),
              Wrap(
                spacing: 5 * scale,
                runSpacing: 5 * scale,
                children: [
                  _PreviewInfoChip(
                    label: '${aces.deckSize} Cards · ${aces.title}',
                    scale: scale,
                  ),
                  _PreviewInfoChip(
                    label: '$targetScore Pts Target',
                    scale: scale,
                  ),
                  _PreviewInfoChip(
                    label: timerSeconds == 0
                        ? 'Timer Off'
                        : '${timerSeconds}s Timer',
                    scale: scale,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PreviewPlayerCard extends StatelessWidget {
  const _PreviewPlayerCard({
    required this.initial,
    required this.name,
    required this.status,
    required this.scale,
    this.isOpen = false,
  });

  final String initial;
  final String name;
  final String status;
  final double scale;
  final bool isOpen;

  @override
  Widget build(BuildContext context) => Container(
    height: 50 * scale,
    padding: EdgeInsets.symmetric(horizontal: 6 * scale),
    decoration: BoxDecoration(
      color: context.spa.row,
      borderRadius: BorderRadius.circular(7 * scale),
      border: Border.all(
        color: isOpen
            ? context.spa.accent.withValues(alpha: 0.58)
            : context.spa.line,
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 27 * scale,
          height: 27 * scale,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isOpen ? context.spa.option : SpaColors.forest,
            border: Border.all(
              color: isOpen
                  ? context.spa.accent.withValues(alpha: 0.45)
                  : context.spa.ring,
            ),
          ),
          child: isOpen
              ? Icon(
                  Icons.add_rounded,
                  color: context.spa.accent,
                  size: 16 * scale,
                )
              : Text(
                  initial,
                  style: TextStyle(
                    color: TableColors.gold,
                    fontSize: 10 * scale,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
        SizedBox(width: 6 * scale),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: spaSetupCardTitleStyle(context, scale),
              ),
              Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: spaSetupCardSubtitleStyle(
                  context,
                  scale,
                  color: isOpen ? context.spa.accent : context.spa.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _PreviewInfoChip extends StatelessWidget {
  const _PreviewInfoChip({required this.label, required this.scale});

  final String label;
  final double scale;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 6 * scale, vertical: 4 * scale),
    decoration: BoxDecoration(
      color: context.spa.option,
      borderRadius: BorderRadius.circular(5 * scale),
      border: Border.all(color: context.spa.line),
    ),
    child: SuitText(
      label,
      style: TextStyle(
        color: context.spa.muted,
        fontSize: 9.5 * scale,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
