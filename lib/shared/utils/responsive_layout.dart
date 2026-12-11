import 'package:flutter/material.dart';

/// Responsive layout breakpoints for phone vs. tablet (portrait & landscape).
class ResponsiveLayout {
  ResponsiveLayout._();

  static const double tabletShortestSide = 600.0;
  static const double modalMaxWidth = 560.0;
  static const double homeContentMaxWidth = 760.0;
  static const double settingsLeftPaneWidth = 320.0;
  static const double downloadsLeftPaneWidth = 380.0;

  /// True on tablet-sized devices (shortest side >= 600dp), regardless of orientation.
  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= tabletShortestSide;

  /// True on tablets (both vertical and horizontal) — enables 2-pane layouts.
  static bool isTabletLandscape(BuildContext context) => isTablet(context);

  /// True on tablets in vertical (portrait) orientation.
  static bool isTabletPortrait(BuildContext context) =>
      isTablet(context) &&
      MediaQuery.orientationOf(context) == Orientation.portrait;
}
