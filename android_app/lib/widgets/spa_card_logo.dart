import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../game/room.dart' show Suit;
import '../theme/spa_theme.dart';

class SpaCardLogo extends StatelessWidget {
  const SpaCardLogo({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    final cardWidth = size * 0.45;
    final cardHeight = size * 0.62;

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: SpaColors.forest,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: size * 0.17,
              top: size * 0.23,
              child: Transform.rotate(
                angle: -0.25,
                child: _LogoCard(
                  width: cardWidth,
                  height: cardHeight,
                  suit: Suit.spades,
                ),
              ),
            ),
            Positioned(
              right: size * 0.16,
              top: size * 0.21,
              child: Transform.rotate(
                angle: 0.25,
                child: _LogoCard(
                  width: cardWidth,
                  height: cardHeight,
                  suit: Suit.hearts,
                ),
              ),
            ),
            Positioned(
              top: size * 0.31,
              child: _LogoCard(
                width: cardWidth,
                height: cardHeight,
                suit: Suit.diamonds,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogoCard extends StatelessWidget {
  const _LogoCard({
    required this.width,
    required this.height,
    required this.suit,
  });

  final double width;
  final double height;
  final Suit suit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFFFFEFA),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFFE8E4D9), width: 0.6),
      ),
      child: SuitSign(
        suit,
        size: width * 0.5,
        color: suit.isRed ? const Color(0xFFB6433C) : SpaColors.deepForest,
      ),
    );
  }
}
