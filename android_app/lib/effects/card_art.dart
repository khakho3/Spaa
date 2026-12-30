import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game/room.dart';
import 'particles.dart' show starPath;

/// Height of a card for a width of 1.
const double cardAspect = 1.42;

const _redInk = Color(0xFFC22F36);
const _blackInk = Color(0xFF18130E);

/// Suits are drawn as shapes, not letters, so no phone swaps in a coloured emoji.
/// Each one fills a box of 100 x 100.
final Map<Suit, Path> _suitShapes = {
  Suit.hearts: Path()
    ..moveTo(50, 94)
    ..cubicTo(20, 69, 3, 50, 3, 31)
    ..cubicTo(3, 15, 15, 6, 27, 6)
    ..cubicTo(38, 6, 46, 13, 50, 23)
    ..cubicTo(54, 13, 62, 6, 73, 6)
    ..cubicTo(85, 6, 97, 15, 97, 31)
    ..cubicTo(97, 50, 80, 69, 50, 94)
    ..close(),
  Suit.diamonds: Path()
    ..moveTo(50, 2)
    ..quadraticBezierTo(66, 28, 88, 50)
    ..quadraticBezierTo(66, 72, 50, 98)
    ..quadraticBezierTo(34, 72, 12, 50)
    ..quadraticBezierTo(34, 28, 50, 2)
    ..close(),
  Suit.spades: Path()
    ..moveTo(50, 3)
    ..cubicTo(62, 24, 96, 41, 96, 64)
    ..cubicTo(96, 78, 85, 85, 74, 85)
    ..cubicTo(65, 85, 58, 81, 54, 74)
    ..cubicTo(55, 84, 59, 92, 68, 97)
    ..lineTo(32, 97)
    ..cubicTo(41, 92, 45, 84, 46, 74)
    ..cubicTo(42, 81, 35, 85, 26, 85)
    ..cubicTo(15, 85, 4, 78, 4, 64)
    ..cubicTo(4, 41, 38, 24, 50, 3)
    ..close(),
  Suit.clubs: Path()
    ..addOval(Rect.fromCircle(center: const Offset(50, 26), radius: 23))
    ..addOval(Rect.fromCircle(center: const Offset(26, 60), radius: 23))
    ..addOval(Rect.fromCircle(center: const Offset(74, 60), radius: 23))
    ..addRect(const Rect.fromLTRB(41, 34, 59, 68))
    ..moveTo(47, 60)
    ..cubicTo(47, 80, 43, 91, 32, 97)
    ..lineTo(68, 97)
    ..cubicTo(57, 91, 53, 80, 53, 60)
    ..close(),
};

void _paintSuit(Canvas canvas, Suit suit, Rect box, Color color) {
  canvas
    ..save()
    ..translate(box.left, box.top)
    ..scale(box.width / 100, box.height / 100)
    ..drawPath(
      _suitShapes[suit]!,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    )
    ..restore();
}

RRect _outline(Size size) => RRect.fromRectAndRadius(
  Offset.zero & size,
  Radius.circular(size.width * 0.12),
);

void _paintFace(Canvas canvas, Size size, SpaCard card) {
  final Size(:width, :height) = size;
  final ink = card.suit.isRed ? _redInk : _blackInk;
  final outline = _outline(size);
  canvas
    ..drawRRect(
      outline,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(width, height),
          const [Color(0xFFFFFDF6), Color(0xFFEFE6D5)],
        ),
    )
    ..drawRRect(
      outline.deflate(0.5),
      Paint()
        ..color = const Color(0xFFD8C7A7)
        ..style = PaintingStyle.stroke,
    );
  final isTen = card.rank == 10;
  final rank = TextPainter(
    text: TextSpan(
      text: card.rankLabel,
      style: TextStyle(
        color: ink,
        fontFamily: 'Roboto',
        fontSize: width * (isTen ? 0.33 : 0.4),
        fontWeight: FontWeight.w900,
        letterSpacing: isTen ? -width * 0.03 : 0,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  rank.paint(canvas, Offset(width * 0.08, height * 0.055));
  rank.dispose();
  _paintSuit(
    canvas,
    card.suit,
    Rect.fromLTWH(width * 0.09, height * 0.36, width * 0.22, width * 0.23),
    ink,
  );
  _paintSuit(
    canvas,
    card.suit,
    Rect.fromLTWH(width * 0.45, height * 0.58, width * 0.46, width * 0.49),
    ink,
  );
}

/// Maroon and cream weave with a black star on gold.
void _paintBack(Canvas canvas, Size size) {
  final unit = size.width / 62;
  final outline = _outline(size);
  final inside = outline.deflate(4 * unit);
  canvas
    ..drawRRect(outline, Paint()..color = const Color(0xFFF4E8D0))
    ..drawRRect(
      outline.deflate(0.5),
      Paint()
        ..color = const Color(0x663B1C12)
        ..style = PaintingStyle.stroke,
    )
    ..save()
    ..clipRRect(inside)
    ..drawRRect(inside, Paint()..color = const Color(0xFF7D2F2B));
  final thread = Paint()
    ..color = const Color(0xFFECD8B2)
    ..strokeWidth = unit;
  final height = size.height;
  for (var x = -height; x < size.width + height; x += 6 * unit) {
    canvas
      ..drawLine(Offset(x, 0), Offset(x + height, height), thread)
      ..drawLine(Offset(x, height), Offset(x + height, 0), thread);
  }
  canvas
    ..restore()
    ..save()
    ..translate(size.width / 2, size.height / 2)
    ..drawCircle(
      Offset.zero,
      12 * unit,
      Paint()..color = const Color(0xFFF0B429),
    )
    ..drawCircle(
      Offset.zero,
      12 * unit,
      Paint()
        ..color = const Color(0xFFF4E8D0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * unit,
    )
    ..drawPath(starPath(8.5 * unit), Paint()..color = const Color(0xFF17110C))
    ..restore();
}

class _CardPainter extends CustomPainter {
  const _CardPainter(this.card);

  /// Null draws the back.
  final SpaCard? card;

  @override
  void paint(Canvas canvas, Size size) {
    final face = card;
    face == null ? _paintBack(canvas, size) : _paintFace(canvas, size, face);
  }

  @override
  bool shouldRepaint(_CardPainter oldDelegate) => oldDelegate.card != card;
}

class CardFace extends StatelessWidget {
  const CardFace(this.card, {required this.width, super.key});

  final SpaCard card;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * cardAspect),
    painter: _CardPainter(card),
  );
}

class _SuitPainter extends CustomPainter {
  const _SuitPainter(this.suit, this.color);

  final Suit suit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      _paintSuit(canvas, suit, Offset.zero & size, color);

  @override
  bool shouldRepaint(_SuitPainter oldDelegate) =>
      oldDelegate.suit != suit || oldDelegate.color != color;
}

class SuitSign extends StatelessWidget {
  const SuitSign(
    this.suit, {
    required this.size,
    required this.color,
    super.key,
  });

  final Suit suit;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _SuitPainter(suit, color));
}

/// Text whose suit signs are drawn in its own colour. Android shows the letters
/// as emoji, and a dark grey spade cannot be read on a dark table.
class SuitText extends StatelessWidget {
  const SuitText(this.text, {required this.style, this.lead = '', super.key});

  final String text;

  /// Needs a size and a colour, which the signs share.
  final TextStyle style;

  /// Heavier words before [text].
  final String lead;

  static final _signs = {for (final suit in Suit.values) suit.symbol: suit};
  static final _anySign = RegExp('[${_signs.keys.join()}]');

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[
      if (lead.isNotEmpty)
        TextSpan(
          text: lead,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
    ];
    text.splitMapJoin(
      _anySign,
      onMatch: (match) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: SuitSign(
              _signs[match[0]]!,
              size: style.fontSize! * 0.8,
              color: style.color!,
            ),
          ),
        );
        return '';
      },
      onNonMatch: (words) {
        if (words.isNotEmpty) spans.add(TextSpan(text: words));
        return '';
      },
    );
    return Text.rich(
      TextSpan(children: spans),
      style: style,
      semanticsLabel: '$lead$text',
    );
  }
}

class CardBack extends StatelessWidget {
  const CardBack({required this.width, super.key});

  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * cardAspect),
    painter: const _CardPainter(null),
  );
}

/// Cards drawn once at the size they are shown, so moving one only copies pixels.
class CardSprites {
  CardSprites(this.cardWidth, this.pixelRatio);

  /// A clear rim keeps the edges of a turned card smooth.
  static const double _rim = 2;

  final double cardWidth;
  final double pixelRatio;
  final Map<String, ui.Image> _images = {};

  Size get cardSize => Size(cardWidth, cardWidth * cardAspect);

  /// The picture of [card], or of a card back when it is null.
  ui.Image of(SpaCard? card) =>
      _images.putIfAbsent(card?.id ?? 'back', () => _draw(card));

  ui.Image _draw(SpaCard? card) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(pixelRatio)
      ..translate(_rim, _rim);
    _CardPainter(card).paint(canvas, cardSize);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      ((cardSize.width + _rim * 2) * pixelRatio).ceil(),
      ((cardSize.height + _rim * 2) * pixelRatio).ceil(),
    );
    picture.dispose();
    return image;
  }

  /// Draws a card with its middle at the canvas's current (0, 0).
  void paint(
    Canvas canvas,
    SpaCard? card, {
    double opacity = 1,
    double dim = 0,
  }) {
    final image = of(card);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(
        center: Offset.zero,
        width: image.width / pixelRatio,
        height: image.height / pixelRatio,
      ),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, opacity)
        ..filterQuality = FilterQuality.medium
        ..colorFilter = dim == 0
            ? null
            : ColorFilter.mode(
                Color.fromRGBO(12, 6, 3, dim),
                BlendMode.srcATop,
              ),
    );
  }

  void dispose() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }
}
