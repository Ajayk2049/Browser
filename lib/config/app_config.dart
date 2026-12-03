import 'package:flutter/foundation.dart';

/// Static application configuration.
///
/// The app has no secrets or server-owned endpoints, so build-time
/// `--dart-define` files are unnecessary. Values live here as plain constants.
class AppConfig {
  AppConfig._();

  /// Maximum time allowed to establish a connection.
  static const int connectTimeoutMs = 15000;

  /// Maximum time allowed to receive a response.
  static const int receiveTimeoutMs = 30000;

  /// Verbose network/probe logging is compiled out of release builds.
  static const bool enableLogging = !kReleaseMode;
}
