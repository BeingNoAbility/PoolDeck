import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Native OS bridge for desktop 1-click SMB mounting and opening the
/// native TrueNAS WebUI escape hatch in the system browser.
class OsBridgeService {
  const OsBridgeService();

  bool get supportsOneClickSmbMount =>
      Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  /// Strict HTTP/HTTPS allowlist enforced before handing any URI to the OS.
  static bool isSafeHttpUri(Uri? uri) =>
      uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.trim().isNotEmpty;

  static bool isSafeHttpUrlString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    return isSafeHttpUri(Uri.tryParse(raw.trim()));
  }

  Future<bool> openNativeWebUi(Uri url) async {
    if (!isSafeHttpUri(url)) {
      developer.log(
        'Blocked external URI with disallowed scheme "${url.scheme}".',
        name: 'pooldeck.os_bridge',
      );
      return false;
    }
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } on PlatformException catch (e) {
      developer.log(
        'PlatformException launching external browser URL.',
        name: 'pooldeck.os_bridge',
        error: e,
      );
      return false;
    } on MissingPluginException catch (e) {
      developer.log(
        'MissingPluginException launching external browser URL.',
        name: 'pooldeck.os_bridge',
        error: e,
      );
      return false;
    }
  }

  static final RegExp _safeHostRe =
      RegExp(r'^[a-zA-Z0-9._:\[\]-]{1,253}$');
  // Permits Unicode/CJK share names while strictly blocking
  // path separators, control chars, shell/URL metachars, and leading hyphens.
  static final RegExp _forbiddenShareCharsRe =
      RegExp(r'''[\x00-\x1F\x7F/\\:*?"<>|;`$&'%]''');

  /// Validates that [host] and [shareName] contain no UNC/command-line
  /// injection or path traversal characters.
  static bool isValidUncTarget({
    required String host,
    required String shareName,
  }) {
    final trimmedHost = host.trim();
    final trimmedShare = shareName.trim();
    if (!_safeHostRe.hasMatch(trimmedHost)) return false;
    if (trimmedShare.isEmpty || trimmedShare.length > 80) return false;
    if (trimmedShare.startsWith('-')) return false;
    if (_forbiddenShareCharsRe.hasMatch(trimmedShare)) return false;
    if (trimmedShare == '.' || trimmedShare == '..') {
      return false;
    }
    return true;
  }

  /// Opens a TrueNAS SMB share directly in the desktop OS file manager.
  /// Never passes plaintext passwords on the command line.
  Future<bool> mountSmbShare({
    required String host,
    required String shareName,
    String? username,
  }) async {
    final cleanHost = host.trim();
    final cleanShare = shareName.trim();
    if (!isValidUncTarget(host: cleanHost, shareName: cleanShare)) {
      return false;
    }
    final safeShare = Uri.encodeComponent(cleanShare);
    final authPrefix = username != null && username.isNotEmpty
        ? '${Uri.encodeComponent(username)}@'
        : '';

    if (Platform.isMacOS) {
      final result =
          await Process.run('open', ['smb://$authPrefix$cleanHost/$safeShare']);
      return result.exitCode == 0;
    }

    if (Platform.isWindows) {
      // Windows `explorer.exe` returns exit code 1 even when it successfully
      // opens a File Explorer window; spawn detached so we never false-fail.
      try {
        await Process.start(
          'explorer.exe',
          ['\\\\$cleanHost\\$cleanShare'],
          mode: ProcessStartMode.detached,
        );
        return true;
      } catch (_) {
        return false;
      }
    }

    if (Platform.isLinux) {
      final smbUrl = 'smb://$authPrefix$cleanHost/$safeShare';
      // Hand off directly to the desktop file manager (Nautilus/Dolphin/Thunar)
      // so password-protected SMB shares trigger the native GUI auth dialog
      // instead of blocking on a non-interactive TTY `gio mount` prompt.
      try {
        final openResult = await Process.run('xdg-open', [smbUrl]);
        if (openResult.exitCode == 0) return true;
      } catch (e) {
        developer.log(
          'xdg-open unavailable; falling back to gio open.',
          name: 'pooldeck.smb_mounter',
          error: e,
        );
      }
      try {
        final gioResult = await Process.run('gio', ['open', smbUrl]);
        return gioResult.exitCode == 0;
      } catch (_) {
        return false;
      }
    }

    return false;
  }
}
