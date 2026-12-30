import 'package:flutter/material.dart';

import 'particles.dart';

/// Puts one particle canvas above [child]. It ignores taps, and stays empty when
/// the player has asked their phone to cut down on movement.
class EffectsLayer extends StatefulWidget {
  const EffectsLayer({required this.child, super.key});

  final Widget child;

  @override
  State<EffectsLayer> createState() => _EffectsLayerState();
}

class _EffectsLayerState extends State<EffectsLayer>
    with SingleTickerProviderStateMixin {
  late final ParticleField _field = ParticleField(this);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _burst(BurstKind kind, Offset globalPosition) {
    final box = context.findRenderObject();
    if (!mounted || box is! RenderBox || !box.hasSize) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _field.burst(kind, box.globalToLocal(globalPosition));
  }

  @override
  Widget build(BuildContext context) => _EffectsScope(
    state: this,
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: ParticlePainter(_field)),
            ),
          ),
        ),
      ],
    ),
  );
}

class _EffectsScope extends InheritedWidget {
  const _EffectsScope({required this.state, required super.child});

  final _EffectsLayerState state;

  @override
  bool updateShouldNotify(_EffectsScope oldWidget) => false;
}

extension Effects on BuildContext {
  /// Sets off particles at a point on the screen.
  void burst(BurstKind kind, Offset globalPosition) =>
      getInheritedWidgetOfExactType<_EffectsScope>()?.state._burst(
        kind,
        globalPosition,
      );

  /// Sets off particles from a point inside this widget, by default its middle.
  void burstHere(BurstKind kind, [Alignment at = Alignment.center]) {
    final box = findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    burst(kind, box.localToGlobal(at.alongSize(box.size)));
  }
}
