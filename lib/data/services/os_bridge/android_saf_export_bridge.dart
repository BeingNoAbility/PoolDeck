import 'dart:io';

import 'package:flutter/services.dart';

/// Zero-dependency native Android platform channel bridge for:
/// 1. Storage Access Framework (`Intent.ACTION_CREATE_DOCUMENT`) backup export
///    so users save decrypted TrueNAS archives straight to Downloads/USB/Cloud
///    rather than hidden Scoped Storage app folders.
/// 2. Opt-in `FLAG_SECURE` screen-capture protection controlled by Settings
///    (default `false` so normal users can freely take screenshots).
class AndroidPlatformSecurityBridge {
  const AndroidPlatformSecurityBridge._();

  static const MethodChannel _channel =
      MethodChannel('io.github.beingnoability.pooldeck/platform_security');

  /// Enables or disables `WindowManager.LayoutParams.FLAG_SECURE` on Android.
  /// Safe no-op on non-Android platforms or headless test bindings.
  static Future<bool> setFlagSecure(bool enabled) async {
    if (!Platform.isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>(
        'setFlagSecure',
        {'enabled': enabled},
      );
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Launches Android's system document picker (`ACTION_CREATE_DOCUMENT`) and
  /// streams [bytes] directly into the user-selected URI.
  ///
  /// Returns the chosen SAF URI string on success, or `null` if the user
  /// cancelled. Throws [PlatformException] or [MissingPluginException] if SAF
  /// is unavailable so callers can gracefully handle fallback.
  static Future<String?> exportBytesWithSaf({
    required String filename,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>(
      'exportBytesWithSaf',
      {
        'filename': filename,
        'mimeType': mimeType,
        'bytes': bytes,
      },
    );
  }

  /// Launches Android's system file picker (`ACTION_OPEN_DOCUMENT`) with a hard
  /// streaming byte limit [maxBytes] (default 50 MB) to prevent OOM on large files.
  ///
  /// Returns `(name, bytes)` on success, or `null` if cancelled / non-Android.
  static Future<({String name, Uint8List bytes})?> pickFileBytesWithSaf({
    List<String> mimeTypes = const ['*/*'],
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    if (!Platform.isAndroid) return null;
    final res = await _channel.invokeMethod<dynamic>(
      'pickFileBytesWithSaf',
      {
        'mimeTypes': mimeTypes,
        'maxBytes': maxBytes,
      },
    );
    if (res is! Map) return null;
    final name = res['name']?.toString() ?? 'upload.bin';
    final rawBytes = res['bytes'];
    if (rawBytes is Uint8List) {
      return (name: name, bytes: rawBytes);
    }
    if (rawBytes is List) {
      return (name: name, bytes: Uint8List.fromList(rawBytes.cast<int>()));
    }
    return null;
  }

  /// Launches Android's system file picker (`ACTION_OPEN_DOCUMENT`) and streams
  /// the selected file directly into an app-private cache file on a background
  /// thread, returning its `(name, path, size)` without copying multi-megabyte
  /// byte arrays across JNI (eliminates 4-5x heap amplification on 50 MB uploads).
  static Future<({String name, String path, int size})?> pickFileToCacheWithSaf({
    List<String> mimeTypes = const ['*/*'],
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    if (!Platform.isAndroid) return null;
    final res = await _channel.invokeMethod<dynamic>(
      'pickFileToCacheWithSaf',
      {
        'mimeTypes': mimeTypes,
        'maxBytes': maxBytes,
      },
    );
    if (res is! Map) return null;
    final name = res['name']?.toString() ?? 'upload.bin';
    final path = res['path']?.toString() ?? '';
    final size = (res['size'] as num?)?.toInt() ?? 0;
    if (path.isEmpty) return null;
    return (name: name, path: path, size: size);
  }
}
