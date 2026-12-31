import 'package:flutter/material.dart';

class CardTableIllustration extends StatelessWidget {
  const CardTableIllustration({super.key, this.page = 0});

  final int page;

  static const _photos = [
    [
      'assets/images/cards_on_table.jpeg',
      'assets/images/club_card_fan.jpeg',
      'assets/images/spade_face_card_fan.jpeg',
    ],
    [
      'assets/images/vintage_spa_cards.jpeg',
      'assets/images/ace_and_card_backs.jpeg',
      'assets/images/classic_face_cards.jpeg',
    ],
    [
      'assets/images/cards_on_table.jpeg',
      'assets/images/spade_face_card_fan.jpeg',
      'assets/images/welcome_card_fan.jpeg',
    ],
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final photos = _photos[page % _photos.length];

        return ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: Theme.of(context).brightness == Brightness.dark
                    ? const [
                        Color(0xFF171A22),
                        Color(0xFF101A16),
                        Color(0xFF121117),
                      ]
                    : const [
                        Color(0xFFFFFCF5),
                        Color(0xFFE3EAD6),
                        Color(0xFFEFE6D0),
                      ],
              ),
            ),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  left: width * 0.2,
                  top: height * 0.08,
                  child: Container(
                    width: width * 0.62,
                    height: width * 0.62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF44AE78).withValues(alpha: 0.13),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF44AE78,
                          ).withValues(alpha: 0.18),
                          blurRadius: 48,
                          spreadRadius: 12,
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: width * 0.005,
                  top: height * 0.2,
                  width: width * 0.43,
                  height: height * 0.59,
                  child: Transform.rotate(
                    angle: -0.27,
                    child: _CardPhoto(path: photos[0]),
                  ),
                ),
                Positioned(
                  right: width * 0.005,
                  top: height * 0.15,
                  width: width * 0.42,
                  height: height * 0.59,
                  child: Transform.rotate(
                    angle: 0.24,
                    child: _CardPhoto(path: photos[1]),
                  ),
                ),
                Positioned(
                  left: width * 0.19,
                  top: height * 0.06,
                  width: width * 0.62,
                  height: height * 0.86,
                  child: _CardPhoto(path: photos[2]),
                ),
                Positioned(
                  left: width * 0.14,
                  bottom: height * 0.08,
                  child: const _Sparkle(color: Color(0xFFE7B85A)),
                ),
                Positioned(
                  right: width * 0.15,
                  top: height * 0.09,
                  child: const _Sparkle(color: Color(0xFF89D6AA), size: 8),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CardPhoto extends StatelessWidget {
  const _CardPhoto({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF5),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 13),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Image.asset(path, fit: BoxFit.cover),
      ),
    );
  }
}

class _Sparkle extends StatelessWidget {
  const _Sparkle({required this.color, this.size = 6});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.auto_awesome_rounded, color: color, size: size);
  }
}
