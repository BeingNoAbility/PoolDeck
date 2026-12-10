import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Pure-Dart RFC 6238 TOTP (Time-based One-Time Password) generator & verifier.
///
/// Used by PoolDeck's 2FA Anti-Lockout Guard so administrators must prove their
/// authenticator app generates matching 6-digit codes before global TrueNAS 2FA
/// (`auth.twofactor.update`) is enabled.
class TotpVerifier {
  const TotpVerifier._();

  static const String _base32Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

  /// Decodes an RFC 4648 Base32 secret (case-insensitive, ignoring whitespace,
  /// dashes, and optional `=` padding). Throws [FormatException] on invalid input.
  static Uint8List decodeBase32(String input) {
    final cleaned = input
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\-=]'), '');
    if (cleaned.isEmpty) {
      throw const FormatException('Empty Base32 secret');
    }

    final output = <int>[];
    var buffer = 0;
    var bitsLeft = 0;

    for (var i = 0; i < cleaned.length; i++) {
      final idx = _base32Alphabet.indexOf(cleaned[i]);
      if (idx < 0) {
        throw FormatException('Invalid Base32 character: ${cleaned[i]}');
      }
      buffer = (buffer << 5) | idx;
      bitsLeft += 5;
      if (bitsLeft >= 8) {
        bitsLeft -= 8;
        output.add((buffer >> bitsLeft) & 0xFF);
      }
    }

    if (output.isEmpty) {
      throw const FormatException('Base32 secret decoded to 0 bytes');
    }
    return Uint8List.fromList(output);
  }

  /// Generates an RFC 6238 HMAC-SHA1 TOTP code for [base32Secret] at [time].
  static String generateCode({
    required String base32Secret,
    DateTime? time,
    int intervalSeconds = 30,
    int digits = 6,
    int counterOffset = 0,
  }) {
    final key = decodeBase32(base32Secret);
    final effectiveInterval = intervalSeconds <= 0 ? 30 : intervalSeconds;
    final effectiveDigits = digits.clamp(6, 8);
    final nowSeconds = (time ?? DateTime.now().toUtc()).millisecondsSinceEpoch ~/
        1000;
    final counter = (nowSeconds ~/ effectiveInterval) + counterOffset;

    final msg = Uint8List(8);
    final bd = ByteData.view(msg.buffer);
    // Write 64-bit big-endian counter safely across all platforms (including web/32-bit).
    final high = (counter >> 32) & 0xFFFFFFFF;
    final low = counter & 0xFFFFFFFF;
    bd.setUint32(0, high, Endian.big);
    bd.setUint32(4, low, Endian.big);

    final digest = Hmac(sha1, key).convert(msg).bytes;
    final offset = digest.last & 0x0F;
    final binary = ((digest[offset] & 0x7F) << 24) |
        ((digest[offset + 1] & 0xFF) << 16) |
        ((digest[offset + 2] & 0xFF) << 8) |
        (digest[offset + 3] & 0xFF);

    var mod = 1;
    for (var i = 0; i < effectiveDigits; i++) {
      mod *= 10;
    }
    return (binary % mod).toString().padLeft(effectiveDigits, '0');
  }

  /// Verifies a user-entered [code] against [base32Secret] within `±window`
  /// intervals (default `window = 1`, matching TrueNAS's default 30s tolerance).
  static bool verifyCode({
    required String base32Secret,
    required String code,
    DateTime? time,
    int intervalSeconds = 30,
    int digits = 6,
    int window = 1,
  }) {
    final normalized = code.replaceAll(RegExp(r'[\s\-]'), '');
    if (normalized.length != digits ||
        !RegExp(r'^[0-9]+$').hasMatch(normalized)) {
      return false;
    }
    try {
      final safeWindow = window.clamp(0, 5);
      for (var delta = -safeWindow; delta <= safeWindow; delta++) {
        final expected = generateCode(
          base32Secret: base32Secret,
          time: time,
          intervalSeconds: intervalSeconds,
          digits: digits,
          counterOffset: delta,
        );
        if (_constantTimeEquals(expected, normalized)) {
          return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Builds a standard `otpauth://totp/...` URI compatible with Google
  /// Authenticator, 1Password, Bitwarden, Apple Passwords, and Aegis.
  static String buildProvisioningUri({
    required String secret,
    required String accountName,
    String issuer = 'TrueNAS',
    int intervalSeconds = 30,
    int digits = 6,
  }) {
    final cleanSecret = secret.toUpperCase().replaceAll(RegExp(r'[\s\-]'), '');
    final cleanIssuer = issuer.trim().isEmpty ? 'TrueNAS' : issuer.trim();
    final cleanAccount = accountName.trim().isEmpty ? 'admin' : accountName.trim();
    final label = '${Uri.encodeComponent(cleanIssuer)}:${Uri.encodeComponent(cleanAccount)}';
    final query = <String, String>{
      'secret': cleanSecret,
      'issuer': cleanIssuer,
      'algorithm': 'SHA1',
      'digits': '$digits',
      'period': '$intervalSeconds',
    };
    final qs = query.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    return 'otpauth://totp/$label?$qs';
  }

  /// Extracts the `secret` query parameter from an `otpauth://` URI if present.
  static String? extractSecretFromUri(String uri) {
    final parsed = Uri.tryParse(uri.trim());
    if (parsed == null || parsed.scheme.toLowerCase() != 'otpauth') {
      return null;
    }
    final secret = parsed.queryParameters['secret']?.trim();
    if (secret == null || secret.isEmpty) return null;
    return secret.toUpperCase();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
