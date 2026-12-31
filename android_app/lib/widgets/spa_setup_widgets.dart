import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../game/room.dart' show AceRule;
import '../theme/spa_theme.dart';

const spaSetupEyebrowStyle = TextStyle(
  fontSize: 10,
  fontWeight: FontWeight.w800,
  letterSpacing: 0.6,
);

TextStyle spaSetupCardTitleStyle(BuildContext context, double scale) =>
    TextStyle(
      color: context.spa.text,
      fontSize: 13 * scale,
      fontWeight: FontWeight.w800,
      height: 1,
    );

TextStyle spaSetupCardSubtitleStyle(
  BuildContext context,
  double scale, {
  Color? color,
}) => TextStyle(
  color: color ?? context.spa.muted,
  fontSize: 10 * scale,
  height: 1,
);

class SpaSetupLabel extends StatelessWidget {
  const SpaSetupLabel({
    required this.text,
    required this.scale,
    this.color,
    super.key,
  });

  final String text;
  final double scale;

  /// Null for the quiet colour.
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: spaSetupEyebrowStyle.copyWith(
      color: color ?? context.spa.muted,
      fontSize: 11.5 * scale,
    ),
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
          border: Border.all(color: context.spa.ring),
        ),
        child: Icon(icon, color: context.spa.accent, size: size * 0.53),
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
      color: selected ? context.spa.optionSelected : context.spa.option,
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
              color: selected ? context.spa.accent : context.spa.line,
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
                      color: context.spa.accent.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      color: context.spa.accent,
                      size: 15 * scale,
                    ),
                  ),
                  const Spacer(),
                  if (selected)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 7 * scale,
                        vertical: 3 * scale,
                      ),
                      decoration: BoxDecoration(
                        color: TableColors.gold,
                        borderRadius: BorderRadius.circular(9 * scale),
                      ),
                      child: Text(
                        'ACTIVE',
                        style: TextStyle(
                          color: TableColors.green,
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
                style: spaSetupCardTitleStyle(context, scale),
              ),
              SizedBox(height: 3 * scale),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: spaSetupCardSubtitleStyle(context, scale),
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
    required this.aces,
    required this.scale,
    required this.onChanged,
    super.key,
  });

  final AceRule aces;
  final double scale;
  final ValueChanged<AceRule> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36 * scale,
      padding: EdgeInsets.all(3 * scale),
      decoration: BoxDecoration(
        color: context.spa.option,
        borderRadius: BorderRadius.circular(20 * scale),
        border: Border.all(color: context.spa.line),
      ),
      child: Row(
        children: [
          for (final rule in AceRule.values)
            Expanded(
              child: _SpaAceOption(
                title: '${rule.title} (${rule.deckSize})',
                selected: rule == aces,
                scale: scale,
                onTap: () => onChanged(rule),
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
        color: selected ? TableColors.gold : Colors.transparent,
        borderRadius: BorderRadius.circular(17 * scale),
      ),
      child: SuitText(
        title,
        style: TextStyle(
          color: selected ? TableColors.green : context.spa.muted,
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
        color: context.spa.option,
        borderRadius: BorderRadius.circular(15 * scale),
        border: Border.all(color: context.spa.line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Winning Target',
                  style: TextStyle(
                    color: context.spa.text,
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
                    color: TableColors.gold,
                    borderRadius: BorderRadius.circular(11 * scale),
                  ),
                  child: Text(
                    '$targetScore Pts',
                    style: TextStyle(
                      color: TableColors.green,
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
              activeColor: context.spa.accent,
              inactiveColor: context.spa.ring,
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
                  style: TextStyle(
                    color: context.spa.muted,
                    fontSize: 11 * scale,
                  ),
                ),
                Text(
                  '100',
                  style: TextStyle(
                    color: context.spa.muted,
                    fontSize: 10 * scale,
                  ),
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
      color: selected ? TableColors.gold : context.spa.option,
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
              color: selected ? TableColors.green : context.spa.muted,
              fontSize: 10 * scale,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    ),
  );
}
