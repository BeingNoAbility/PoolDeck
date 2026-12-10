import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/domain/security/totp_verifier.dart';

void main() {
  group('TotpVerifier (RFC 6238 / RFC 4648)', () {
    // Official RFC 6238 Appendix B SHA-1 test secret ("12345678901234567890" in Base32)
    const rfcSecret = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';

    test('matches official RFC 6238 Appendix B SHA-1 test vectors (8-digit & 6-digit)', () {
      // T = 59s -> RFC 6238 expected 8-digit: 94287082, 6-digit: 287082
      final t59 = DateTime.fromMillisecondsSinceEpoch(59 * 1000, isUtc: true);
      expect(
        TotpVerifier.generateCode(base32Secret: rfcSecret, time: t59, digits: 8),
        '94287082',
      );
      expect(
        TotpVerifier.generateCode(base32Secret: rfcSecret, time: t59, digits: 6),
        '287082',
      );

      // T = 1111111109s -> RFC 6238 expected 8-digit: 07081804
      final t111 =
          DateTime.fromMillisecondsSinceEpoch(1111111109 * 1000, isUtc: true);
      expect(
        TotpVerifier.generateCode(base32Secret: rfcSecret, time: t111, digits: 8),
        '07081804',
      );

      // T = 1234567890s -> RFC 6238 expected 8-digit: 89005924
      final t123 =
          DateTime.fromMillisecondsSinceEpoch(1234567890 * 1000, isUtc: true);
      expect(
        TotpVerifier.generateCode(base32Secret: rfcSecret, time: t123, digits: 8),
        '89005924',
      );
    });

    test('tolerates lowercase, spaces, dashes, padding, and ±1 window drift', () {
      final now = DateTime.utc(2026, 12, 10, 12, 0, 15);
      final prevInterval = now.subtract(const Duration(seconds: 30));
      final codePrev = TotpVerifier.generateCode(
        base32Secret: rfcSecret,
        time: prevInterval,
      );

      expect(
        TotpVerifier.verifyCode(
          base32Secret: 'gezd-gnbv gy3t-qojq gezd gnbv gy3t qojq====',
          code: '${codePrev.substring(0, 3)} ${codePrev.substring(3)}',
          time: now,
          window: 1,
        ),
        isTrue,
      );
      // Fails when window is strictly 0
      expect(
        TotpVerifier.verifyCode(
          base32Secret: rfcSecret,
          code: codePrev,
          time: now,
          window: 0,
        ),
        isFalse,
      );
      // Rejects malformed / wrong codes
      expect(
        TotpVerifier.verifyCode(
          base32Secret: rfcSecret,
          code: '000000',
          time: now,
        ),
        isFalse,
      );
      expect(
        TotpVerifier.verifyCode(
          base32Secret: rfcSecret,
          code: '12345',
          time: now,
        ),
        isFalse,
      );
    });

    test('builds and parses standard otpauth://totp provisioning URIs', () {
      const secret = 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';
      final uri = TotpVerifier.buildProvisioningUri(
        secret: secret,
        accountName: 'truenas_admin',
        issuer: 'TrueNAS (home-nas)',
      );
      expect(uri, startsWith('otpauth://totp/'));
      expect(uri, contains('secret=$secret'));
      expect(uri, contains('digits=6'));
      expect(uri, contains('period=30'));
      expect(TotpVerifier.extractSecretFromUri(uri), secret);
      expect(TotpVerifier.extractSecretFromUri('https://example.com'), isNull);
    });
  });
}
