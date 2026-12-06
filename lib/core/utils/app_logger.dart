import 'package:flutter/foundation.dart';

/// Release-safe logging.
///
/// Why this exists: `debugPrint` keeps writing to logcat/syslog in **release**
/// builds, so interpolated exception text, request payloads and storage URLs
/// leak off-device. Use this instead of `debugPrint` anywhere in `lib/`.
///
/// Rules:
/// - `debug` / `info` are no-ops outside debug builds (or when
///   `--dart-define=ATELIER_VERBOSE_LOG=true` is passed).
/// - `warn` / `error` always emit, but the *detail* object is rendered as its
///   runtime type in release and only fully stringified in debug builds.
///   Never interpolate an exception or URL into `message` — pass it as `detail`.
/// - Use [redactUrl] before logging any URL (signed URLs carry tokens).
abstract final class AppLogger {
  /// Escape hatch for on-device diagnosis builds:
  /// `flutter run --dart-define=ATELIER_VERBOSE_LOG=true`.
  static const bool _verbose = bool.fromEnvironment('ATELIER_VERBOSE_LOG');

  static bool get _debugEnabled => kDebugMode || _verbose;

  /// Verbose tracing. Debug builds only.
  static void debug(String tag, String message) {
    if (!_debugEnabled) return;
    debugPrint('[$tag] $message');
  }

  /// Notable lifecycle events. Debug builds only.
  static void info(String tag, String message) {
    if (!_debugEnabled) return;
    debugPrint('[$tag] $message');
  }

  /// Recoverable problem. Always emitted, detail is redacted in release.
  static void warn(String tag, String message, [Object? detail]) {
    debugPrint('[$tag] WARN $message${_detailSuffix(detail)}');
  }

  /// Failure. Always emitted; stack traces stay in debug builds.
  static void error(
    String tag,
    String message, [
    Object? detail,
    StackTrace? stackTrace,
  ]) {
    debugPrint('[$tag] ERROR $message${_detailSuffix(detail)}');
    if (_debugEnabled && stackTrace != null) {
      debugPrint('[$tag] $stackTrace');
    }
  }

  static String _detailSuffix(Object? detail) {
    if (detail == null) return '';
    return _debugEnabled ? ': $detail' : ' (${detail.runtimeType})';
  }

  /// Strips query string, fragment and credentials — signed URLs contain
  /// per-request tokens and object paths identify a specific user's photos.
  static String redactUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return '<redacted-url>';
    final path = uri.path.isEmpty ? '' : uri.path;
    return '${uri.scheme}://${uri.host}$path';
  }
}
