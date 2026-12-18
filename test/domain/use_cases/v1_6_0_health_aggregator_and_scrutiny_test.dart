import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/repositories/dashboard_snapshot_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/system_health_aggregator.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';

import '../../fakes/strict_demo_server.dart';

class _ScriptedScrutinyClient implements ScrutinyRestClient {
  _ScriptedScrutinyClient({
    required this.onFetchSummary,
    this.onFetchDetails,
  });

  final Future<List<ScrutinyDeviceSummaryDto>> Function() onFetchSummary;
  final Future<ScrutinySmartDetailsDto?> Function(
    ScrutinyDeviceSummaryDto summary,
  )? onFetchDetails;

  int summaryCalls = 0;
  int detailsCalls = 0;

  @override
  Future<List<ScrutinyDeviceSummaryDto>> fetchSummary() async {
    summaryCalls++;
    return onFetchSummary();
  }

  @override
  Future<ScrutinySmartDetailsDto?> fetchDeviceDetails(
    ScrutinyDeviceSummaryDto summary, {
    String durationKey = 'week',
  }) async {
    detailsCalls++;
    return onFetchDetails?.call(summary);
  }
}

DashboardSnapshot _buildSnapshot({
  required List<PoolSummary> pools,
  required List<DiskDto> disks,
  List<AlertDto> alerts = const [],
}) {
  final profile = NasServerProfile(
    id: 'srv-test',
    name: 'TestNAS',
    lanHost: '192.168.1.50',
    lanPort: 443,
    useTls: true,
    username: 'truenas_admin',
    defaultReadOnly: false,
  );
  return DashboardSnapshot(
    serverProfile: profile,
    endpoint: ResolvedEndpoint(
      type: ActiveEndpointType.lan,
      wsUri: Uri.parse('wss://192.168.1.50:443/api/current'),
      nativeWebUiUri: Uri.parse('https://192.168.1.50'),
      displayHost: '192.168.1.50:443',
    ),
    systemInfo: const SystemInfoDto(
      hostname: 'test-nas',
      version: 'TrueNAS-25.10.7',
      cpuModel: 'Test CPU',
      cores: 8,
      physMemBytes: 34359738368,
      uptimeSeconds: 86400,
    ),
    adapterName: 'v25',
    pools: pools,
    disks: disks,
    datasets: const [],
    alerts: alerts,
    localUsers: const [],
    fetchedAt: DateTime(2026, 12, 15, 12, 0),
  );
}

void main() {
  group('Pillar 2 — SystemHealthAggregator orthogonal semantics', () {
    test(
      'ONLINE 36% pool with Scrutiny-critical member keeps blue capacity ring & green ZFS tier while elevating overallHealth to critical',
      () {
        const diskSdd = DiskDto(
          name: 'sdd',
          serial: 'WD-CRIT-004',
          model: 'WDC WD80EFZZ',
          sizeBytes: 8000000000000,
          pool: 'tank',
          type: 'HDD',
          temperatureCelsius: 38,
        );
        const diskSdb = DiskDto(
          name: 'sdb',
          serial: 'WD-OK-001',
          model: 'WDC WD80EFZZ',
          sizeBytes: 8000000000000,
          pool: 'tank',
          type: 'HDD',
          temperatureCelsius: 35,
        );
        final poolSummary = PoolSummary(
          dto: const PoolDto(
            id: 1,
            name: 'tank',
            status: 'ONLINE',
            healthy: true,
            sizeBytes: 24000000000000,
            allocatedBytes: 8640000000000, // 36%
            freeBytes: 15360000000000,
            dataVdevs: [
              VdevTopologyDto(
                type: 'RAIDZ1',
                status: 'ONLINE',
                diskNames: ['sdb', 'sdd'],
                members: [
                  VdevDiskMemberDto(
                    guid: 'g1',
                    name: 'sdb1',
                    status: 'ONLINE',
                    diskName: 'sdb',
                  ),
                  VdevDiskMemberDto(
                    guid: 'g2',
                    name: 'sdd1',
                    status: 'ONLINE',
                    diskName: 'sdd',
                  ),
                ],
              ),
            ],
          ),
          guardrail: GuardrailAssessment(
            status: GuardrailStatus.standardEditable,
            reasons: const [],
            nativeWebUiUri: Uri.parse('https://192.168.1.50'),
          ),
        );
        final snap = _buildSnapshot(
          pools: [poolSummary],
          disks: const [diskSdb, diskSdd],
          alerts: const [], // TrueNAS alert.list is completely empty!
        );

        const sddScrutiny = ScrutinyDeviceSummaryDto(
          detailKey: 'wwn-sdd',
          wwn: '0x500004',
          deviceName: 'sdd',
          serialNumber: 'WD-CRIT-004',
          modelName: 'WDC WD80EFZZ',
          firmware: '81.0',
          protocol: 'ATA',
          deviceStatusBitmask: 2,
          powerOnHours: 19000,
          temperatureCelsius: 38,
        );
        final sddDetails = ScrutinySmartDetailsDto(
          summary: sddScrutiny,
          reallocatedSectors: 9,
          snapshotDate: DateTime(2026, 12, 15),
        );

        final report = const SystemHealthAggregator().evaluate(
          snapshot: snap,
          matchScrutinySummary: (dev, disk) =>
              disk?.serial == 'WD-CRIT-004' ? sddScrutiny : null,
          lookupScrutinyDetails: (sum) =>
              sum.detailKey == 'wwn-sdd' ? sddDetails : null,
        );

        // 1. Top overallHealth MUST escalate to critical!
        expect(report.overallHealth, OverallHealthLevel.critical);
        expect(report.criticalDiskCount, 1);
        expect(report.healthyDiskCount, 1);

        // 2. Pool verdict keeps capacity & ZFS ring strictly healthy (blue ring, green ONLINE!)
        final verdict = report.verdictForPool('tank')!;
        expect(verdict.capacityTier, PoolOrthogonalTier.healthy);
        expect(verdict.zfsPoolTier, PoolOrthogonalTier.healthy);
        expect(verdict.ringTier, PoolOrthogonalTier.healthy);
        expect(verdict.isRingAttention, isFalse);
        expect(verdict.isRingCritical, isFalse);

        // 3. Orthogonal drive badge counts reflect the 1 critical drive!
        expect(verdict.driveCriticalCount, 1);
        expect(verdict.driveAttentionCount, 0);
      },
    );

    test(
      'stripPartitionSuffix correlates nvme3n1p1 -> nvme3n1 and never matches REMOVED members by Linux letter',
      () {
        expect(
          SystemHealthAggregator.stripPartitionSuffix('nvme3n1p1'),
          'nvme3n1',
        );
        expect(SystemHealthAggregator.stripPartitionSuffix('sda2'), 'sda');
        expect(SystemHealthAggregator.stripPartitionSuffix('nvme0n1'), 'nvme0n1');

        const nvme3 = DiskDto(
          name: 'nvme3n1',
          serial: 'SN-NVME-3',
          model: 'WD SN850X',
          sizeBytes: 1000000000000,
          type: 'SSD',
          bus: 'NVMe',
        );
        const spareSde = DiskDto(
          name: 'sde',
          serial: 'DIFFERENT-SPARE-SN',
          model: 'Seagate Spare',
          sizeBytes: 8000000000000,
          type: 'HDD',
        );
        final byName = {'nvme3n1': nvme3, 'sde': spareSde};
        final bySerial = {
          'SN-NVME-3': nvme3,
          'DIFFERENT-SPARE-SN': spareSde,
        };

        final matchedNvme = SystemHealthAggregator.matchDiskForMember(
          member: const VdevDiskMemberDto(
            guid: 'g-cache',
            name: 'nvme3n1p1',
            status: 'ONLINE',
            diskName: 'nvme3n1p1',
          ),
          bySerial: bySerial,
          byName: byName,
        );
        expect(matchedNvme?.serial, 'SN-NVME-3');

        // REMOVED member must NOT match the unrelated live `sde` spare disk!
        final matchedRemoved = SystemHealthAggregator.matchDiskForMember(
          member: const VdevDiskMemberDto(
            guid: 'g-dead',
            name: 'sde1',
            status: 'REMOVED',
            diskName: 'sde',
          ),
          bySerial: bySerial,
          byName: byName,
        );
        expect(matchedRemoved, isNull);
      },
    );

    test(
      'escalates overallHealth from healthy to attention when a drive reports thermal warning',
      () {
        const hotHdd = DiskDto(
          name: 'sdb',
          serial: 'SN-HOT-HDD',
          model: 'WDC WD80EFZX',
          sizeBytes: 8000000000000,
          type: 'HDD',
          pool: 'tank',
          temperatureCelsius: 48,
        );
        final poolSummary = PoolSummary(
          dto: const PoolDto(
            id: 1,
            name: 'tank',
            status: 'ONLINE',
            healthy: true,
            sizeBytes: 8000000000000,
            allocatedBytes: 2400000000000,
            freeBytes: 5600000000000,
            dataVdevs: [
              VdevTopologyDto(
                type: 'STRIPE',
                status: 'ONLINE',
                diskNames: ['sdb'],
                members: [
                  VdevDiskMemberDto(
                    guid: 'g-sdb',
                    name: 'sdb1',
                    status: 'ONLINE',
                    diskName: 'sdb',
                  ),
                ],
              ),
            ],
          ),
          guardrail: GuardrailAssessment(
            status: GuardrailStatus.managed,
            reasons: const [],
            nativeWebUiUri: Uri.parse('https://192.168.1.50'),
          ),
        );
        final snap = _buildSnapshot(
          pools: [poolSummary],
          disks: const [hotHdd],
        );
        final report = const SystemHealthAggregator().evaluate(snapshot: snap);
        expect(report.overallHealth, OverallHealthLevel.attention);
        expect(report.attentionDiskCount, 1);
        expect(report.criticalDiskCount, 0);
      },
    );
  });

  group('Pillar 2 — ScrutinyViewModel lifecycle & strict serial matching', () {
    late EmbeddedDemoTrueNasServer demo;
    late SessionRepository repo;
    late InMemorySecureVaultService vault;

    setUp(() async {
      demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demo.start();
      vault = InMemorySecureVaultService();
      repo = SessionRepository(
        rpcClient: TrueNasRpcClient(),
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      await repo.connect(
        profile: NasServerProfile(
          id: 'demo-scrutiny-test',
          name: 'Demo',
          lanHost: '127.0.0.1',
          lanPort: demo.port,
          useTls: false,
          username: demo.validUsername,
          defaultReadOnly: false,
          isDemo: true,
        ),
        apiKey: demo.validApiKeys.first,
      );
    });

    tearDown(() async {
      await repo.disconnect();
      await demo.stop();
    });

    test(
      'strict serial-first matching NEVER falls back to /dev/sdX when disk has a non-empty serial',
      () async {
        const sdaOld = ScrutinyDeviceSummaryDto(
          detailKey: 'old-sda',
          wwn: '0x1',
          deviceName: 'sda',
          serialNumber: 'OLD-FAILING-SN',
          modelName: 'Old Drive',
          firmware: '1.0',
          protocol: 'ATA',
          deviceStatusBitmask: 3, // Failed!
        );
        final client = _ScriptedScrutinyClient(
          onFetchSummary: () async => const [sdaOld],
        );
        final vm = ScrutinyViewModel(
          sessionRepository: repo,
          clientOverride: client,
        );
        await vm.refreshSummary();

        // Different healthy disk now sitting at /dev/sda after reboot:
        const healthyNewSda = DiskDto(
          name: 'sda',
          serial: 'NEW-HEALTHY-SN',
          model: 'New Drive',
          sizeBytes: 8000000000000,
        );
        expect(
          vm.matchSummaryForDisk(deviceName: 'sda', disk: healthyNewSda),
          isNull,
        );

        // Matching by exact serial works:
        const matchingOld = DiskDto(
          name: 'sdz',
          serial: 'old-failing-sn',
          model: 'Old Drive',
          sizeBytes: 8000000000000,
        );
        expect(
          vm.matchSummaryForDisk(deviceName: 'sdz', disk: matchingOld)?.detailKey,
          'old-sda',
        );

        // Empty serial still allows device-name lookup:
        const noSerialSda = DiskDto(
          name: 'sda',
          serial: '',
          model: 'USB Bridge',
          sizeBytes: 4000000000000,
        );
        expect(
          vm.matchSummaryForDisk(deviceName: 'sda', disk: noSerialSda)?.detailKey,
          'old-sda',
        );
        vm.dispose();
      },
    );

    test(
      'single-flight lock deduplicates concurrent refreshSummary calls & exponential offline backoff skips rapid syncs',
      () async {
        var now = DateTime(2026, 12, 15, 12, 0, 0);
        final completer = Completer<List<ScrutinyDeviceSummaryDto>>();
        var failMode = false;
        final client = _ScriptedScrutinyClient(
          onFetchSummary: () {
            if (failMode) return Future.error(Exception('Connection refused'));
            return completer.future;
          },
        );
        final vm = ScrutinyViewModel(
          sessionRepository: repo,
          clientOverride: client,
          clock: () => now,
        );

        // Fire 5 concurrent calls -> strictly 1 HTTP call
        final futures = List.generate(5, (_) => vm.refreshSummary());
        await Future<void>.delayed(Duration.zero);
        expect(client.summaryCalls, 1);
        completer.complete(const []);
        await Future.wait(futures);
        expect(vm.isReachable, isTrue);

        // Now simulate offline failure + exponential backoff (60s cooldown)
        failMode = true;
        final okFail = await vm.refreshSummary(invalidateDetails: true);
        expect(okFail, isFalse);
        expect(client.summaryCalls, 2);
        expect(vm.consecutiveFailures, 1);
        expect(vm.nextRetryAfter, now.add(const Duration(seconds: 60)));

        // Sync within 30s cooldown -> skipped!
        now = now.add(const Duration(seconds: 30));
        await vm.syncForSnapshot(const []);
        expect(client.summaryCalls, 2);

        // Advance past 60s -> retries and doubles backoff to 120s
        now = now.add(const Duration(seconds: 35));
        await vm.syncForSnapshot(const []);
        expect(client.summaryCalls, 3);
        expect(vm.consecutiveFailures, 2);
        expect(vm.nextRetryAfter, now.add(const Duration(seconds: 120)));
        vm.dispose();
      },
    );

    test(
      'online 5-minute TTL automatically refreshes summary and invalidates stale SMART details',
      () async {
        var now = DateTime(2026, 12, 15, 12, 0, 0);
        var currentTemp = 36;
        const summary = ScrutinyDeviceSummaryDto(
          detailKey: 'k-1',
          wwn: '0x1',
          deviceName: 'sdb',
          serialNumber: 'SN-1',
          modelName: 'WD Red',
          firmware: '1.0',
          protocol: 'ATA',
          deviceStatusBitmask: 0,
        );
        final client = _ScriptedScrutinyClient(
          onFetchSummary: () async => const [summary],
          onFetchDetails: (s) async => ScrutinySmartDetailsDto(
            summary: s,
            temperatureCelsius: currentTemp,
            snapshotDate: now,
          ),
        );
        final vm = ScrutinyViewModel(
          sessionRepository: repo,
          clientOverride: client,
          syncTtl: const Duration(minutes: 5),
          clock: () => now,
        );

        await vm.syncForSnapshot(const []);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(vm.cachedDetailsFor(summary)?.temperatureCelsius, 36);
        expect(client.summaryCalls, 1);

        // 2 minutes later: within TTL -> no network call
        now = now.add(const Duration(minutes: 2));
        currentTemp = 54;
        await vm.syncForSnapshot(const []);
        expect(client.summaryCalls, 1);

        // 6 minutes later: TTL expired -> refreshes summary AND details!
        now = now.add(const Duration(minutes: 4));
        await vm.syncForSnapshot(const []);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(client.summaryCalls, 2);
        expect(vm.cachedDetailsFor(summary)?.temperatureCelsius, 54);
        vm.dispose();
      },
    );

    test(
      'Demo server includes nvme1n1, nvme2n1, and nvme3n1 with full capacity & thermal metadata',
      () async {
        final storage = StorageAndSpacesRepository(sessionRepository: repo);
        final apps = AppsAndCatalogRepository(sessionRepository: repo, storageRepository: storage);
        final snapRepo = DashboardSnapshotRepository(sessionRepository: repo, storageRepository: storage, appsRepository: apps);
        final snap = await snapRepo.fetchDashboardSnapshot();
        final byName = {for (final d in snap.physicalDisks) d.name: d};
        for (final name in ['nvme0n1', 'nvme1n1', 'nvme2n1', 'nvme3n1']) {
          expect(byName[name], isNotNull, reason: 'Missing demo disk $name');
        expect(byName[name]!.sizeBytes, greaterThan(0));
        expect(byName[name]!.temperatureCelsius, isNotNull);
      }
    });

    test(
      'self-signed HTTPS UntrustedCertificateException surfaces TOFU challenge and pins on accept',
      () async {
        var accepted = false;
        final fakeCert = TofuCertificateInfo(
          host: 'scrutiny.home.arpa',
          port: 8443,
          sha256Fingerprint: 'AA:BB:CC:DD',
          subject: 'CN=scrutiny.home.arpa',
          issuer: 'CN=scrutiny.home.arpa',
          startValidity: DateTime(2026, 1, 1),
          endValidity: DateTime(2027, 1, 1),
        );
        final client = _ScriptedScrutinyClient(
          onFetchSummary: () async {
            if (!accepted) {
              accepted = true;
              throw UntrustedCertificateException(
                fakeCert,
                wsUri: Uri.parse('https://scrutiny.home.arpa:8443/api/summary'),
              );
            }
            return const [];
          },
        );
        final vm = ScrutinyViewModel(
          sessionRepository: repo,
          clientOverride: client,
        );
        final okFirst = await vm.refreshSummary();
        expect(okFirst, isFalse);
        expect(vm.pendingCertChallenge?.sha256Fingerprint, 'AA:BB:CC:DD');

        final okSecond = await vm.acceptPendingCertificateAndRetry();
        expect(okSecond, isTrue);
        expect(vm.pendingCertChallenge, isNull);
        final pinned = await vault.getPinnedFingerprint('scrutiny.home.arpa:8443');
        expect(pinned, 'AA:BB:CC:DD');
        vm.dispose();
      },
    );
  });
}
