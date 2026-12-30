import 'package:flutter/material.dart';

const spaSetupGreen = Color(0xFF063D31);
const spaSetupGold = Color(0xFFFFC21C);
const spaSetupMuted = Color(0xFF9BC8B5);

const spaSetupEyebrowStyle = TextStyle(
  color: spaSetupMuted,
  fontSize: 10,
  fontWeight: FontWeight.w800,
  letterSpacing: 0.6,
);

TextStyle spaSetupEyebrowTextStyle(
  double scale, {
  Color color = spaSetupMuted,
}) => spaSetupEyebrowStyle.copyWith(color: color, fontSize: 11.5 * scale);

TextStyle spaSetupCardTitleStyle(double scale, {Color color = Colors.white}) =>
    TextStyle(
      color: color,
      fontSize: 13 * scale,
      fontWeight: FontWeight.w800,
      height: 1,
    );

TextStyle spaSetupCardSubtitleStyle(
  double scale, {
  Color color = spaSetupMuted,
}) => TextStyle(color: color, fontSize: 10 * scale, height: 1);

class SpaSetupLabel extends StatelessWidget {
  const SpaSetupLabel({
    required this.text,
    required this.scale,
    this.color = spaSetupMuted,
    super.key,
  });

  final String text;
  final double scale;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: spaSetupEyebrowTextStyle(scale, color: color),
  );
}

/// Back and help, in the header of every setup screen.
class SpaRoundButton extends StatelessWidget {
  const SpaRoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 34,
    super.key,
  });

  final IconData icon;

  /// Read out by a screen reader, and shown on a long press.
  final String label;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF3C705B)),
        ),
        child: Icon(icon, color: spaSetupGold, size: size * 0.53),
      ),
    ),
  );
}

class SpaFormatCard extends StatelessWidget {
  const SpaFormatCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.scale,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF0D4F3E) : const Color(0xFF0A382D),
      borderRadius: BorderRadius.circular(15 * scale),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15 * scale),
        child: Container(
          height: 76 * scale,
          padding: EdgeInsets.fromLTRB(
            10 * scale,
            8 * scale,
            10 * scale,
            7 * scale,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15 * scale),
            border: Border.all(
              color: selected ? spaSetupGold : const Color(0xFF1C5945),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 23 * scale,
                    height: 23 * scale,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: spaSetupGold.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: spaSetupGold, size: 15 * scale),
                  ),
                  const Spacer(),
                  if (selected)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 7 * scale,
                        vertical: 3 * scale,
                      ),
                      decoration: BoxDecoration(
                        color: spaSetupGold,
                        borderRadius: BorderRadius.circular(9 * scale),
                      ),
                      child: Text(
                        'ACTIVE',
                        style: TextStyle(
                          color: spaSetupGreen,
                          fontSize: 8 * scale,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: 5 * scale),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: spaSetupCardTitleStyle(scale),
              ),
              SizedBox(height: 3 * scale),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: spaSetupCardSubtitleStyle(scale),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SpaAceSelector extends StatelessWidget {
  const SpaAceSelector({
    required this.includeAceOfSpades,
    required this.scale,
    required this.onChanged,
    super.key,
  });

  final bool includeAceOfSpades;
  final double scale;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36 * scale,
      padding: EdgeInsets.all(3 * scale),
      decoration: BoxDecoration(
        color: const Color(0xFF0A382D),
        borderRadius: BorderRadius.circular(20 * scale),
        border: Border.all(color: const Color(0xFF1C5945)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SpaAceOption(
              title: 'No A+ (35)',
              selected: !includeAceOfSpades,
              scale: scale,
              onTap: () => onChanged(false),
            ),
          ),
          Expanded(
            child: _SpaAceOption(
              title: 'With A+ (36)',
              selected: includeAceOfSpades,
              scale: scale,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpaAceOption extends StatelessWidget {
  const _SpaAceOption({
    required this.title,
    required this.selected,
    required this.scale,
    required this.onTap,
  });

  final String title;
  final bool selected;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(17 * scale),
    child: Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? spaSetupGold : Colors.transparent,
        borderRadius: BorderRadius.circular(17 * scale),
      ),
      child: Text(
        title,
        style: TextStyle(
          color: selected ? spaSetupGreen : spaSetupMuted,
          fontSize: 10.5 * scale,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class SpaWinningTargetPanel extends StatelessWidget {
  const SpaWinningTargetPanel({
    required this.targetScore,
    required this.scale,
    required this.onEdit,
    required this.onChanged,
    super.key,
  });

  final int targetScore;
  final double scale;
  final VoidCallback onEdit;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        12 * scale,
        10 * scale,
        12 * scale,
        6 * scale,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF0A382D),
        borderRadius: BorderRadius.circular(15 * scale),
        border: Border.all(color: const Color(0xFF1C5945)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Winning Target',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13 * scale,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              InkWell(
                onTap: onEdit,
                borderRadius: BorderRadius.circular(11 * scale),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 9 * scale,
                    vertical: 4 * scale,
                  ),
                  decoration: BoxDecoration(
                    color: spaSetupGold,
                    borderRadius: BorderRadius.circular(11 * scale),
                  ),
                  child: Text(
                    '$targetScore Pts',
                    style: TextStyle(
                      color: spaSetupGreen,
                      fontSize: 10.5 * scale,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4 * scale,
              thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7 * scale),
              overlayShape: RoundSliderOverlayShape(overlayRadius: 16 * scale),
            ),
            child: Slider(
              min: 5,
              max: 100,
              divisions: 95,
              value: targetScore.clamp(5, 100).toDouble(),
              activeColor: spaSetupGold,
              inactiveColor: const Color(0xFF4B7969),
              onChanged: onChanged,
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: 2 * scale),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '5',
                  style: TextStyle(color: spaSetupMuted, fontSize: 11 * scale),
                ),
                Text(
                  '100',
                  style: TextStyle(color: spaSetupMuted, fontSize: 10 * scale),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SpaTimerChoice extends StatelessWidget {
  const SpaTimerChoice({
    required this.label,
    required this.selected,
    required this.scale,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final double scale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: 4 * scale),
    child: Material(
      color: selected ? spaSetupGold : const Color(0xFF0A382D),
      borderRadius: BorderRadius.circular(12 * scale),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12 * scale),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 8 * scale,
            vertical: 5 * scale,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? spaSetupGreen : spaSetupMuted,
              fontSize: 10 * scale,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    ),
  );
}
