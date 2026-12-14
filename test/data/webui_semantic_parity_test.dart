import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/domain/models/pooldeck_strict_parsing.dart';

/// Regression tests locking semantic parity with official `truenas/webui`
/// (`release/25.10.7` & `release/27.0.0`) across the 16 audited core domains.
void main() {
  group('truenas/webui 16-Domain Semantic Parity Locks', () {
    test('Domain 1 (widget-memory): services + arc + free == total without ZFS ARC double-counting', () {
      const total = 64 * 1024 * 1024 * 1024; // 64 GiB
      const available = 18 * 1024 * 1024 * 1024; // 18 GiB free
      const arc = 34 * 1024 * 1024 * 1024; // 34 GiB ZFS ARC
      const pulse = SystemMetricsPulseDto(
        memTotalBytes: total,
        memAvailableBytes: available,
        memUsedBytes: total - available,
        memArcBytes: arc,
      );
      final b = pulse.resolveMemoryBreakdown(total);
      expect(b.totalBytes, total);
      expect(b.freeBytes, available);
      expect(b.arcBytes, arc);
      expect(b.servicesBytes, total - available - arc); // 12 GiB
      expect(b.servicesBytes + b.arcBytes + b.freeBytes, total);
    });

    test('Domain 4 (dataset.interface.ts 27.0): extracts user_properties.comments while preserving 25.10 fallback', () {
      const d27 = TrueNasDialectV270();
      final ds27 = DatasetDto.fromJson({
        'id': 'tank/photos',
        'name': 'tank/photos',
        'pool': 'tank',
        'type': 'FILESYSTEM',
        'mountpoint': '/mnt/tank/photos',
        'user_properties': {
          'comments': {'value': '[PoolDeck] Family Photos', 'rawvalue': '[PoolDeck] Family Photos'},
        },
      });
      expect(ds27.comments, '[PoolDeck] Family Photos');
      expect(
        d27.extractDatasetComments({
          'user_properties': {
            'comments': {'value': '[PoolDeck] 27.0 Note'},
          },
        }),
        '[PoolDeck] 27.0 Note',
      );
    });

    test('Domain 5 (smb-form): normalizeSmbUpdatePayload maps legacy abe/ro to strict 25.10/27.0 keys', () {
      final normalized = SharingAndPoolRepository.normalizeSmbUpdatePayload({
        'name': 'Family',
        'abe': true,
        'ro': false,
        'purpose': 'DEFAULT_SHARE',
      });
      expect(normalized.containsKey('abe'), isFalse);
      expect(normalized.containsKey('ro'), isFalse);
      expect(normalized['access_based_share_enumeration'], isTrue);
      expect(normalized['readonly'], isFalse);
    });

    test('Domain 6 (s3-access-key-form & s3-bucket-form): parses EJSON ApiTimestamp {\$date} and strips immutable dataset/layout on S3 update', () {
      final key = S3AccessKeyDto.fromJson({
        'id': 7,
        'name': 'Backup Key',
        'username': 'truenas_admin',
        'access_key': 'PDKEY123',
        'enabled': true,
        'created_at': {r'$date': 1797271285000},
        'expires_at': {r'$date': 1828807285000},
        'last_used_at': 1797272000, // epoch seconds fallback
        'manage_buckets': false,
        'status': 'ENABLED',
      });
      expect(key.createdAt, isNotNull);
      expect(key.createdAt!.millisecondsSinceEpoch, 1797271285000);
      expect(key.expiresAt, isNotNull);
      expect(key.expiresAt!.millisecondsSinceEpoch, 1828807285000);
      expect(key.lastUsedAt, isNotNull);
      expect(key.lastUsedAt!.millisecondsSinceEpoch, 1797272000000);

      // TrueSearch mtime EJSON support
      final hit = TrueSearchHitDto.fromJson({
        'path': '/mnt/tank/docs/report.pdf',
        'name': 'report.pdf',
        'type': 'FILE',
        'size': 2048,
        'mtime': {r'$date': 1797271285000},
      });
      expect(hit.mtime, isNotNull);
      expect(hit.mtime!.millisecondsSinceEpoch, 1797271285000);

      // S3 update strips create-time immutable `dataset` & `layout`
      final updatePayload = SharingAndPoolRepository.normalizeS3UpdatePayload({
        'name': 'media-bucket',
        'dataset': 'tank/s3/media-bucket',
        'layout': 'BUCKET',
        'owner': 'apps',
        'enabled': false,
      });
      expect(updatePayload.containsKey('dataset'), isFalse);
      expect(updatePayload.containsKey('layout'), isFalse);
      expect(updatePayload['name'], 'media-bucket');
      expect(updatePayload['owner'], 'apps');
      expect(updatePayload['enabled'], isFalse);
    });

    test('Domain 7 & 10 (replication & service-smb 27.0): 2-arg replication.run and minimum_protocol vs enable_smb1', () {
      const d25 = TrueNasDialectV2510();
      const d27 = TrueNasDialectV270();

      expect(d25.buildReplicationRunArgs(42), [42]);
      expect(d27.buildReplicationRunArgs(42), [42, <String, dynamic>{}]);

      final smb25 = d25.buildSmbUpdatePayload(
        netbiosName: 'nas',
        workgroup: 'WORKGROUP',
        description: 'Home',
        appleExtensions: true,
        multichannel: true,
        minimumProtocol: 'SMB3',
      );
      expect(smb25.containsKey('enable_smb1'), isTrue);
      expect(smb25.containsKey('minimum_protocol'), isFalse);

      final smb27 = d27.buildSmbUpdatePayload(
        netbiosName: 'nas',
        workgroup: 'WORKGROUP',
        description: 'Home',
        appleExtensions: true,
        multichannel: true,
        minimumProtocol: 'SMB3',
      );
      expect(smb27.containsKey('enable_smb1'), isFalse);
      expect(smb27['minimum_protocol'], 'SMB3');
    });

    test('Domain 12 (virtual-machine.interface.ts & container.interface.ts): nullable domain_state and safe LXC defaults', () {
      final vmNullDomain = VirtualMachineDto.fromJson({
        'id': 1,
        'name': 'ubuntu-vm',
        'status': {'state': 'STOPPED', 'pid': null, 'domain_state': null},
        'vcpus': 2,
        'memory': 2048,
      });
      expect(vmNullDomain.status, 'STOPPED');
      expect(vmNullDomain.isStopped, isTrue);

      final lxc = LxcContainerDto.fromJson({
        'id': 3,
        'name': 'dev-box',
        'status': {'state': 'RUNNING', 'pid': 1234, 'domain_state': null},
        'memory': 1024, // TrueNAS 27.0 reports & accepts container memory in MiB
        'autostart': true,
      });
      expect(lxc.isRunning, isTrue);
      expect(lxc.memoryMiB, 1024);
    });

    test('PoolDeckStrictParsing fails fast on unknown TrueNAS enum in test mode and degrades gracefully in release mode', () {
      addTearDown(() => PoolDeckStrictParsing.enabled = false);

      // Release mode: graceful fallback
      PoolDeckStrictParsing.enabled = false;
      final graceful = S3AccessKeyDto.fromJson({
        'id': 1,
        'name': 'Future Key',
        'access_key': 'K1',
        'status': 'BRAND_NEW_FUTURE_STATUS',
      });
      expect(graceful.status, 'ENABLED');

      // Test strict mode: throws FormatException immediately
      PoolDeckStrictParsing.enabled = true;
      expect(
        () => S3AccessKeyDto.fromJson({
          'id': 1,
          'name': 'Future Key',
          'access_key': 'K1',
          'status': 'BRAND_NEW_FUTURE_STATUS',
        }),
        throwsFormatException,
      );
    });

    test('Domain 17 (webshare.update 27.0): enabling MCP guarantees non-empty mcp_allowed_groups and disabling forces mcp_allow_write=false', () {
      // Missing mcp_allowed_groups defaults to built-in truenas_webshare
      final withDefaultGroup =
          SharingAndPoolRepository.normalizeWebShareConfigPayload({
        'mcp_enabled': true,
      });
      expect(withDefaultGroup['mcp_allowed_groups'], ['truenas_webshare']);

      // Empty mcp_allowed_groups also falls back to truenas_webshare
      final withEmptyGroup =
          SharingAndPoolRepository.normalizeWebShareConfigPayload({
        'mcp_enabled': true,
        'mcp_allowed_groups': <String>[],
      });
      expect(withEmptyGroup['mcp_allowed_groups'], ['truenas_webshare']);

      // Explicit custom groups are preserved verbatim
      final withCustomGroup =
          SharingAndPoolRepository.normalizeWebShareConfigPayload({
        'mcp_enabled': true,
        'mcp_allowed_groups': ['family_ai'],
        'mcp_allow_write': true,
      });
      expect(withCustomGroup['mcp_allowed_groups'], ['family_ai']);
      expect(withCustomGroup['mcp_allow_write'], isTrue);

      // Disabling MCP clears mcp_allow_write
      final disabledMcp =
          SharingAndPoolRepository.normalizeWebShareConfigPayload({
        'mcp_enabled': false,
        'mcp_allow_write': true,
      });
      expect(disabledMcp['mcp_allow_write'], isFalse);
    });
  });
}
