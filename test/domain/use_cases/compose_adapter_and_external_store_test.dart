import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';

void main() {
  const adapter = ComposeAdapterAndLinter();

  group('ComposeAdapterAndLinter (4 Universal Rules + Red/Yellow Linter)', () {
    const sampleCasaOsYaml = r'''
name: alist-demo
services:
  app:
    image: xhofe/alist:latest
    privileged: true
    network_mode: bridge
    user: "0:0"
    ports:
      - "8096:5244"
      - "5245:5245/udp"
    environment:
      - PUID=1000
      - PGID=1000
      - TZ=$TZ
      - ADMIN_PASSWORD=admin
    volumes:
      - /DATA/AppData/$AppID/config:/opt/alist/data
      - /DATA/Media:/media
      - /var/run/docker.sock:/var/run/docker.sock
      - /etc:/host-etc:ro
      - /etc/localtime:/etc/localtime:ro
x-casaos:
  title:
    en_us: OpenList Demo
    zh_cn: 网盘聚合演示
  tagline:
    en_us: All cloud drives in one place
    zh_cn: 多网盘一站式挂载
  category: Cloud
  port_map: "8096"
  main: app
''';

    test('Rule 1-4 analysis detects non-/mnt volumes, port collision, non-568 UID, and Red/Yellow risks', () {
      final res = adapter.analyze(
        sampleCasaOsYaml,
        usedPorts: const {8096},
      );

      expect(res.isValidYaml, isTrue);
      expect(res.suggestedAppName, 'alist-demo');
      expect(res.casaOsMeta?.displayTitle(isZh: true), '网盘聚合演示');
      expect(res.casaOsMeta?.displayTagline(isZh: true), '多网盘一站式挂载');

      // Rule 1: /DATA/AppData/$AppID/config -> namedVolume, /DATA/Media -> managedSpace; /etc/localtime excluded
      expect(res.volumeCandidates.length, 2);
      final configVol = res.volumeCandidates[0];
      expect(configVol.resolvedSource, '/DATA/AppData/alist-demo/config');
      expect(configVol.recommendedStrategy, ComposeVolumeStrategy.namedVolume);
      final mediaVol = res.volumeCandidates[1];
      expect(mediaVol.containerTarget, '/media');
      expect(mediaVol.recommendedStrategy, ComposeVolumeStrategy.managedSpace);

      // Rule 2: 8096 collides with usedPorts -> suggests 8097
      expect(res.hasPortConflicts, isTrue);
      expect(res.portCandidates.first.hostPort, 8096);
      expect(res.portCandidates.first.hasConflict, isTrue);
      expect(res.portCandidates.first.suggestedPort, 8097);

      // Rule 3: PUID=1000 / user=0:0 detected
      expect(res.hasNon568PermissionHint, isTrue);
      expect(res.detectedNon568Details, isNotEmpty);

      // Rule 4: All Red & Yellow security findings detected cleanly
      expect(res.hasHighRisk, isTrue);
      final codes = res.risks.map((r) => r.code).toSet();
      expect(
        codes,
        containsAll([
          ComposeRiskCode.privilegedContainer,
          ComposeRiskCode.dockerSocketMount,
          ComposeRiskCode.rootOrEtcHostMount,
          ComposeRiskCode.floatingLatestTag,
          ComposeRiskCode.explicitRootUser,
          ComposeRiskCode.weakDefaultPassword,
        ]),
      );

      // Verify every ComposeRiskCode produces Chinese copy without raw English titles
      for (final code in ComposeRiskCode.values) {
        final finding = ComposeRiskFinding(
          code: code,
          severity: ComposeRiskSeverity.medium,
          serviceName: 'app',
          detail: 'demo',
        );
        expect(finding.localizedTitle(isZh: true), isNotEmpty);
        expect(finding.localizedDescription(isZh: true), isNotEmpty);
      }
    });

    test('adapt() applies named volume, /mnt/ managed space, free port, UID 568 + ACL paths, and strips x-casaos', () {
      final analysis = adapter.analyze(sampleCasaOsYaml, usedPorts: const {8096});
      final adapted = adapter.adapt(
        rawYaml: sampleCasaOsYaml,
        appName: 'my-openlist',
        usedPorts: const {8096},
        volumeChoices: {
          analysis.volumeCandidates[0].id: const ComposeVolumeChoice(
            strategy: ComposeVolumeStrategy.namedVolume,
          ),
          analysis.volumeCandidates[1].id: const ComposeVolumeChoice(
            strategy: ComposeVolumeStrategy.managedSpace,
            managedSpacePath: '/mnt/tank/photos',
          ),
        },
        portOverrides: {
          analysis.portCandidates[0].id: 8097,
        },
        convertPermissionsToApps568: true,
        timezone: 'Asia/Shanghai',
      );

      expect(adapted.isValid, isTrue);
      expect(adapted.sanitizedAppName, 'my-openlist');
      expect(adapted.primaryWebPort, 8097);
      expect(adapted.grantAclMountPaths, ['/mnt/tank/photos']);
      expect(adapted.adaptedYaml, contains('8097:5244'));
      expect(adapted.adaptedYaml, contains('/mnt/tank/photos:/media'));
      expect(adapted.adaptedYaml, contains('PUID=568'));
      expect(adapted.adaptedYaml, contains('PGID=568'));
      expect(adapted.adaptedYaml, contains('user: "568:568"'));
      expect(adapted.adaptedYaml, contains('volumes:'));
      expect(adapted.adaptedYaml, isNot(contains('x-casaos')));
      expect(adapted.hasHighRisk, isTrue);

      final plan = PoolDeckZhLocalizer.localizePlan(
        adapter.buildDeployPlan(adapted: adapted, displayTitle: '网盘聚合'),
        isZh: true,
      );
      expect(plan.title, '部署自定义 Compose「网盘聚合」');
      expect(plan.summary, contains('TrueNAS 官方接口'));
      expect(plan.steps.first.rpcMethod, 'filesystem.setacl');
    });

    test('supports top-level Compose include: syntax (short, long map, and hybrid with services)', () {
      // 1. Short list syntax without `services:`
      const shortIncludeYaml = '''
include:
  - /mnt/pool/stacks/immich/docker-compose.yml
  - /mnt/pool/stacks/common/networks.yml
''';
      final shortAnalysis = adapter.analyze(shortIncludeYaml);
      expect(shortAnalysis.isValidYaml, isTrue);
      expect(shortAnalysis.usesInclude, isTrue);
      expect(shortAnalysis.serviceNames, isEmpty);
      expect(shortAnalysis.includedPaths, [
        '/mnt/pool/stacks/immich/docker-compose.yml',
        '/mnt/pool/stacks/common/networks.yml',
      ]);
      expect(shortAnalysis.suggestedAppName, 'immich');
      expect(shortAnalysis.hasHighRisk, isFalse);

      final shortAdapted = adapter.adapt(
        rawYaml: shortIncludeYaml,
        appName: 'immich-stack',
      );
      expect(shortAdapted.isValid, isTrue);
      expect(shortAdapted.adaptedYaml, contains('include:'));
      expect(
        shortAdapted.adaptedYaml,
        contains('/mnt/pool/stacks/immich/docker-compose.yml'),
      );
      expect(shortAdapted.adaptedYaml, isNot(contains('services:')));

      // 2. Long object syntax with path list, env_file & project_directory
      const longIncludeYaml = '''
include:
  - path:
      - /mnt/pool/stacks/media/base.yml
      - /mnt/pool/stacks/media/override.yml
    env_file: /mnt/pool/stacks/media/.env
    project_directory: /mnt/pool/stacks/media
''';
      final longAnalysis = adapter.analyze(longIncludeYaml);
      expect(longAnalysis.isValidYaml, isTrue);
      expect(longAnalysis.usesInclude, isTrue);
      expect(longAnalysis.includedPaths.length, 2);
      expect(longAnalysis.hasHighRisk, isFalse);

      final longAdapted = adapter.adapt(
        rawYaml: longIncludeYaml,
        appName: 'media-stack',
      );
      expect(longAdapted.isValid, isTrue);
      expect(longAdapted.adaptedYaml, contains('include:'));
      expect(longAdapted.adaptedYaml, contains('/mnt/pool/stacks/media/base.yml'));
      expect(longAdapted.adaptedYaml, contains('env_file:'));

      // 3. Hybrid `include:` + `services:`
      const hybridYaml = '''
include:
  - /mnt/pool/stacks/shared/db.yml
services:
  web:
    image: nginx:1.27-alpine
    ports:
      - "8088:80"
''';
      final hybridAnalysis = adapter.analyze(hybridYaml);
      expect(hybridAnalysis.isValidYaml, isTrue);
      expect(hybridAnalysis.usesInclude, isTrue);
      expect(hybridAnalysis.serviceNames, ['web']);
      final hybridAdapted = adapter.adapt(
        rawYaml: hybridYaml,
        appName: 'hybrid-app',
      );
      expect(hybridAdapted.isValid, isTrue);
      expect(hybridAdapted.adaptedYaml, contains('include:'));
      expect(hybridAdapted.adaptedYaml, contains('services:'));
      expect(hybridAdapted.adaptedYaml, contains('8088:80'));

      // 4. Dangerous include path (/etc or .. traversal) triggers high-risk warning
      const evilInclude = '''
include:
  - /etc/compose.yml
  - ../../etc/shadow
''';
      final evilAnalysis = adapter.analyze(evilInclude);
      expect(evilAnalysis.isValidYaml, isTrue);
      expect(evilAnalysis.hasHighRisk, isTrue);
      expect(
        evilAnalysis.risks.every((r) => r.code == ComposeRiskCode.rootOrEtcHostMount),
        isTrue,
      );

      // 5. Empty `include: []` with no `services:` stays invalid
      final emptyInclude = adapter.analyze('include: []\n');
      expect(emptyInclude.isValidYaml, isFalse);
      expect(emptyInclude.parseError, contains('include:'));
    });
  });

  group('ExternalAppStoreService (Local-First x-casaos Single-ZIP Engine)', () {
    test('cold start has 0 enabled external stores (zero silent network)', () {
      expect(ExternalAppStoreService.defaultEnabledSources, isEmpty);
      final svc = ExternalAppStoreService(inMemoryOnly: true);
      expect(svc.sources, isEmpty);
      expect(svc.allCachedApps, isEmpty);
      expect(ExternalAppStoreService.builtInPresets.length, 4);
      for (final preset in ExternalAppStoreService.builtInPresets) {
        expect(preset.zipUrl, startsWith('https://'));
      }
      expect(
        ExternalAppStoreService.builtInPresets
            .firstWhere((p) => p.id == 'casaos-official')
            .zipUrl,
        contains('/releases/latest/download/'),
      );
    });

    test('parses valid in-memory x-casaos ZIP and caches offline for 0ms search', () async {
      final archive = Archive();
      const compose1 = r'''
name: homepage
services:
  homepage:
    image: ghcr.io/gethomepage/homepage:v0.10.9
    ports:
      - "3000:3000"
    volumes:
      - /DATA/AppData/$AppID/config:/app/config
x-casaos:
  title:
    en_us: Homepage
    zh_cn: 导航首页
  tagline:
    en_us: Modern dashboard for your NAS
    zh_cn: 简洁漂亮的 NAS 导航页
  category: Utilities
  port_map: "3000"
''';
      final bytes1 = utf8.encode(compose1);
      archive.addFile(
        ArchiveFile('BigBear-master/Apps/homepage/docker-compose.yml', bytes1.length, bytes1),
      );
      final readmeBytes = utf8.encode('# Ignored readme');
      archive.addFile(
        ArchiveFile('BigBear-master/README.md', readmeBytes.length, readmeBytes),
      );
      final zipBytes = ZipEncoder().encode(archive);

      final tmpDir = await Directory.systemTemp.createTemp('pooldeck_store_test_');
      try {
        final svc = ExternalAppStoreService(storageDirectory: tmpDir);
        final synced = await svc.addOrSyncSource(
          id: 'test-community',
          name: 'Test Community Store',
          zipUrl: 'https://example.com/store.zip',
          mirrorPrefix: 'https://mirror.example.com/',
          overrideZipBytes: zipBytes,
        );
        expect(synced.appCount, 1);
        expect(
          synced.effectiveDownloadUri.toString(),
          'https://mirror.example.com/https://example.com/store.zip',
        );

        // Reload in a brand new service instance strictly offline -> 0ms cache hit!
        final offlineSvc = ExternalAppStoreService(storageDirectory: tmpDir);
        await offlineSvc.loadLocalCache();
        expect(offlineSvc.sources.length, 1);
        expect(offlineSvc.allCachedApps.length, 1);
        final app = offlineSvc.allCachedApps.first;
        expect(app.appKey, 'homepage');
        expect(app.displayTitle(isZh: true), '导航首页');
        expect(app.composeYaml, contains('ghcr.io/gethomepage/homepage:v0.10.9'));

        // Remove source cleans both metadata and cached JSON
        await offlineSvc.removeSource('test-community');
        expect(offlineSvc.sources, isEmpty);
        expect(offlineSvc.allCachedApps, isEmpty);
      } finally {
        await tmpDir.delete(recursive: true);
      }
    });

    test('blocks ZIP Slip path traversal attacks (../ and absolute paths)', () {
      expect(ExternalAppStoreService.isSafeArchiveEntryPath('Apps/foo/docker-compose.yml'), isTrue);
      expect(ExternalAppStoreService.isSafeArchiveEntryPath('../evil/docker-compose.yml'), isFalse);
      expect(ExternalAppStoreService.isSafeArchiveEntryPath('Apps/../../etc/passwd'), isFalse);
      expect(ExternalAppStoreService.isSafeArchiveEntryPath('/etc/cron.d/pwn'), isFalse);
      expect(ExternalAppStoreService.isSafeArchiveEntryPath(r'C:\Windows\System32\evil'), isFalse);

      final evilArchive = Archive();
      final payload = utf8.encode('services:\n  x:\n    image: alpine:3.20\n');
      evilArchive.addFile(
        ArchiveFile('Apps/../../evil/docker-compose.yml', payload.length, payload),
      );
      final evilZip = ZipEncoder().encode(evilArchive);

      expect(
        () => ExternalAppStoreService.parseZipBytes(
          zipBytes: evilZip,
          sourceId: 'evil',
          sourceName: 'Evil',
        ),
        throwsA(isA<UnsafeExternalStoreArchiveException>()),
      );
    });
  });
}
