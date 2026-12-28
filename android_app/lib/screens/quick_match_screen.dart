import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/game_server_service.dart';
import '../theme/spa_theme.dart';
import '../widgets/spa_setup_widgets.dart';
import 'match_room_screen.dart';

const _quickGreen = spaSetupGreen;
const _quickGold = spaSetupGold;
const _quickMuted = spaSetupMuted;

class QuickMatchScreen extends StatefulWidget {
  const QuickMatchScreen({super.key});

  @override
  State<QuickMatchScreen> createState() => _QuickMatchScreenState();
}

class _QuickMatchScreenState extends State<QuickMatchScreen> {
  final _targetScoreController = TextEditingController(text: '10');
  int _playerCount = 3;
  String _scoringMode = 'INDIVIDUAL';
  String _difficulty = 'STREET_PRO';
  bool _includeAceOfSpades = false;
  bool _isStarting = false;

  @override
  void dispose() {
    _targetScoreController.dispose();
    super.dispose();
  }

  int get _targetScore =>
      int.tryParse(_targetScoreController.text.trim()) ?? 10;

  void _selectFormat(int playerCount, String scoringMode) {
    if (_isStarting) return;
    setState(() {
      _playerCount = playerCount;
      _scoringMode = scoringMode;
    });
  }

  Future<void> _editTargetScore() async {
    final controller = TextEditingController(text: _targetScoreController.text);
    final score = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Winning target'),
        content: TextField(
          controller: controller,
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
              final value = int.tryParse(controller.text.trim());
              if (value == null || value < 1) return;
              Navigator.pop(dialogContext, value);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (score != null && mounted) {
      setState(() => _targetScoreController.text = score.toString());
    }
  }

  Future<void> _startGame() async {
    final targetScore = _targetScore;
    if (targetScore < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a winning target above zero.')),
      );
      return;
    }

    setState(() => _isStarting = true);
    final gameSession = GameServerService();
    try {
      await gameSession.connect();
      final response = await gameSession.quickMatchAgainstAi(
        targetScore,
        playerCount: _playerCount,
        scoringMode: _playerCount == 4 ? _scoringMode : 'INDIVIDUAL',
        aiDifficulty: _difficulty,
        includeAceOfSpades: _includeAceOfSpades,
      );
      if (!mounted) {
        await gameSession.dispose();
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => MatchRoomScreen(
            gameServer: gameSession,
            initialState: Map<String, dynamic>.from(response['state'] as Map),
          ),
        ),
      );
    } catch (error) {
      await gameSession.dispose();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetScore = _targetScore;

    return Scaffold(
      backgroundColor: _quickGreen,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, screen) {
            final widthScale = (screen.maxWidth / 360)
                .clamp(0.92, 1.2)
                .toDouble();
            final heightScale = (screen.maxHeight / 740)
                .clamp(0.9, 1.08)
                .toDouble();
            final uiScale = (widthScale * 1.08 * heightScale)
                .clamp(0.98, 1.24)
                .toDouble();
            final maxContentWidth = screen.maxWidth > 600
                ? 520.0
                : screen.maxWidth;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxContentWidth),
                child: Column(
                  children: [
                    _QuickMatchHeader(
                      scale: uiScale,
                      onBack: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, viewport) {
                          return SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: viewport.maxHeight,
                              ),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  14 * widthScale,
                                  7 * widthScale,
                                  14 * widthScale,
                                  10 * widthScale,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _AiTableBanner(scale: uiScale),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'CHOOSE TABLE FORMAT',
                                          style: _eyebrowStyle.copyWith(
                                            fontSize: 11.5 * uiScale,
                                          ),
                                        ),
                                        SizedBox(height: 8 * widthScale),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: SpaFormatCard(
                                                icon: Icons
                                                    .person_outline_rounded,
                                                title: '1v1 Duel',
                                                subtitle: 'You vs. 1 AI Bot',
                                                selected: _playerCount == 2,
                                                scale: uiScale,
                                                onTap: () => _selectFormat(
                                                  2,
                                                  'INDIVIDUAL',
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: 8 * widthScale),
                                            Expanded(
                                              child: SpaFormatCard(
                                                icon: Icons.groups_2_outlined,
                                                title: '3 Players',
                                                subtitle: 'You vs. 2 AI Bots',
                                                selected:
                                                    _playerCount == 3 &&
                                                    _scoringMode ==
                                                        'INDIVIDUAL',
                                                scale: uiScale,
                                                onTap: () => _selectFormat(
                                                  3,
                                                  'INDIVIDUAL',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        SizedBox(height: 8 * widthScale),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: SpaFormatCard(
                                                icon: Icons.groups_outlined,
                                                title: '4 Players Solo',
                                                subtitle: 'You vs. 3 AI Bots',
                                                selected:
                                                    _playerCount == 4 &&
                                                    _scoringMode ==
                                                        'INDIVIDUAL',
                                                scale: uiScale,
                                                onTap: () => _selectFormat(
                                                  4,
                                                  'INDIVIDUAL',
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: 8 * widthScale),
                                            Expanded(
                                              child: SpaFormatCard(
                                                icon: Icons.shield_outlined,
                                                title: '4P Team (2v2)',
                                                subtitle:
                                                    'You + AI partner vs. 2 AIs',
                                                selected:
                                                    _playerCount == 4 &&
                                                    _scoringMode == 'TEAM_2V2',
                                                scale: uiScale,
                                                onTap: () => _selectFormat(
                                                  4,
                                                  'TEAM_2V2',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'AI SKILL LEVEL',
                                          style: _eyebrowStyle.copyWith(
                                            fontSize: 11.5 * uiScale,
                                          ),
                                        ),
                                        SizedBox(height: 8 * widthScale),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: _SkillCard(
                                                title: 'Casual',
                                                subtitle: 'Random moves',
                                                selected:
                                                    _difficulty == 'CASUAL',
                                                scale: uiScale,
                                                onTap: () => setState(
                                                  () => _difficulty = 'CASUAL',
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: 7 * widthScale),
                                            Expanded(
                                              child: _SkillCard(
                                                title: 'Street Pro',
                                                subtitle: 'Balanced play',
                                                selected:
                                                    _difficulty == 'STREET_PRO',
                                                scale: uiScale,
                                                onTap: () => setState(
                                                  () => _difficulty =
                                                      'STREET_PRO',
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: 7 * widthScale),
                                            Expanded(
                                              child: _SkillCard(
                                                title: 'Dry 6 Master',
                                                subtitle: 'Saves 6s & 7s',
                                                selected:
                                                    _difficulty ==
                                                    'DRY_6_MASTER',
                                                scale: uiScale,
                                                onTap: () => setState(
                                                  () => _difficulty =
                                                      'DRY_6_MASTER',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'ACE OF SPADES (A+)',
                                          style: _eyebrowStyle.copyWith(
                                            fontSize: 11.5 * uiScale,
                                          ),
                                        ),
                                        SizedBox(height: 8 * widthScale),
                                        SpaAceSelector(
                                          includeAceOfSpades:
                                              _includeAceOfSpades,
                                          scale: uiScale,
                                          onChanged: (include) => setState(
                                            () => _includeAceOfSpades = include,
                                          ),
                                        ),
                                      ],
                                    ),
                                    SpaWinningTargetPanel(
                                      targetScore: targetScore,
                                      scale: uiScale,
                                      onEdit: _editTargetScore,
                                      onChanged: _isStarting
                                          ? null
                                          : (value) => setState(
                                              () =>
                                                  _targetScoreController.text =
                                                      value.round().toString(),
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
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        14 * widthScale,
                        3 * widthScale,
                        14 * widthScale,
                        8 * widthScale,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 50 * uiScale,
                        child: FilledButton.icon(
                          onPressed: _isStarting ? null : _startGame,
                          icon: _isStarting
                              ? SizedBox(
                                  width: 18 * uiScale,
                                  height: 18 * uiScale,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _quickGreen,
                                  ),
                                )
                              : Icon(Icons.style_rounded, size: 18 * uiScale),
                          label: Text(
                            _isStarting
                                ? 'Setting the table…'
                                : 'Deal Cards & Play Now',
                            style: TextStyle(
                              fontSize: 15 * uiScale,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: _quickGold,
                            foregroundColor: _quickGreen,
                            minimumSize: Size(0, 50 * uiScale),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14 * uiScale),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _QuickMatchHeader extends StatelessWidget {
  const _QuickMatchHeader({required this.scale, required this.onBack});

  final double scale;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 58 * scale,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          9 * scale,
          3 * scale,
          13 * scale,
          2 * scale,
        ),
        child: Row(
          children: [
            InkWell(
              onTap: onBack,
              borderRadius: BorderRadius.circular(24 * scale),
              child: Container(
                width: 36 * scale,
                height: 36 * scale,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF356D59)),
                ),
                child: Icon(
                  Icons.arrow_back_rounded,
                  color: _quickMuted,
                  size: 19 * scale,
                ),
              ),
            ),
            SizedBox(width: 8 * scale),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quick Match vs. AI',
                    style: TextStyle(
                      color: _quickGold,
                      fontSize: 17.5 * scale,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 3 * scale),
                  Text(
                    'Choose your table setup and start instantly',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _quickMuted,
                      fontSize: 10.5 * scale,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 6 * scale),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: 9 * scale,
                vertical: 5 * scale,
              ),
              decoration: BoxDecoration(
                color: _quickGreen,
                borderRadius: BorderRadius.circular(16 * scale),
                border: Border.all(color: _quickGold.withValues(alpha: 0.8)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bolt_rounded, color: _quickGold, size: 13 * scale),
                  SizedBox(width: 3 * scale),
                  Text(
                    'INSTANT',
                    style: TextStyle(
                      color: _quickGold,
                      fontSize: 9 * scale,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiTableBanner extends StatelessWidget {
  const _AiTableBanner({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14 * scale),
      child: SizedBox(
        height: 110 * scale,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF49301D),
                      Color(0xFF183D32),
                      Color(0xFF072C24),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 18 * scale,
              top: 11 * scale,
              child: Container(
                width: 43 * scale,
                height: 34 * scale,
                decoration: BoxDecoration(
                  color: const Color(0xFFAA6F2C).withValues(alpha: 0.32),
                  borderRadius: BorderRadius.circular(5 * scale),
                  border: Border.all(
                    color: const Color(0xFFE1B664).withValues(alpha: 0.38),
                  ),
                ),
                child: Icon(
                  Icons.local_florist_rounded,
                  color: const Color(0xFFE0AD57),
                  size: 22 * scale,
                ),
              ),
            ),
            Positioned(
              right: 15 * scale,
              top: 10 * scale,
              child: Container(
                width: 52 * scale,
                height: 38 * scale,
                decoration: BoxDecoration(
                  color: const Color(0xFF906037).withValues(alpha: 0.4),
                  border: Border.all(
                    color: const Color(0xFFE0C18A).withValues(alpha: 0.38),
                  ),
                ),
                child: Icon(
                  Icons.grid_on_rounded,
                  color: const Color(0xFFD6B17D),
                  size: 21 * scale,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: -39 * scale,
              child: Container(
                height: 103 * scale,
                decoration: BoxDecoration(
                  color: const Color(0xFF0E5A43),
                  border: Border.all(
                    color: const Color(0xFF966C3B),
                    width: 3 * scale,
                  ),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.elliptical(200 * scale, 48 * scale),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 45 * scale,
              bottom: 18 * scale,
              child: _ScenePlayer(scale: scale),
            ),
            Positioned(
              right: 40 * scale,
              bottom: 19 * scale,
              child: _SceneRobot(scale: scale),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 17 * scale,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Transform.rotate(
                    angle: -0.16,
                    child: _BannerCard(rank: '6', suit: '\u2660', scale: scale),
                  ),
                  Transform.translate(
                    offset: Offset(0, -4 * scale),
                    child: _BannerCard(
                      rank: '7',
                      suit: '\u2665',
                      red: true,
                      scale: scale,
                    ),
                  ),
                  Transform.rotate(
                    angle: 0.16,
                    child: _BannerCard(rank: 'A', suit: '\u2660', scale: scale),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScenePlayer extends StatelessWidget {
  const _ScenePlayer({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 70 * scale,
      height: 74 * scale,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            width: 66 * scale,
            height: 43 * scale,
            decoration: BoxDecoration(
              color: const Color(0xFFB87535),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(31 * scale),
                bottom: Radius.circular(9 * scale),
              ),
              border: Border.all(
                color: const Color(0xFFD79C52),
                width: 1.2 * scale,
              ),
            ),
            child: Icon(
              Icons.person_rounded,
              color: const Color(0xFF321E15),
              size: 38 * scale,
            ),
          ),
          Positioned(
            top: 0,
            child: Container(
              width: 35 * scale,
              height: 35 * scale,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0xFFC88E56),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.face_6_rounded,
                color: const Color(0xFF38251B),
                size: 26 * scale,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SceneRobot extends StatelessWidget {
  const _SceneRobot({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58 * scale,
      height: 65 * scale,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFB5B3A5),
        borderRadius: BorderRadius.circular(15 * scale),
        border: Border.all(color: const Color(0xFFE1DAC4), width: 1.3 * scale),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 7 * scale,
            offset: Offset(0, 4 * scale),
          ),
        ],
      ),
      child: Icon(
        Icons.smart_toy_rounded,
        color: const Color(0xFF253D37),
        size: 40 * scale,
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.rank,
    required this.suit,
    required this.scale,
    this.red = false,
  });

  final String rank;
  final String suit;
  final double scale;
  final bool red;

  @override
  Widget build(BuildContext context) {
    final ink = red ? const Color(0xFFC52D36) : const Color(0xFF182A24);
    return Container(
      width: 36 * scale,
      height: 52 * scale,
      margin: EdgeInsets.symmetric(horizontal: 2 * scale),
      padding: EdgeInsets.all(4 * scale),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFEFA),
        borderRadius: BorderRadius.circular(4 * scale),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 5 * scale,
            offset: Offset(0, 3 * scale),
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
              fontSize: 11 * scale,
              fontWeight: FontWeight.w900,
              height: 0.9,
            ),
          ),
          Text(
            suit,
            style: TextStyle(color: ink, fontSize: 9 * scale, height: 0.9),
          ),
          Expanded(
            child: Center(
              child: Text(
                suit,
                style: TextStyle(color: ink, fontSize: 20 * scale),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkillCard extends StatelessWidget {
  const _SkillCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.scale,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _quickGold : const Color(0xFF0A382D),
      borderRadius: BorderRadius.circular(12 * scale),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12 * scale),
        child: Container(
          height: 56 * scale,
          padding: EdgeInsets.symmetric(
            horizontal: 5 * scale,
            vertical: 7 * scale,
          ),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12 * scale),
            border: Border.all(
              color: selected ? _quickGold : const Color(0xFF1C5945),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? _quickGreen : Colors.white,
                  fontSize: 10.5 * scale,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(height: 3 * scale),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected
                      ? _quickGreen.withValues(alpha: 0.82)
                      : _quickMuted,
                  fontSize: 9 * scale,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _eyebrowStyle = spaSetupEyebrowStyle;
