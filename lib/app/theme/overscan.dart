import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Overscan-safe padding (~5% horizontal, ~4% vertical) for Android TV displays.
abstract final class TvOverscan {
  static double horizontal(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return math.max(24, width * 0.05);
  }

  static double vertical(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return math.max(16, height * 0.04);
  }

  static EdgeInsets symmetric(
    BuildContext context, {
    bool left = true,
    bool right = true,
    bool top = true,
    bool bottom = true,
  }) {
    final h = horizontal(context);
    final v = vertical(context);
    return EdgeInsets.only(
      left: left ? h : 0,
      right: right ? h : 0,
      top: top ? v : 0,
      bottom: bottom ? v : 0,
    );
  }
}
