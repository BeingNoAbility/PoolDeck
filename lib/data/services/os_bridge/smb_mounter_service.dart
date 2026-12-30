import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

typedef LinuxProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Native OS bridge for desktop 1-click SMB mounting and opening the
/// native TrueNAS WebUI escape hatch in the system browser.
class OsBridgeService {
  const OsBridgeService({
    this.linuxMountTimeout = const Duration(seconds: 4),
    this.processRunner,
  });

  final Duration linuxMountTimeout;
  final LinuxProcessRunner? processRunner;

  static const List<String> _linuxFatalStderrMarkers = [
    'no application is registered',
    'operation not supported',
    'no method available',
    'failed to mount',
    'command not found',
    'could not find',
    'error opening location',
    'cannot open display',
  ];

  /// Returns `true` only when a Linux desktop open helper exited with `0` and
  /// emitted no fatal mount/handler failure message on stderr.
  @visibleForTesting
  static bool isLinuxMountResultSuccess(int exitCode, String stderrText) {
    if (exitCode != 0) return false;
    final lower = stderrText.toLowerCase();
    for (final marker in _linuxFatalStderrMarkers) {
      if (lower.contains(marker)) return false;
    }
    return true;
  }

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
      return runLinuxSmbOpen(smbUrl);
    }

    return false;
  }

  /// Launches a Linux GUI file manager for [smbUrl] via `xdg-open` then
  /// `gio open`, enforcing [linuxMountTimeout] (default 4s) plus exit-code and
  /// stderr validation so hanging/unsupported desktop sessions fall back cleanly.
  @visibleForTesting
  Future<bool> runLinuxSmbOpen(String smbUrl) async {
    if (await _runLinuxOpenCommand('xdg-open', [smbUrl])) {
      return true;
    }
    return _runLinuxOpenCommand('gio', ['open', smbUrl]);
  }

  Future<bool> _runLinuxOpenCommand(
    String executable,
    List<String> args,
  ) async {
    final injected = processRunner;
    if (injected != null) {
      try {
        final result = await injected(executable, args).timeout(
          linuxMountTimeout,
        );
        return isLinuxMountResultSuccess(
          result.exitCode,
          result.stderr?.toString() ?? '',
        );
      } on TimeoutException catch (e) {
        developer.log(
          '$executable timed out after ${linuxMountTimeout.inMilliseconds}ms.',
          name: 'pooldeck.smb_mounter',
          error: e,
        );
        return false;
      } catch (e) {
        developer.log(
          '$executable unavailable or failed.',
          name: 'pooldeck.smb_mounter',
          error: e,
        );
        return false;
      }
    }

    Process? proc;
    try {
      proc = await Process.start(executable, args);
      final stdoutDrain = proc.stdout.drain<void>();
      final stderrFuture = proc.stderr.transform(utf8.decoder).join();
      final exitCode = await proc.exitCode.timeout(linuxMountTimeout);
      await stdoutDrain.timeout(
        const Duration(milliseconds: 250),
        onTimeout: () {},
      );
      final stderrText = await stderrFuture.timeout(
        const Duration(milliseconds: 250),
        onTimeout: () => '',
      );
      return isLinuxMountResultSuccess(exitCode, stderrText);
    } on TimeoutException catch (e) {
      proc?.kill();
      developer.log(
        '$executable timed out after ${linuxMountTimeout.inMilliseconds}ms.',
        name: 'pooldeck.smb_mounter',
        error: e,
      );
      return false;
    } catch (e) {
      developer.log(
        '$executable unavailable or failed.',
        name: 'pooldeck.smb_mounter',
        error: e,
      );
      return false;
    }
  }
}
