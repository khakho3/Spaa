import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/spa_theme.dart';

Future<bool?> showRoomCloseConfirmation(
  BuildContext context, {
  String title = 'Close room?',
  String message =
      'Closing the room clears this table code and returns you to setup.',
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (dialogContext) => Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 24),
    child: Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
      decoration: BoxDecoration(
        color: dialogContext.spa.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TableColors.dangerLine, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: dialogContext.spa.text,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 11),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: dialogContext.spa.muted,
              fontSize: 10,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          SlideCloseChoice(
            onSelected: (shouldClose) =>
                Navigator.pop(dialogContext, shouldClose),
          ),
        ],
      ),
    ),
  ),
);

class SlideCloseChoice extends StatefulWidget {
  const SlideCloseChoice({required this.onSelected, super.key});

  final ValueChanged<bool> onSelected;

  @override
  State<SlideCloseChoice> createState() => _SlideCloseChoiceState();
}

class _SlideCloseChoiceState extends State<SlideCloseChoice> {
  double _alignment = 0;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final travel = (constraints.maxWidth - 44) / 2;
      final selectedSide = _alignment < -0.08
          ? -1
          : _alignment > 0.08
          ? 1
          : 0;

      return Semantics(
        label: 'Slide left for No or right for Yes',
        // A screen reader cannot slide, so it offers the two answers by name.
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'No'): () =>
              widget.onSelected(false),
          const CustomSemanticsAction(label: 'Yes'): () =>
              widget.onSelected(true),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Staying is always safe, so a tap is enough. Yes needs the slide.
          onTapUp: (details) {
            if (details.localPosition.dx < travel) widget.onSelected(false);
          },
          onHorizontalDragStart: (_) => setState(() => _dragging = true),
          onHorizontalDragUpdate: (details) {
            if (travel <= 0) return;
            setState(() {
              _alignment = (_alignment + details.delta.dx / travel)
                  .clamp(-1.0, 1.0)
                  .toDouble();
            });
          },
          onHorizontalDragEnd: (_) {
            if (_alignment <= -0.45) {
              widget.onSelected(false);
              return;
            }
            if (_alignment >= 0.45) {
              widget.onSelected(true);
              return;
            }
            setState(() {
              _alignment = 0;
              _dragging = false;
            });
          },
          child: Container(
            height: 42,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: TableColors.dangerLine),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ColoredBox(
                        color: context.spa.row,
                        child: Center(
                          child: Text(
                            'No',
                            style: TextStyle(
                              color: context.spa.text,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Expanded(
                      child: ColoredBox(
                        color: TableColors.gold,
                        child: Center(
                          child: Text(
                            'Yes',
                            style: TextStyle(
                              color: TableColors.green,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                AnimatedAlign(
                  duration: _dragging
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  alignment: Alignment(_alignment, 0),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    curve: Curves.easeOut,
                    width: 44,
                    height: 42,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: selectedSide == 0
                          ? null
                          : selectedSide < 0
                          ? context.spa.option
                          : TableColors.gold,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: TableColors.dangerLine),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (selectedSide == 0)
                          Row(
                            children: [
                              Expanded(
                                child: ColoredBox(color: context.spa.option),
                              ),
                              const Expanded(
                                child: ColoredBox(color: TableColors.gold),
                              ),
                            ],
                          ),
                        Center(
                          child: selectedSide == 0
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.arrow_left_rounded,
                                      color: context.spa.accent,
                                      size: 20,
                                    ),
                                    const Icon(
                                      Icons.arrow_right_rounded,
                                      color: TableColors.green,
                                      size: 20,
                                    ),
                                  ],
                                )
                              : Icon(
                                  selectedSide < 0
                                      ? Icons.keyboard_double_arrow_left_rounded
                                      : Icons
                                            .keyboard_double_arrow_right_rounded,
                                  color: selectedSide < 0
                                      ? context.spa.accent
                                      : TableColors.green,
                                  size: 21,
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
