import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/repositories/dashboard_snapshot_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

/// Bidirectional wire-contract parity gate (Root Cause #1 immunity).
///
/// Enforces TWO permanent invariants against real captured TrueNAS 25.10.7 wire
/// fixtures (`test/fixtures/truenas_25_10_wire_fixtures.json`):
///   1. Production DTOs and `TrueNasAdapterV25` parsers accurately handle real
///      TrueNAS 25.10.7 response shapes (Map container_ids, unit-less
///      reporting.get_data with Kilobits/s in reporting.graphs, multi-NIC
///      active selection, exported_zpool in disk.details['used'], etc.).
///   2. `EmbeddedDemoTrueNasServer` emits isomorphic wire shapes & ZFS error
///      contracts so Demo tests can NEVER mask real TrueNAS schema bugs again.
void main() {
  late Map<String, dynamic> responses;

  setUpAll(() {
    final file = File('test/fixtures/truenas_25_10_wire_fixtures.json');
    expect(file.existsSync(), isTrue);
    final decoded =
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    responses = decoded['responses'] as Map<String, dynamic>;
  });

  group('Part 1: Production Parsers vs Real TrueNAS 25.10.7 Wire Fixtures', () {
    test('app.container_ids parses real TrueNAS 25.10 JSON Map shape', () {
      final raw = responses['app.container_ids'];
      expect(raw, isA<Map>());
      final ids = AppsAndCatalogRepository.parseAppContainerIds(raw);
      expect(
        ids,
        ['6662ddcc0000111122223333444455556662ddcc000011112222333344445555'],
      );
    });

    test('reporting.graphs + reporting.get_data scales Kilobits/s by 125x and picks active NIC', () {
      final meta = DashboardSnapshotRepository.parseReportingGraphsMetadata(
        responses['reporting.graphs'],
      );
      expect(meta.units['interface'], 'Kilobits/s');
      expect(meta.units['memory'], 'Bytes');
      expect(meta.units['arcsize'], 'bytes');
      expect(meta.physicalIfaces, containsAll(['enp0s4', 'enp0s5']));

      final populated = responses['reporting.get_data.populated'] as List;
      // Confirm fixture truly omits inline `units` (real TrueNAS 25.10 behavior).
      for (final series in populated.whereType<Map>()) {
        expect(series.containsKey('units'), isFalse);
      }

      const physMem = 4112000000; // ~3.83 GiB
      final pulse = SystemMetricsPulseDto.fromReportingData(
        populated,
        loadAvg: const [0.12, 0.08, 0.05],
        physMemBytes: physMem,
        graphUnits: meta.units,
      );

      // Must select busy enp0s4 (not idle enp0s5 listed first!)
      expect(pulse.interfaceName, 'enp0s4');
      // 90.58 kbit/s * 125 = 11322.5 B/s; 1033.15 kbit/s * 125 = 129143.75 B/s
      expect(pulse.netRxBytesPerSec, closeTo(90.58 * 125.0, 0.01));
      expect(pulse.netTxBytesPerSec, closeTo(1033.15 * 125.0, 0.01));
      expect(pulse.memUsedBytes, physMem - 2448962000);
      expect(pulse.memArcBytes, 263837100);
      expect(pulse.currentCpuPercent, closeTo(14.0, 0.1));

      // Verify small byte ARC (< 2 MiB) is NOT falsely multiplied by 1 MiB when
      // `vertical_label` explicitly says `bytes`.
      final tinyArcPulse = SystemMetricsPulseDto.fromReportingData(
        [
          {
            'name': 'arcsize',
            'legend': ['time', 'arc_size'],
            'data': [
              [1796800860, 1500000.0], // 1.5 MB in raw bytes
            ],
          },
        ],
        loadAvg: const [],
        physMemBytes: 16 * 1024 * 1024 * 1024,
        graphUnits: meta.units,
      );
      expect(tinyArcPulse.memArcBytes, 1500000);
    });

    test('reporting.get_data handles cold-boot empty cpu/memory series gracefully', () {
      final meta = DashboardSnapshotRepository.parseReportingGraphsMetadata(
        responses['reporting.graphs'],
      );
      final rawCold = responses['reporting.get_data'] as List;
      final pulse = SystemMetricsPulseDto.fromReportingData(
        rawCold,
        loadAvg: const [0.1, 0.1, 0.1],
        physMemBytes: 0,
        graphUnits: meta.units,
      );
      expect(pulse.interfaceName, 'enp0s4');
      expect(pulse.netRxBytesPerSec, greaterThan(10000));
    });

    test('filesystem.listdir real shape parses entries without mtime', () {
      final raw = responses['filesystem.listdir.populated'] as List;
      final entries = raw
          .whereType<Map<String, dynamic>>()
          .map(FileEntryDto.fromJson)
          .toList();
      expect(entries.length, 2);
      expect(entries[0].name, '2026全家福旅行');
      expect(entries[0].isDirectory, isTrue);
      expect(entries[0].mtime, isNull);
      expect(entries[1].name, 'cover.jpg');
      expect(entries[1].sizeBytes, 3145728);
      expect(entries[1].mtime, isNull);
    });

    test('app.query Custom Compose deduplicates IPv4/IPv6 ports and selects Web port', () {
      final rawApps = responses['app.query.custom_compose'] as List;
      final app = InstalledAppDto.fromJson(
        rawApps.first as Map<String, dynamic>,
      );
      expect(app.portals, isEmpty);
      expect(app.usedPorts, [8384, 22000]);
      expect(app.preferredWebPort, 8384);
    });

    test('pool.query degraded fixture preserves unavail_disk serial PD-HDD4G-03', () {
      final rawPools = responses['pool.query.degraded'] as List;
      final pools = rawPools
          .whereType<Map<String, dynamic>>()
          .map(PoolDto.fromJson)
          .toList();
      final tank = pools.firstWhere((p) => p.name == 'tank');
      expect(tank.status, 'DEGRADED');
      expect(tank.faultyMembers, isNotEmpty);
      expect(tank.faultyMembers.first.unavailDisk?.serial, 'PD-HDD4G-03');
    });

    test('disk.details exported_zpool sample exposes salvageable disk metadata', () {
      final sample =
          responses['disk.details.exported_zpool_sample'] as Map<String, dynamic>;
      final used = sample['used'] as List;
      final salvaged = used
          .whereType<Map<String, dynamic>>()
          .map(DiskDto.fromJson)
          .where((d) => d.hasExportedZpool)
          .toList();
      expect(salvaged.map((d) => d.name), ['sde']);
      expect(salvaged.first.exportedZpool, 'old_salvage_pool');
    });

    test('v0.6 app.available & catalog.get_app_details real fixtures parse cleanly', () {
      final rawAvail = responses['app.available'] as List;
      final apps = rawAvail
          .whereType<Map<String, dynamic>>()
          .map(CatalogAppSummaryDto.fromJson)
          .toList();
      expect(apps.length, greaterThanOrEqualTo(5));
      expect(apps.map((a) => a.name), containsAll(['jellyfin', 'qbittorrent', 'immich']));

      final detailsMap =
          responses['catalog.get_app_details'] as Map<String, dynamic>;
      for (final key in const ['jellyfin', 'qbittorrent', 'immich']) {
        final dto = CatalogAppDetailsDto.fromJson(
          detailsMap[key] as Map<String, dynamic>,
        );
        expect(dto.summary.name, key);
        expect(dto.latestVersionKey, isNotEmpty);
        expect(dto.questions.map((q) => q.variable), containsAll(['TZ', 'network', 'storage']));
        expect(dto.defaultValues, containsPair('TZ', isA<String>()));
      }
    });

    test('v0.6 filesystem.stat real fixture parses cleanly', () {
      final stat = FileStatDto.fromJson(
        responses['filesystem.stat'] as Map<String, dynamic>,
      );
      expect(stat.isFile, isTrue);
      expect(stat.realpath, '/mnt/tank/photos/v06_cap_dir/hello.txt');
      expect(stat.sizeBytes, 49);
      expect(stat.hasAcl, isTrue);
    });

    test('v0.6.1 pool.snapshot.delete real fixture returns bool true and clears snapshot', () {
      final snapDel = responses['pool.snapshot.delete'] as Map<String, dynamic>;
      expect(snapDel['request_params'], ['tank/photos@pooldeck-phase0-probe']);
      expect(snapDel['result'], isTrue);
      expect(snapDel['remaining_after_delete'], isEmpty);
    });
  });

  group('Part 2: EmbeddedDemoTrueNasServer Wire Parity vs Real TrueNAS 25.10.7', () {
    late EmbeddedDemoTrueNasServer demo;
    late TrueNasRpcClient rpc;

    setUp(() async {
      demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demo.start();
      rpc = TrueNasRpcClient();
      await rpc.connect(demo.wsUri);
      await rpc.call('auth.login_with_api_key', ['1-demo-pooldeck-key']);
    });

    tearDown(() async {
      await rpc.disconnect();
      await rpc.dispose();
      await demo.stop();
    });

    test('Demo emits isomorphic shapes for container_ids, reporting, listdir, disk.details, and dataset delete', () async {
      // 1. app.container_ids MUST be a Map (matching real TrueNAS 25.10.7)
      final rawContainers = await rpc.call('app.container_ids', ['jellyfin']);
      expect(rawContainers, isA<Map>());
      expect(AppsAndCatalogRepository.parseAppContainerIds(rawContainers), isNotEmpty);

      // 2. reporting.graphs MUST include vertical_label & multi-NIC identifiers
      final rawGraphs = await rpc.call('reporting.graphs') as List;
      final meta = DashboardSnapshotRepository.parseReportingGraphsMetadata(rawGraphs);
      expect(meta.units['interface'], 'Kilobits/s');
      expect(meta.units['memory'], 'Bytes');
      expect(meta.units['arcsize'], 'bytes');
      expect(meta.physicalIfaces.length, greaterThanOrEqualTo(2));

      // 3. reporting.get_data MUST NOT invent inline `units` field
      final rawData = await rpc.call('reporting.get_data', [
        [
          {'name': 'cpu'},
          {'name': 'memory'},
          {'name': 'arcsize'},
          for (final id in meta.physicalIfaces)
            {'name': 'interface', 'identifier': id},
        ],
        {'unit': 'HOUR', 'page': 1, 'aggregate': false},
      ]) as List;
      for (final s in rawData.whereType<Map>()) {
        expect(
          s.containsKey('units'),
          isFalse,
          reason: 'Real TrueNAS 25.10 reporting.get_data omits inline `units`',
        );
      }

      // 4. SnapshotRepository end-to-end picks active NIC (enp1s0, ~18.4 MB/s rx) over idle enp0s5
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
      );
      await bundle.session.connect(
        profile: NasServerProfile(
          id: 'wire-parity-1',
          name: 'Wire Parity',
          lanHost: '127.0.0.1',
          lanPort: demo.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
      );
      final sysInfo = await bundle.snapshot.fetchSystemInfo();
      final pulse = (await bundle.snapshot.fetchSystemPulse())!.withSystemInfo(sysInfo);
      expect(pulse.interfaceName, 'enp1s0');
      expect(pulse.netRxBytesPerSec, closeTo(18400000.0, 1000.0));
      expect(pulse.netTxBytesPerSec, closeTo(6100000.0, 1000.0));

      // 5. filesystem.listdir MUST NOT invent `mtime`
      final rawDir = await rpc.call(
        'filesystem.listdir',
        ['/mnt/tank/photos', const [], {'limit': 50}],
      ) as List;
      for (final entry in rawDir.whereType<Map>()) {
        expect(
          entry.containsKey('mtime'),
          isFalse,
          reason: 'Real TrueNAS 25.10 filesystem.listdir does not emit mtime',
        );
      }

      // 6. disk.details returns both `used` and `unused` lists
      final rawDiskDetails = await rpc.call('disk.details') as Map;
      expect(rawDiskDetails['used'], isA<List>());
      expect(rawDiskDetails['unused'], isA<List>());

      // 7. pool.dataset.delete(recursive: false) MUST fail when snapshots exist
      await rpc.call('pool.snapshot.create', [
        {'dataset': 'tank/photos', 'name': 'parity-guard-snap'},
      ]);
      await expectLater(
        () => rpc.call('pool.dataset.delete', [
          'tank/photos',
          {'recursive': false, 'force': false},
        ]),
        throwsA(isA<TrueNasRpcException>()),
      );
    });

    test('v0.6 Demo parity: Official Catalog, lifecycle, live container logs, and mkdir/upload/download round-trip', () async {
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
      );
      await bundle.session.connect(
        profile: NasServerProfile(
          id: 'wire-parity-2',
          name: 'Wire Parity 2',
          lanHost: '127.0.0.1',
          lanPort: demo.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
      );

      // 1. Official Catalog browse & details
      final cats = await bundle.apps.fetchAppCategories();
      expect(cats, isNotEmpty);
      final avail = await bundle.apps.fetchCatalogApps();
      expect(avail.map((a) => a.name), containsAll(['immich', 'jellyfin', 'qbittorrent']));
      final details = await bundle.apps.fetchCatalogAppDetails(
        appName: 'immich',
        train: 'community',
      );
      expect(details.summary.train, equals('community'));
      expect(details.questions.map((q) => q.variable), contains('immich'));
      expect(details.defaultValues['network'], isA<Map>());

      // 2. Official catalog app create -> upgrade_summary -> rollback -> convert_to_custom
      final createJobs = await bundle.apps
          .installCatalogApp(
            appName: 'qb-official',
            catalogApp: 'qbittorrent',
            train: 'community',
            values: {
              'TZ': 'Asia/Shanghai',
              'network': {
                'web_port': {'bind_mode': 'published', 'port_number': 30024},
              },
            },
          )
          .toList();
      expect(createJobs.last.isSuccess, isTrue);

      final summary = await bundle.apps.fetchAppUpgradeSummary('qb-official');
      expect(summary, isNotNull);
      expect(summary!.upgradeVersion, isNotEmpty);

      final rollbacks = await bundle.apps.fetchAppRollbackVersions('qb-official');
      expect(rollbacks, isNotEmpty);
      final rbJobs = await bundle.apps
          .rollbackApp(appName: 'qb-official', appVersion: rollbacks.first)
          .toList();
      expect(rbJobs.last.isSuccess, isTrue);

      final convJobs = await bundle.apps.convertAppToCustom('qb-official').toList();
      expect(convJobs.last.isSuccess, isTrue);
      final afterApps = await bundle.apps.fetchInstalledApps();
      final converted = afterApps.firstWhere((a) => a.name == 'qb-official');
      expect(converted.customApp, isTrue);

      // 3. app.outdated_docker_images requires [app_name] (parity with real TrueNAS 25.10!)
      await expectLater(
        () => rpc.call('app.outdated_docker_images', const []),
        throwsA(isA<TrueNasRpcException>()),
      );
      final outdatedBefore = await bundle.apps.fetchOutdatedAppImages('jellyfin');
      expect(outdatedBefore, isNotEmpty);
      final pullJobs = await bundle.apps.pullAppImagesAndRedeploy('jellyfin', redeploy: true).toList();
      expect(pullJobs.last.isSuccess, isTrue);
      final outdatedAfter = await bundle.apps.fetchOutdatedAppImages('jellyfin');
      expect(outdatedAfter, isEmpty);

      // 4. Container list + live log follow stream
      final containers = await bundle.apps.fetchAppContainers('jellyfin');
      expect(containers, isNotEmpty);
      final logLines = await bundle.apps
          .subscribeContainerLogs(
            appName: 'jellyfin',
            containerId: containers.first.id,
          )
          .take(2)
          .toList()
          .timeout(const Duration(seconds: 3));
      expect(logLines.length, 2);
      expect(logLines.first.data, isNotEmpty);

      // 5. filesystem.mkdir requires dict arg (parity with real TrueNAS 25.10!)
      await expectLater(
        () => rpc.call('filesystem.mkdir', ['/mnt/tank/photos/bad_string_arg']),
        throwsA(isA<TrueNasRpcException>()),
      );
      await bundle.files.mkdirInSpace(
        parentPath: '/mnt/tank/photos',
        folderName: 'v06_parity_dir',
        rootBoundary: '/mnt/tank/photos',
      );

      // 6. HTTP /_upload (filesystem.put) + filesystem.stat + core.download(filesystem.get)
      final httpClient = HttpClient();
      try {
        final boundary = '----PoolDeckParityBoundary';
        final sampleContent = 'Hello v0.6 parity round-trip! 中文验证';
        final metaJson = jsonEncode({
          'method': 'filesystem.put',
          'params': ['/mnt/tank/photos/v06_parity_dir/note.txt', const <String, dynamic>{}],
        });
        final bodyStr = '--$boundary\r\n'
            'Content-Disposition: form-data; name="data"\r\n\r\n'
            '$metaJson\r\n'
            '--$boundary\r\n'
            'Content-Disposition: form-data; name="file"; filename="note.txt"\r\n'
            'Content-Type: application/octet-stream\r\n\r\n'
            '$sampleContent\r\n'
            '--$boundary--\r\n';
        final upReq = await httpClient.postUrl(
          Uri.parse('http://127.0.0.1:${demo.port}/_upload'),
        );
        upReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer 1-demo-pooldeck-key');
        upReq.headers.set(
          HttpHeaders.contentTypeHeader,
          'multipart/form-data; boundary=$boundary',
        );
        upReq.add(utf8.encode(bodyStr));
        final upRes = await upReq.close();
        expect(upRes.statusCode, 200);
        final upBody = jsonDecode(await utf8.decoder.bind(upRes).join()) as Map;
        expect(upBody['job_id'], isA<int>());

        final stat = await bundle.files.statPath('/mnt/tank/photos/v06_parity_dir/note.txt');
        expect(stat.isFile, isTrue);
        expect(stat.sizeBytes, utf8.encode(sampleContent).length);

        final downloadedBytes = await bundle.files.downloadSpaceFileBytes(
          remotePath: '/mnt/tank/photos/v06_parity_dir/note.txt',
          filename: 'note.txt',
          rootBoundary: '/mnt/tank/photos',
        );
        expect(utf8.decode(downloadedBytes), sampleContent);
      } finally {
        httpClient.close(force: true);
      }

      // 7. v0.6.1 pool.snapshot.delete Demo parity (create -> delete -> absent + missing throws)
      final createdSnap = await bundle.storage.timeMachine.createManualSnapshot(
        dataset: 'tank/photos',
        name: 'v061-delete-parity',
      );
      expect(createdSnap.id, 'tank/photos@v061-delete-parity');
      final beforeDelete = await bundle.storage.timeMachine.fetchSnapshots(dataset: 'tank/photos');
      expect(beforeDelete.map((s) => s.id), contains(createdSnap.id));

      await bundle.storage.timeMachine.deleteSnapshot(createdSnap.id);
      final afterDelete = await bundle.storage.timeMachine.fetchSnapshots(dataset: 'tank/photos');
      expect(afterDelete.map((s) => s.id), isNot(contains(createdSnap.id)));

      await expectLater(
        () => bundle.storage.timeMachine.deleteSnapshot(createdSnap.id),
        throwsA(isA<TrueNasRpcException>()),
      );
    });
  });

  group('Part 3 (v1.4.1): Sanitized Real-World Edge & TrueNAS 27.0 Chaos Payloads', () {
    test('Parses subdirectory SMB shares under a parent dataset, nullable VM domain_state & ARC-heavy memory safely', () {
      // Subdirectory SMB shares pointing inside `/mnt/BigPool/SubFolder` (no child dataset)
      final subShare = SmbShareDto.fromJson({
        'id': 99,
        'name': 'SubFolderShare',
        'path': '/mnt/BigPool/SubFolder',
        'comment': '',
        'enabled': true,
        'purpose': 'DEFAULT_SHARE',
      });
      expect(subShare.path, '/mnt/BigPool/SubFolder');
      expect(subShare.name, 'SubFolderShare');

      // VM with null domain_state & missing optional fields (real TrueNAS 25.10/27.0 shape)
      final vm = VirtualMachineDto.fromJson({
        'id': 4,
        'name': 'win-lab',
        'vcpus': 4,
        'memory': 4096,
        'status': {'state': 'RUNNING', 'pid': 2410, 'domain_state': null},
        'devices': null,
      });
      expect(vm.isRunning, isTrue);
      expect(vm.devices, isEmpty);

      // ARC-heavy server (>60% RAM in ZFS ARC) preserves exact 3-way partition
      const phys = 32 * 1024 * 1024 * 1024;
      const free = 4 * 1024 * 1024 * 1024;
      const arc = 22 * 1024 * 1024 * 1024;
      const pulse = SystemMetricsPulseDto(
        memTotalBytes: phys,
        memAvailableBytes: free,
        memUsedBytes: phys - free,
        memArcBytes: arc,
      );
      final b = pulse.resolveMemoryBreakdown(phys);
      expect(b.servicesBytes, 6 * 1024 * 1024 * 1024);
      expect(b.arcBytes, arc);
      expect(b.freeBytes, free);
      expect(b.servicesBytes + b.arcBytes + b.freeBytes, phys);
    });

    test('Parses TrueNAS 27.0 user_properties.comments, smb.status, container.query & sharing.s3.query shapes', () {
      final ds27 = DatasetDto.fromJson({
        'id': 'tank/media',
        'name': 'tank/media',
        'pool': 'tank',
        'type': 'FILESYSTEM',
        'mountpoint': '/mnt/tank/media',
        'tier': null,
        'user_properties': {
          'comments': {'value': '[PoolDeck] Media Library'},
        },
      });
      expect(ds27.comments, '[PoolDeck] Media Library');

      final sess = SmbLiveSessionDto.fromJson({
        'session_id': '12345',
        'username': 'alice',
        'remote_machine': '192.0.2.55',
        'hostname': 'macbook',
        'encryption': {'cipher': 'AES-256-GCM'},
      });
      expect(sess.username, 'alice');
      expect(sess.remoteMachine, '192.0.2.55');

      final lxc = LxcContainerDto.fromJson({
        'id': 2,
        'uuid': 'lxc-uuid-2',
        'name': 'caddy-edge',
        'memory': 512,
        'autostart': true,
        'status': {'state': 'RUNNING', 'pid': 8812, 'domain_state': null},
        'devices': [
          {
            'id': 1,
            'dtype': 'FILESYSTEM',
            'source': '/mnt/tank/caddy',
            'target': '/etc/caddy',
            'readonly': false,
          },
        ],
      });
      expect(lxc.isRunning, isTrue);
      expect(lxc.devices.single.dtype, 'FILESYSTEM');

      final s3 = S3BucketDto.fromJson({
        'id': 3,
        'name': 'backups-2026',
        'dataset': 'tank/s3/backups-2026',
        'layout': 'BUCKET',
        'owner': 'apps',
        'enabled': true,
        'grants': [
          {'principal_type': 'USER', 'xid': 568, 'access': 'READ_WRITE'},
        ],
      });
      expect(s3.name, 'backups-2026');
      expect(s3.grants.single.access, 'READ_WRITE');
    });
  });
}
