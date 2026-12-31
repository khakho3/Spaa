import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../effects/card_art.dart';
import '../game/room.dart' show AceRule, Suit;
import '../services/game_server_service.dart';
import '../theme/spa_theme.dart';
import '../widgets/spa_setup_widgets.dart';
import 'table_lobby_screen.dart';

const _localTablePreview = bool.fromEnvironment(
  'SPAA_LOCAL_TABLE_PREVIEW',
  defaultValue: false,
);

class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({required this.server, super.key});

  final GameServerService server;

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  final _target = TextEditingController(text: '10');
  int _players = 4;
  String _mode = 'TEAM_2V2';
  AceRule _aces = AceRule.noSpade;
  int _timerSeconds = 12;
  bool _creating = false;

  int get _targetScore => int.tryParse(_target.text) ?? 10;

  void _chooseFormat(int count, String mode) {
    if (_creating) return;
    setState(() {
      _players = count;
      _mode = count == 4 ? mode : 'INDIVIDUAL';
    });
  }

  Future<void> _editTarget() async {
    final input = TextEditingController(text: _target.text);
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Winning target'),
        content: TextField(
          controller: input,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: false),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Points',
            helperText: 'Enter any positive whole number.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final score = int.tryParse(input.text.trim());
              if (score != null && score > 0) {
                Navigator.pop(dialogContext, score);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    input.dispose();
    if (value != null && mounted) {
      setState(() => _target.text = value.toString());
    }
  }

  Future<void> _createRoom() async {
    if (_targetScore < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a winning target above zero.')),
      );
      return;
    }
    if (_localTablePreview) {
      final format = _players == 4
          ? (_mode == 'TEAM_2V2' ? '2v2' : '4P Solo')
          : (_players == 2 ? '1v1' : '3 Players');
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TableLobbyScreen(
            roomCode: TableLobbyScreen.generatePreviewCode(),
            playerCount: _players,
            format: format,
            deckCount: _aces.deckSize,
            targetScore: _targetScore,
          ),
        ),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      if (_mode == 'TOURNAMENT') {
        await widget.server.createTournament(
          _targetScore,
          aces: _aces,
          turnTimerSeconds: _timerSeconds,
        );
        return;
      }
      // The home screen opens the table as soon as the server has set it.
      await widget.server.createRoom(
        _targetScore,
        maxPlayers: _players,
        scoringMode: _players == 4 ? _mode : 'INDIVIDUAL',
        aces: _aces,
        turnTimerSeconds: _timerSeconds,
      );
    } on GameServerException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _help() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Create a table'),
      content: const Text(
        'Choose a table format, deck, winning target and turn timer. Create the table to get a room code you can share.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Got it'),
        ),
      ],
    ),
  );

  Widget _sectionLabel(String text, double scale, {Color? color}) =>
      SpaSetupLabel(text: text, scale: scale, color: color);

  Widget _formatCard(
    String title,
    String subtitle,
    IconData icon,
    int count,
    String mode,
    double scale,
  ) {
    final selected = _players == count && (count != 4 || _mode == mode);
    return Expanded(
      child: SpaFormatCard(
        icon: icon,
        title: title,
        subtitle: subtitle,
        selected: selected,
        scale: scale,
        onTap: () => _chooseFormat(count, mode),
      ),
    );
  }

  Widget _timerChoice(int seconds, double scale) => SpaTimerChoice(
    label: seconds == 0 ? 'Off' : seconds.toString() + 's',
    selected: _timerSeconds == seconds,
    scale: scale,
    onTap: _creating ? null : () => setState(() => _timerSeconds = seconds),
  );
  Widget _playerIcon(bool woman, double scale) {
    return Container(
      width: 48 * scale,
      height: 52 * scale,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: (woman ? const Color(0xFFB57948) : const Color(0xFFD99B55))
            .withValues(alpha: 0.9),
        shape: BoxShape.circle,
        border: Border.all(
          color: const Color(0xFFF2C777).withValues(alpha: 0.75),
          width: 2 * scale,
        ),
      ),
      child: Icon(
        woman ? Icons.face_3_rounded : Icons.person_rounded,
        size: 31 * scale,
        color: const Color(0xFF3F2519),
      ),
    );
  }

  Widget _bannerCard(String rank, Suit suit, double angle) {
    final ink = suit.isRed ? const Color(0xFFC7333C) : const Color(0xFF19251F);
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 28,
        height: 40,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        padding: const EdgeInsets.fromLTRB(4, 3, 3, 2),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFEF8),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFD9CDB6)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              rank,
              style: TextStyle(
                color: ink,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                height: 0.95,
              ),
            ),
            SuitSign(suit, size: 8, color: ink),
          ],
        ),
      ),
    );
  }

  Widget _banner(double scale) {
    return Container(
      height: 105 * scale,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12 * scale),
        border: Border.all(color: const Color(0xFF2A7359)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF143F31), Color(0xFF082D24)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 20 * scale,
            top: 13 * scale,
            child: Icon(
              Icons.lightbulb_rounded,
              color: const Color(0xFFE7BC62).withValues(alpha: 0.7),
              size: 21 * scale,
            ),
          ),
          Positioned(
            right: 21 * scale,
            top: 11 * scale,
            child: Icon(
              Icons.grid_4x4_rounded,
              color: const Color(0xFFE5B65B).withValues(alpha: 0.48),
              size: 25 * scale,
            ),
          ),
          Positioned(
            left: 25 * scale,
            right: 25 * scale,
            bottom: 8 * scale,
            child: Container(
              height: 36 * scale,
              decoration: BoxDecoration(
                color: const Color(0xFF0D614A),
                borderRadius: BorderRadius.all(
                  Radius.elliptical(160 * scale, 35 * scale),
                ),
                border: Border.all(
                  color: const Color(0xFFD9A94D).withValues(alpha: 0.72),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: Offset(0, 4 * scale),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 20 * scale,
            bottom: 12 * scale,
            child: _playerIcon(false, scale),
          ),
          Positioned(
            right: 20 * scale,
            bottom: 12 * scale,
            child: _playerIcon(true, scale),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 16 * scale,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _bannerCard('6', Suit.spades, -0.16),
                Transform.translate(
                  offset: Offset(0, -5 * scale),
                  child: _bannerCard('A', Suit.hearts, 0),
                ),
                _bannerCard('K', Suit.clubs, 0.16),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.spa.page,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final widthScale = (viewport.maxWidth / 360)
                .clamp(0.92, 1.2)
                .toDouble();
            final heightScale = (viewport.maxHeight / 740)
                .clamp(0.9, 1.08)
                .toDouble();
            final scale = (widthScale * 1.08 * heightScale)
                .clamp(0.98, 1.24)
                .toDouble();
            final deckCount = _aces.deckSize;
            final format = _players == 4
                ? switch (_mode) {
                    'TOURNAMENT' => 'Tournament',
                    'TEAM_2V2' => '2v2',
                    _ => '1v3',
                  }
                : _players.toString() + 'P';
            return Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(10 * scale, 3, 10 * scale, 4),
                  child: SizedBox(
                    height: 38 * scale,
                    child: Row(
                      children: [
                        SpaRoundButton(
                          icon: Icons.arrow_back_rounded,
                          label: 'Back',
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        Expanded(
                          child: Text(
                            'Create Table',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: context.spa.text,
                              fontSize: 17 * scale,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        SpaRoundButton(
                          icon: Icons.help_outline_rounded,
                          label: 'Help',
                          onTap: _help,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, content) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (content.maxHeight - 9 * scale).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: IntrinsicHeight(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              13 * scale,
                              1,
                              13 * scale,
                              8 * scale,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 13 * scale,
                                      vertical: 5 * scale,
                                    ),
                                    decoration: BoxDecoration(
                                      color: context.spa.panel,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: context.spa.accent.withValues(
                                          alpha: 0.32,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      '$deckCount Cards  |  $format  |  $_targetScore Pts',
                                      style: TextStyle(
                                        color: context.spa.accent,
                                        fontSize: 9.5 * scale,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(height: 9 * scale),
                                _banner(scale),
                                SizedBox(height: 10 * scale),
                                _sectionLabel('Table Format', scale),
                                SizedBox(height: 7 * scale),
                                Row(
                                  children: [
                                    _formatCard(
                                      '1v1 Duel',
                                      'You vs. 1 player',
                                      Icons.person_outline_rounded,
                                      2,
                                      'INDIVIDUAL',
                                      scale,
                                    ),
                                    SizedBox(width: 7 * scale),
                                    _formatCard(
                                      '3 Players',
                                      'You vs. 2 players',
                                      Icons.group_outlined,
                                      3,
                                      'INDIVIDUAL',
                                      scale,
                                    ),
                                  ],
                                ),
                                SizedBox(height: 7 * scale),
                                Row(
                                  children: [
                                    _formatCard(
                                      '4 Players Solo',
                                      'You vs. 3 players',
                                      Icons.groups_2_outlined,
                                      4,
                                      'INDIVIDUAL',
                                      scale,
                                    ),
                                    SizedBox(width: 7 * scale),
                                    _formatCard(
                                      '4P Team (2v2)',
                                      'You + partner vs. 2 players',
                                      Icons.shield_outlined,
                                      4,
                                      'TEAM_2V2',
                                      scale,
                                    ),
                                  ],
                                ),
                                SizedBox(height: 7 * scale),
                                Row(
                                  children: [
                                    _formatCard(
                                      '2v2 Tournament',
                                      '4 to 16 players in pairs, until one pair is left',
                                      Icons.emoji_events_outlined,
                                      4,
                                      'TOURNAMENT',
                                      scale,
                                    ),
                                  ],
                                ),
                                SizedBox(height: 9 * scale),
                                _sectionLabel(
                                  'Aces in the Deck',
                                  scale,
                                  color: context.spa.text,
                                ),
                                SizedBox(height: 6 * scale),
                                SpaAceSelector(
                                  aces: _aces,
                                  scale: scale,
                                  onChanged: (rule) {
                                    if (!_creating) {
                                      setState(() => _aces = rule);
                                    }
                                  },
                                ),
                                SizedBox(height: 10 * scale),
                                SpaWinningTargetPanel(
                                  targetScore: _targetScore,
                                  scale: scale,
                                  onEdit: _creating ? () {} : _editTarget,
                                  onChanged: _creating
                                      ? null
                                      : (value) => setState(
                                          () => _target.text = value
                                              .round()
                                              .toString(),
                                        ),
                                ),
                                SizedBox(height: 8 * scale),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _sectionLabel(
                                        'Turn Timer',
                                        scale,
                                        color: context.spa.text,
                                      ),
                                    ),
                                    _timerChoice(12, scale),
                                    _timerChoice(15, scale),
                                    _timerChoice(0, scale),
                                  ],
                                ),
                                const Spacer(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    13 * scale,
                    4 * scale,
                    13 * scale,
                    8 * scale,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 43 * scale,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: TableColors.gold,
                        foregroundColor: TableColors.green,
                        disabledBackgroundColor: TableColors.gold,
                        disabledForegroundColor: TableColors.green,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14 * scale),
                        ),
                      ),
                      onPressed: _creating ? null : _createRoom,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _creating
                                    ? 'Creating...'
                                    : _mode == 'TOURNAMENT'
                                    ? 'Create Tournament & Get Code'
                                    : 'Create Table & Get Code',
                                style: TextStyle(
                                  color: TableColors.green,
                                  fontSize: 12 * scale,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 7 * scale),
                          _creating
                              ? SizedBox(
                                  width: 15 * scale,
                                  height: 15 * scale,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: TableColors.green,
                                  ),
                                )
                              : Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 16 * scale,
                                ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
