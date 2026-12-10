import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Generated self-signed X.509 v3 TLS certificate and matching PKCS#8 private
/// key encoded as standard PEM strings for `certificate.create`
/// (`CERTIFICATE_CREATE_IMPORTED`) on TrueNAS 25.10+.
class GeneratedSelfSignedCertificate {
  const GeneratedSelfSignedCertificate({
    required this.certificatePem,
    required this.privateKeyPem,
    required this.commonName,
    required this.sanList,
    required this.validFrom,
    required this.validUntil,
  });

  final String certificatePem;
  final String privateKeyPem;
  final String commonName;
  final List<String> sanList;
  final DateTime validFrom;
  final DateTime validUntil;
}

/// Pure-Dart RFC 5280 X.509 v3 self-signed ECDSA P-256 (SECP256R1) + SHA-256
/// certificate and PKCS#8 private key generator.
///
/// Why this exists:
/// TrueNAS 25.10 removed `CERTIFICATE_CREATE_INTERNAL` from `certificate.create`,
/// leaving homelab users without an API-native one-click self-signed cert
/// replacement when the built-in `truenas_default` cert expires. Generating a
/// standards-compliant ECDSA P-256 cert locally and importing it via official
/// `CERTIFICATE_CREATE_IMPORTED` works identically on TrueNAS 25.04, 25.10, and
/// 26.x+ with zero external binaries or extra dependencies.
class X509SelfSignedGenerator {
  const X509SelfSignedGenerator();

  // Standard OIDs
  static const List<int> _oidEcPublicKey = [1, 2, 840, 10045, 2, 1];
  static const List<int> _oidPrime256v1 = [1, 2, 840, 10045, 3, 1, 7];
  static const List<int> _oidEcdsaWithSha256 = [1, 2, 840, 10045, 4, 3, 2];
  static const List<int> _oidCommonName = [2, 5, 4, 3];
  static const List<int> _oidOrganization = [2, 5, 4, 10];
  static const List<int> _oidBasicConstraints = [2, 5, 29, 19];
  static const List<int> _oidKeyUsage = [2, 5, 29, 15];
  static const List<int> _oidExtKeyUsage = [2, 5, 29, 37];
  static const List<int> _oidServerAuth = [1, 3, 6, 1, 5, 5, 7, 3, 1];
  static const List<int> _oidSubjectAltName = [2, 5, 29, 17];

  /// Strict RFC 1035 / RFC 5280 ASCII DNS SAN pattern (supports optional
  /// single leading wildcard `*.example.com`, rejects non-ASCII IDN / control
  /// characters that would crash IA5String `ascii.encode`).
  static final RegExp _validAsciiDnsSan = RegExp(
    r'^(\*\.)?[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?'
    r'(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$',
  );

  /// Validates that [entry] is either a valid IPv4/IPv6 literal or a strictly
  /// ASCII RFC 1035 DNS name suitable for X.509 `dNSName` (IA5String).
  static bool isValidSanEntry(String entry) {
    final clean = entry.trim();
    if (clean.isEmpty || clean.length > 253) return false;
    if (InternetAddress.tryParse(clean) != null) return true;
    return _validAsciiDnsSan.hasMatch(clean);
  }

  Future<GeneratedSelfSignedCertificate> generate({
    required String commonName,
    List<String> sanList = const [],
    String organization = 'PoolDeck Self-Signed',
    int lifetimeDays = 825,
    DateTime? now,
  }) async {
    final cleanCn = commonName.trim().isEmpty ? 'truenas.local' : commonName.trim();
    final effectiveDays = lifetimeDays.clamp(1, 3650);
    final issuedAt = (now ?? DateTime.now()).toUtc();
    final normalizedSans = _normalizeSans(cleanCn, sanList);
    for (final san in normalizedSans) {
      if (!isValidSanEntry(san)) {
        throw FormatException(
          'Invalid Subject Alternative Name "$san": X.509 dNSName entries must '
          'be ASCII hostnames (use Punycode xn-- for internationalized domains) '
          'or valid IPv4/IPv6 addresses.',
        );
      }
    }
    return Isolate.run(
      () => _generateSync(
        cleanCn: cleanCn,
        normalizedSans: normalizedSans,
        organization: organization,
        effectiveDays: effectiveDays,
        issuedAt: issuedAt,
      ),
    );
  }

  static GeneratedSelfSignedCertificate _generateSync({
    required String cleanCn,
    required List<String> normalizedSans,
    required String organization,
    required int effectiveDays,
    required DateTime issuedAt,
  }) {
    // Backdate NotBefore by 5 minutes to prevent immediate clock-skew rejection.
    final notBefore = issuedAt.subtract(const Duration(minutes: 5));
    final notAfter = issuedAt.add(Duration(days: effectiveDays));

    final keyPair = _P256.generateKeyPair();
    final xBytes = _bigIntToFixedBytes(keyPair.publicX, 32);
    final yBytes = _bigIntToFixedBytes(keyPair.publicY, 32);
    final dBytes = _bigIntToFixedBytes(keyPair.privateD, 32);
    final ecPoint = Uint8List(65)
      ..[0] = 0x04
      ..setRange(1, 33, xBytes)
      ..setRange(33, 65, yBytes);

    // 1. Encode PKCS#8 PrivateKeyInfo (RFC 5958 + RFC 5915 ECPrivateKey)
    final ecPrivateKey = _derSequence([
      _derIntegerBytes(Uint8List.fromList([1])), // version = 1
      _derOctetString(dBytes),
      _derExplicit(1, _derBitString(ecPoint)), // publicKey [1]
    ]);
    final pkcs8 = _derSequence([
      _derIntegerBytes(Uint8List.fromList([0])), // version = 0
      _derSequence([
        _derOid(_oidEcPublicKey),
        _derOid(_oidPrime256v1),
      ]),
      _derOctetString(ecPrivateKey),
    ]);

    // 2. Encode X.509 v3 TBSCertificate (RFC 5280)
    final serial = _randomPositiveSerial(16);
    final sigAlgId = _derSequence([_derOid(_oidEcdsaWithSha256)]);
    final name = _derSequence([
      _derSet([
        _derSequence([
          _derOid(_oidOrganization),
          _derUtf8String(organization),
        ]),
      ]),
      _derSet([
        _derSequence([
          _derOid(_oidCommonName),
          _derUtf8String(cleanCn),
        ]),
      ]),
    ]);
    final validity = _derSequence([
      _derTime(notBefore),
      _derTime(notAfter),
    ]);
    final subjectPublicKeyInfo = _derSequence([
      _derSequence([
        _derOid(_oidEcPublicKey),
        _derOid(_oidPrime256v1),
      ]),
      _derBitString(ecPoint),
    ]);

    final extensions = _derSequence([
      // BasicConstraints (critical, CA:FALSE)
      _derSequence([
        _derOid(_oidBasicConstraints),
        _derBoolean(true),
        _derOctetString(_derSequence(const [])),
      ]),
      // KeyUsage (critical, digitalSignature)
      _derSequence([
        _derOid(_oidKeyUsage),
        _derBoolean(true),
        _derOctetString(_derBitString(Uint8List.fromList([0x80]), unusedBits: 7)),
      ]),
      // ExtendedKeyUsage (id-kp-serverAuth)
      _derSequence([
        _derOid(_oidExtKeyUsage),
        _derOctetString(_derSequence([_derOid(_oidServerAuth)])),
      ]),
      // SubjectAltName
      _derSequence([
        _derOid(_oidSubjectAltName),
        _derOctetString(_derSequence(_encodeGeneralNames(normalizedSans))),
      ]),
    ]);

    final tbsCert = _derSequence([
      _derExplicit(0, _derIntegerBytes(Uint8List.fromList([2]))), // v3 = 2
      _derIntegerBytes(serial),
      sigAlgId,
      name, // issuer
      validity,
      name, // subject (self-signed)
      subjectPublicKeyInfo,
      _derExplicit(3, extensions),
    ]);

    // 3. Sign TBSCertificate with pure-Dart ECDSA P-256 + SHA-256
    final digest = sha256.convert(tbsCert).bytes;
    final (sigR, sigS) = _P256.signDigest(digest, keyPair.privateD);
    final derSig = _derSequence([
      _derUnsignedInteger(_bigIntToFixedBytes(sigR, 32)),
      _derUnsignedInteger(_bigIntToFixedBytes(sigS, 32)),
    ]);

    final certDer = _derSequence([
      tbsCert,
      sigAlgId,
      _derBitString(derSig),
    ]);

    return GeneratedSelfSignedCertificate(
      certificatePem: _toPem('CERTIFICATE', certDer),
      privateKeyPem: _toPem('PRIVATE KEY', pkcs8),
      commonName: cleanCn,
      sanList: normalizedSans,
      validFrom: notBefore,
      validUntil: notAfter,
    );
  }

  static List<String> _normalizeSans(String cn, List<String> rawSans) {
    final seen = <String>{};
    final out = <String>[];
    void addEntry(String raw) {
      var trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      if (trimmed.toUpperCase().startsWith('DNS:')) {
        trimmed = trimmed.substring(4).trim();
      } else if (trimmed.toUpperCase().startsWith('IP:')) {
        trimmed = trimmed.substring(3).trim();
      }
      if (trimmed.isEmpty) return;
      final key = trimmed.toLowerCase();
      if (seen.add(key)) {
        out.add(trimmed);
      }
    }

    addEntry(cn);
    for (final s in rawSans) {
      addEntry(s);
    }
    return List.unmodifiable(out);
  }

  static List<Uint8List> _encodeGeneralNames(List<String> sans) {
    final items = <Uint8List>[];
    for (final entry in sans) {
      final ip = InternetAddress.tryParse(entry);
      if (ip != null) {
        // [7] IMPLICIT OCTET STRING (iPAddress)
        items.add(_derTag(0x87, ip.rawAddress));
      } else {
        // [2] IMPLICIT IA5String (dNSName)
        items.add(_derTag(0x82, Uint8List.fromList(ascii.encode(entry))));
      }
    }
    return items;
  }

  static Uint8List _bigIntToFixedBytes(BigInt value, int length) {
    final out = Uint8List(length);
    var v = value;
    for (var i = length - 1; i >= 0; i--) {
      out[i] = (v & BigInt.from(0xFF)).toInt();
      v >>= 8;
    }
    return out;
  }

  static Uint8List _randomPositiveSerial(int length) {
    final rng = Random.secure();
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = rng.nextInt(256);
    }
    // RFC 5280 requires positive serial number (MSB 0) and non-zero leading byte.
    bytes[0] = (bytes[0] & 0x7F) | 0x01;
    return bytes;
  }

  static Uint8List _derTag(int tag, List<int> content) {
    final lenBytes = _derLength(content.length);
    final out = BytesBuilder(copy: false)
      ..addByte(tag)
      ..add(lenBytes)
      ..add(content);
    return out.takeBytes();
  }

  static Uint8List _derLength(int length) {
    if (length < 0x80) return Uint8List.fromList([length]);
    final buf = <int>[];
    var v = length;
    while (v > 0) {
      buf.insert(0, v & 0xFF);
      v >>= 8;
    }
    return Uint8List.fromList([0x80 | buf.length, ...buf]);
  }

  static Uint8List _derSequence(List<Uint8List> items) {
    final body = BytesBuilder(copy: false);
    for (final item in items) {
      body.add(item);
    }
    return _derTag(0x30, body.takeBytes());
  }

  static Uint8List _derSet(List<Uint8List> items) {
    final body = BytesBuilder(copy: false);
    for (final item in items) {
      body.add(item);
    }
    return _derTag(0x31, body.takeBytes());
  }

  static Uint8List _derExplicit(int tagNumber, Uint8List inner) =>
      _derTag(0xA0 | tagNumber, inner);

  static Uint8List _derBoolean(bool value) =>
      _derTag(0x01, [value ? 0xFF : 0x00]);

  static Uint8List _derIntegerBytes(Uint8List bytes) {
    var start = 0;
    while (start < bytes.length - 1 && bytes[start] == 0) {
      start++;
    }
    final trimmed = bytes.sublist(start);
    if (trimmed.isNotEmpty && (trimmed[0] & 0x80) != 0) {
      return _derTag(0x02, [0x00, ...trimmed]);
    }
    return _derTag(0x02, trimmed);
  }

  static Uint8List _derUnsignedInteger(Uint8List bytes) => _derIntegerBytes(bytes);

  static Uint8List _derBitString(Uint8List bytes, {int unusedBits = 0}) =>
      _derTag(0x03, [unusedBits, ...bytes]);

  static Uint8List _derOctetString(Uint8List bytes) => _derTag(0x04, bytes);

  static Uint8List _derUtf8String(String value) =>
      _derTag(0x0C, utf8.encode(value));

  static Uint8List _derOid(List<int> arcs) {
    final out = <int>[arcs[0] * 40 + arcs[1]];
    for (var i = 2; i < arcs.length; i++) {
      var v = arcs[i];
      if (v == 0) {
        out.add(0);
        continue;
      }
      final encoded = <int>[];
      while (v > 0) {
        encoded.insert(0, v & 0x7F);
        v >>= 7;
      }
      for (var j = 0; j < encoded.length - 1; j++) {
        encoded[j] |= 0x80;
      }
      out.addAll(encoded);
    }
    return _derTag(0x06, out);
  }

  static Uint8List _derTime(DateTime utc) {
    String two(int n) => n.toString().padLeft(2, '0');
    if (utc.year >= 1950 && utc.year <= 2049) {
      final yy = two(utc.year % 100);
      final s =
          '$yy${two(utc.month)}${two(utc.day)}${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
      return _derTag(0x17, ascii.encode(s)); // UTCTime
    }
    final yyyy = utc.year.toString().padLeft(4, '0');
    final s =
        '$yyyy${two(utc.month)}${two(utc.day)}${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
    return _derTag(0x18, ascii.encode(s)); // GeneralizedTime
  }

  static String _toPem(String label, Uint8List der) {
    final b64 = base64.encode(der);
    final buf = StringBuffer('-----BEGIN $label-----\n');
    for (var i = 0; i < b64.length; i += 64) {
      final end = (i + 64 < b64.length) ? i + 64 : b64.length;
      buf.writeln(b64.substring(i, end));
    }
    buf.write('-----END $label-----\n');
    return buf.toString();
  }
}

/// Minimal, self-contained pure-Dart NIST P-256 (secp256r1) key generation and
/// ECDSA signing implementation using [BigInt] and [Random.secure].
///
/// Works identically across Dart VM tests, Linux, macOS, Windows, Android, and
/// iOS without requiring platform-specific native FFI crypto plugins.
class _P256Point {
  const _P256Point(this.x, this.y);
  final BigInt x;
  final BigInt y;
}

class _P256KeyPair {
  const _P256KeyPair({
    required this.privateD,
    required this.publicX,
    required this.publicY,
  });

  final BigInt privateD;
  final BigInt publicX;
  final BigInt publicY;
}

abstract final class _P256 {
  // FIPS 186-4 / SEC 2 secp256r1 domain parameters.
  static final BigInt p = BigInt.parse(
    'FFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF',
    radix: 16,
  );
  static final BigInt a = p - BigInt.from(3);
  static final BigInt b = BigInt.parse(
    '5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B',
    radix: 16,
  );
  static final BigInt n = BigInt.parse(
    'FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551',
    radix: 16,
  );
  static final BigInt halfN = n >> 1;
  static final _P256Point g = _P256Point(
    BigInt.parse(
      '6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296',
      radix: 16,
    ),
    BigInt.parse(
      '4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5',
      radix: 16,
    ),
  );

  static final Random _rng = Random.secure();

  static BigInt _bytesToBigInt(List<int> bytes) {
    var acc = BigInt.zero;
    for (final byte in bytes) {
      acc = (acc << 8) | BigInt.from(byte & 0xFF);
    }
    return acc;
  }

  static BigInt _randomScalar() {
    final buf = Uint8List(32);
    while (true) {
      for (var i = 0; i < 32; i++) {
        buf[i] = _rng.nextInt(256);
      }
      final candidate = _bytesToBigInt(buf);
      if (candidate >= BigInt.one && candidate < n) {
        return candidate;
      }
    }
  }

  static _P256Point? _add(_P256Point? p1, _P256Point? p2) {
    if (p1 == null) return p2;
    if (p2 == null) return p1;

    if (p1.x == p2.x) {
      if ((p1.y + p2.y) % p == BigInt.zero || p1.y == BigInt.zero) {
        return null; // Point at infinity
      }
      // Point doubling
      final num = (BigInt.from(3) * p1.x * p1.x + a) % p;
      final den = (BigInt.two * p1.y) % p;
      final lambda = (num * den.modInverse(p)) % p;
      final x3 = (lambda * lambda - BigInt.two * p1.x) % p;
      final y3 = (lambda * (p1.x - x3) - p1.y) % p;
      return _P256Point(x3, y3);
    }

    final num = (p2.y - p1.y) % p;
    final den = (p2.x - p1.x) % p;
    final lambda = (num * den.modInverse(p)) % p;
    final x3 = (lambda * lambda - p1.x - p2.x) % p;
    final y3 = (lambda * (p1.x - x3) - p1.y) % p;
    return _P256Point(x3, y3);
  }

  static _P256Point? _scalarMul(BigInt k, _P256Point point) {
    _P256Point? result;
    _P256Point? addend = point;
    var scalar = k;
    while (scalar > BigInt.zero) {
      if (scalar.isOdd) {
        result = _add(result, addend);
      }
      addend = _add(addend, addend);
      scalar >>= 1;
    }
    return result;
  }

  static bool _isOnCurve(_P256Point pt) {
    final lhs = (pt.y * pt.y) % p;
    final rhs = (pt.x * pt.x * pt.x + a * pt.x + b) % p;
    return lhs == rhs;
  }

  static _P256KeyPair generateKeyPair() {
    while (true) {
      final d = _randomScalar();
      final pub = _scalarMul(d, g);
      if (pub != null && _isOnCurve(pub)) {
        return _P256KeyPair(privateD: d, publicX: pub.x, publicY: pub.y);
      }
    }
  }

  static (BigInt, BigInt) signDigest(List<int> digestBytes, BigInt privateD) {
    final z = _bytesToBigInt(digestBytes);
    while (true) {
      final k = _randomScalar();
      final point = _scalarMul(k, g);
      if (point == null) continue;
      final r = point.x % n;
      if (r == BigInt.zero) continue;
      var s = (k.modInverse(n) * ((z + r * privateD) % n)) % n;
      if (s == BigInt.zero) continue;
      // Canonical low-S normalization.
      if (s > halfN) {
        s = n - s;
      }
      return (r, s);
    }
  }
}
