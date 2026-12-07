import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:zephyr/page/comic_read/method/webtoon_scroll_preference.dart';

/// 限制条漫模式下的惯性滑动速度与滑行距离，并屏蔽连划速度叠加。
///
/// 保持跟手拖动（[applyPhysicsToUserOffset]）与边缘拉取/回弹
/// （[applyBoundaryConditions] 及 `position.outOfRange` 场景）完全交给父级
/// 物理（如 `EasyRefresh` 的 `_ERScrollPhysics`），只收敛列表内部松手后的
/// fling 初速度、最大速度上限与减速阻尼。
class WebtoonDampedScrollPhysics extends ScrollPhysics {
  const WebtoonDampedScrollPhysics({required this.speedPercent, super.parent});

  final int speedPercent;

  int get normalizedSpeedPercent =>
      WebtoonScrollPreference.normalizeSpeedPercent(speedPercent);

  double get _factor => normalizedSpeedPercent / 100.0;

  double get _cappedMaxFlingVelocity =>
      800.0 + (kMaxFlingVelocity - 800.0) * _factor;

  double get _constantDeceleration => 1400.0 + (1.0 - _factor) * 1000.0;

  @override
  WebtoonDampedScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return WebtoonDampedScrollPhysics(
      speedPercent: speedPercent,
      parent: buildParent(ancestor),
    );
  }

  @override
  bool shouldUpdate(covariant WebtoonDampedScrollPhysics old) {
    return normalizedSpeedPercent != old.normalizedSpeedPercent ||
        super.shouldUpdate(old);
  }

  @override
  double carriedMomentum(double existingVelocity) => 0.0;

  @override
  double get maxFlingVelocity =>
      math.min(super.maxFlingVelocity, _cappedMaxFlingVelocity);

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }

    final scaledVelocity = (velocity * _factor)
        .clamp(-_cappedMaxFlingVelocity, _cappedMaxFlingVelocity)
        .toDouble();
    final parentSimulation = super.createBallisticSimulation(
      position,
      scaledVelocity,
    );
    if (parentSimulation is! BouncingScrollSimulation) {
      return parentSimulation;
    }

    final effectiveVelocity = parentSimulation.dx(0);
    if (effectiveVelocity.abs() < toleranceFor(position).velocity) {
      return parentSimulation;
    }

    return BouncingScrollSimulation(
      spring: parentSimulation.spring,
      position: position.pixels,
      velocity: effectiveVelocity,
      leadingExtent: parentSimulation.leadingExtent,
      trailingExtent: parentSimulation.trailingExtent,
      tolerance: parentSimulation.tolerance,
      constantDeceleration: _constantDeceleration,
    );
  }
}
