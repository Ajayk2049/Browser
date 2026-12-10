import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  /// Brand seed for fallback theme generation and dynamic color harmonization.
  /// To be defined later as per project specifications.
  static const brandSeed = Color(0xFF6750A4);

  /// Start-page canvas colors. Shared by the home views and the browser
  /// chrome strip so the status/address-bar area blends into the page body.
  static const homeBackgroundLight = Color(0xFFF8FAFC);
  static const homeBackgroundDark = Color(0xFF0C0E14);

  /// Semantic colors not covered by Material 3.
  static const success = Color(0xFF3F9A5B);
  static const warning = Color(0xFFD9A441);
  static const danger = Color(0xFFC94034);
  static const info = Color(0xFF4A7FC9);
}

