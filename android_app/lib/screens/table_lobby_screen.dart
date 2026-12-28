import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/room_close_confirmation.dart';
import '../widgets/spa_setup_widgets.dart';

class TableLobbyScreen extends StatefulWidget {
  const TableLobbyScreen({
    required this.roomCode,
    required this.playerCount,
    required this.format,
    required this.deckCount,
    required this.targetScore,
    super.key,
  });

  final String roomCode;
  final int playerCount;
  final String format;
  final int deckCount;
  final int targetScore;

  static String generatePreviewCode() {
    const characters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(
      5,
      (_) => characters[random.nextInt(characters.length)],
    ).join();
  }

  @override
  State<TableLobbyScreen> createState() => _TableLobbyScreenState();
}

class _TableLobbyScreenState extends State<TableLobbyScreen> {
  Timer? _dotTimer;
  int _visibleDots = 1;

  @override
  void initState() {
    super.initState();
    _dotTimer = Timer.periodic(const Duration(milliseconds: 520), (_) {
      if (mounted) setState(() => _visibleDots = _visibleDots % 3 + 1);
    });
  }

  @override
  void dispose() {
    _dotTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.roomCode));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Table code copied')));
  }

  Future<void> _confirmCloseRoom() async {
    final shouldClose = await showRoomCloseConfirmation(context);

    if (shouldClose == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayCode = widget.roomCode.split('').join(' ');

    return Scaffold(
      backgroundColor: spaSetupGreen,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final scale = (viewport.maxWidth / 360).clamp(0.88, 1.2).toDouble();

            return Stack(
              children: [
                Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        12 * scale,
                        4 * scale,
                        12 * scale,
                        10 * scale,
                      ),
                      child: SizedBox(
                        height: 38 * scale,
                        child: Row(
                          children: [
                            _BackButton(scale: scale, onTap: _confirmCloseRoom),
                            Expanded(
                              child: Text(
                                'Table Lobby',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17 * scale,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.25,
                                ),
                              ),
                            ),
                            SizedBox(width: 36 * scale),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      margin: EdgeInsets.symmetric(horizontal: 14 * scale),
                      padding: EdgeInsets.fromLTRB(
                        12 * scale,
                        13 * scale,
                        12 * scale,
                        12 * scale,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF073426).withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(17 * scale),
                        border: Border.all(
                          color: const Color(0xFF6C5C13).withValues(alpha: 0.8),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            'TABLE CODE',
                            style: TextStyle(
                              color: spaSetupGold,
                              fontSize: 9.5 * scale,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                            ),
                          ),
                          SizedBox(height: 9 * scale),
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.symmetric(
                              vertical: 9 * scale,
                              horizontal: 8 * scale,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00271E),
                              borderRadius: BorderRadius.circular(12 * scale),
                              border: Border.all(
                                color: const Color(
                                  0xFF6C5C13,
                                ).withValues(alpha: 0.8),
                              ),
                            ),
                            child: Text(
                              displayCode,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: const Color(0xFFFFD77B),
                                fontSize: 23 * scale,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2 * scale,
                                height: 1.1,
                              ),
                            ),
                          ),
                          SizedBox(height: 9 * scale),
                          SizedBox(
                            width: double.infinity,
                            height: 39 * scale,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: spaSetupGold,
                                foregroundColor: spaSetupGreen,
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    12 * scale,
                                  ),
                                ),
                              ),
                              onPressed: _copyCode,
                              child: Text(
                                'Copy code',
                                style: TextStyle(
                                  fontSize: 12 * scale,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: 8 * scale),
                          Text(
                            '${widget.deckCount} Cards • ${widget.format} • ${widget.targetScore} Pts',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: spaSetupMuted,
                              fontSize: 9.5 * scale,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 18 * scale),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 72 * scale,
                                height: 72 * scale,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: spaSetupGold.withValues(alpha: 0.55),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: spaSetupGold.withValues(
                                        alpha: 0.08,
                                      ),
                                      blurRadius: 18 * scale,
                                      spreadRadius: 2 * scale,
                                    ),
                                  ],
                                ),
                                child: Container(
                                  width: 52 * scale,
                                  height: 52 * scale,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFF0A4937),
                                    border: Border.all(
                                      color: const Color(0xFF1B6047),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.groups_rounded,
                                    color: spaSetupGold,
                                    size: 25 * scale,
                                  ),
                                ),
                              ),
                              SizedBox(height: 16 * scale),
                              Text(
                                'Waiting for participants',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14 * scale,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 7 * scale),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: List.generate(
                                  3,
                                  (index) => AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    width: 5 * scale,
                                    height: 5 * scale,
                                    margin: EdgeInsets.symmetric(
                                      horizontal: 2.5 * scale,
                                    ),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: index < _visibleDots
                                          ? spaSetupGold
                                          : spaSetupGold.withValues(
                                              alpha: 0.28,
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        18 * scale,
                        5 * scale,
                        18 * scale,
                        8 * scale,
                      ),
                      child: Text(
                        'Preview only. Other players can’t join with this code yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: spaSetupMuted,
                          fontSize: 8.5 * scale,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.scale, required this.onTap});

  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    customBorder: const CircleBorder(),
    child: Container(
      width: 34 * scale,
      height: 34 * scale,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF3C705B)),
      ),
      child: Icon(
        Icons.arrow_back_rounded,
        color: spaSetupGold,
        size: 17 * scale,
      ),
    ),
  );
}
