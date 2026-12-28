import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/game_server_service.dart';
import '../widgets/spa_setup_widgets.dart';
import 'match_room_screen.dart';
import 'table_lobby_screen.dart';

const _createGreen = spaSetupGreen;
const _createMuted = spaSetupMuted;
const _createGold = spaSetupGold;
const _localTablePreview = bool.fromEnvironment(
  'SPAA_LOCAL_TABLE_PREVIEW',
  defaultValue: false,
);

class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({super.key});

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  final _target = TextEditingController(text: '10');
  int _players = 4;
  String _mode = 'TEAM_2V2';
  bool _includeAce = false;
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
            deckCount: _includeAce ? 36 : 35,
            targetScore: _targetScore,
          ),
        ),
      );
      return;
    }
    setState(() => _creating = true);
    final service = GameServerService();
    try {
      await service.connect();
      final response = await service.createRoom(
        _targetScore,
        maxPlayers: _players,
        scoringMode: _players == 4 ? _mode : 'INDIVIDUAL',
        includeAceOfSpades: _includeAce,
        turnTimerSeconds: _timerSeconds,
      );
      if (!mounted) {
        await service.dispose();
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MatchRoomScreen(
            gameServer: service,
            initialState: Map<String, dynamic>.from(response['state'] as Map),
          ),
        ),
      );
    } catch (error) {
      await service.dispose();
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

  Widget _headerButton(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF557D6B)),
        ),
        child: Icon(icon, color: _createGold, size: 18),
      ),
    );
  }

  Widget _sectionLabel(
    String text,
    double scale, {
    Color color = _createMuted,
  }) => SpaSetupLabel(text: text, scale: scale, color: color);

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

  Widget _bannerCard(String rank, String suit, double angle) {
    final red = suit == '♥' || suit == '♦';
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
                color: red ? const Color(0xFFC7333C) : const Color(0xFF19251F),
                fontSize: 10,
                fontWeight: FontWeight.w900,
                height: 0.95,
              ),
            ),
            Text(
              suit,
              style: TextStyle(
                color: red ? const Color(0xFFC7333C) : const Color(0xFF19251F),
                fontSize: 9,
                height: 0.95,
              ),
            ),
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
                _bannerCard('6', '♠', -0.16),
                Transform.translate(
                  offset: Offset(0, -5 * scale),
                  child: _bannerCard('A', '♥', 0),
                ),
                _bannerCard('K', '♣', 0.16),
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
      backgroundColor: _createGreen,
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
            final deckCount = _includeAce ? 36 : 35;
            final format = _players == 4
                ? (_mode == 'TEAM_2V2' ? '2v2' : '1v3')
                : _players.toString() + 'P';
            return Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(10 * scale, 3, 10 * scale, 4),
                  child: SizedBox(
                    height: 38 * scale,
                    child: Row(
                      children: [
                        _headerButton(
                          Icons.arrow_back_rounded,
                          () => Navigator.of(context).maybePop(),
                        ),
                        Expanded(
                          child: Text(
                            'Create Table',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17 * scale,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        _headerButton(Icons.help_outline_rounded, _help),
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
                                      color: const Color(0xFF082D24),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: _createGold.withValues(
                                          alpha: 0.32,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      '$deckCount Cards  |  $format  |  $_targetScore Pts',
                                      style: TextStyle(
                                        color: _createGold,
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
                                SizedBox(height: 9 * scale),
                                _sectionLabel(
                                  'Ace of Spades (A+)',
                                  scale,
                                  color: Colors.white,
                                ),
                                SizedBox(height: 6 * scale),
                                SpaAceSelector(
                                  includeAceOfSpades: _includeAce,
                                  scale: scale,
                                  onChanged: (include) {
                                    if (!_creating) {
                                      setState(() => _includeAce = include);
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
                                        color: Colors.white,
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
                        backgroundColor: _createGold,
                        foregroundColor: _createGreen,
                        disabledBackgroundColor: _createGold,
                        disabledForegroundColor: _createGreen,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14 * scale),
                        ),
                      ),
                      onPressed: _creating ? null : _createRoom,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _creating
                                ? 'Creating table...'
                                : 'Create Table & Get Code',
                            style: TextStyle(
                              color: _createGreen,
                              fontSize: 12 * scale,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(width: 7 * scale),
                          _creating
                              ? SizedBox(
                                  width: 15 * scale,
                                  height: 15 * scale,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _createGreen,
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
