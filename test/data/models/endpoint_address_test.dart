import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/server_profile.dart';

void main() {
  group('EndpointAddress — Canonical Host:Port Value Object', () {
    test('parses IPv4, hostname, scheme URLs, custom ports, and IPv6 cleanly', () {
      expect(
        EndpointAddress.tryParse('192.168.1.50', defaultPort: 443),
        const EndpointAddress(host: '192.168.1.50', port: 443),
      );
      expect(
        EndpointAddress.tryParse('127.0.0.1:18443', defaultPort: 443),
        const EndpointAddress(host: '127.0.0.1', port: 18443),
      );
      expect(
        EndpointAddress.tryParse('https://nas.tailnet.ts.net:28443/ui/dashboard', defaultPort: 443),
        const EndpointAddress(host: 'nas.tailnet.ts.net', port: 28443),
      );
      expect(
        EndpointAddress.tryParse('wss://truenas.local:8443/api/current', defaultPort: 443),
        const EndpointAddress(host: 'truenas.local', port: 8443),
      );
      expect(
        EndpointAddress.tryParse('[fd7a:115c:a1e0::1]:28443', defaultPort: 443),
        const EndpointAddress(host: 'fd7a:115c:a1e0::1', port: 28443),
      );
      expect(EndpointAddress.tryParse('   ', defaultPort: 443), isNull);
    });

    test('formats omitting ONLY default TLS/non-TLS ports and preserving custom ports', () {
      const stdHttps = EndpointAddress(host: 'nas.local', port: 443);
      expect(stdHttps.format(useTls: true), 'nas.local');
      expect(stdHttps.format(useTls: false), 'nas.local:443');

      const customRemote = EndpointAddress(host: '127.0.0.1', port: 28443);
      expect(customRemote.format(useTls: true), '127.0.0.1:28443');

      const ipv6Custom = EndpointAddress(host: 'fd7a::1', port: 28443);
      expect(ipv6Custom.format(useTls: true), '[fd7a::1]:28443');
    });

    test('NasServerProfile preserves custom remotePort across JSON round-trip & display getters', () {
      const profile = NasServerProfile(
        id: 'nas-custom',
        name: 'Home NAS',
        lanHost: '127.0.0.1',
        lanPort: 18443,
        remoteHost: '127.0.0.1',
        remotePort: 28443,
        useTls: true,
      );

      final roundTripped = NasServerProfile.fromJson(profile.toJson());
      expect(roundTripped.lanDisplayAddress, '127.0.0.1:18443');
      expect(roundTripped.remoteDisplayAddress, '127.0.0.1:28443');
      expect(roundTripped.remoteWsUri?.port, 28443);
      expect(roundTripped.buildNativeWebUiUri(useRemote: true).port, 28443);
    });
  });
}
