import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/ui/core/catalog_category_presenter.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';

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
      expect(res.casaOsMeta?.displayTitle(preferChineseMetadata: true), '网盘聚合演示');
      expect(res.casaOsMeta?.displayTagline(preferChineseMetadata: true), '多网盘一站式挂载');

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
      final l10nZh = AppLocalizationsZh();
      for (final code in ComposeRiskCode.values) {
        final finding = ComposeRiskFinding(
          code: code,
          severity: ComposeRiskSeverity.medium,
          serviceName: 'app',
          detail: 'demo',
        );
        expect(l10nZh.resolveMessage(finding.titleMessage), isNotEmpty);
        expect(l10nZh.resolveMessage(finding.descriptionMessage), isNotEmpty);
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

      final plan = AppLocalizationsZh().resolvePlan(
        adapter.buildDeployPlan(adapted: adapted, displayTitle: '网盘聚合'),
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

    test('auto-remaps privileged host ports (<1024) so default adapt() succeeds while rejecting manual <1024 override', () {
      const lowPortYaml = '''
services:
  dns:
    image: adguard/adguardhome:v0.107.52
    ports:
      - "53:53/tcp"
      - "53:53/udp"
      - "69:69/udp"
      - "81:81"
      - "631:631"
      - "853:853/tcp"
''';
      final analysis = adapter.analyze(lowPortYaml, appNameHint: 'adguard');
      expect(analysis.isValidYaml, isTrue);
      expect(analysis.portCandidates.length, 6);
      for (final p in analysis.portCandidates) {
        expect(p.hasConflict, isTrue);
        expect(p.suggestedPort, greaterThanOrEqualTo(1024));
      }
      expect(
        analysis.portCandidates.map((p) => p.suggestedPort).toList(),
        [8053, 8054, 8069, 8081, 8631, 8853],
      );
      expect(
        analysis.risks
            .where((r) => r.code == ComposeRiskCode.reservedTrueNasPort)
            .length,
        6,
      );

      final adapted = adapter.adapt(
        rawYaml: lowPortYaml,
        appName: 'adguard',
      );
      expect(adapted.isValid, isTrue);
      expect(adapted.adaptedYaml, contains('8069:69/udp'));
      expect(adapted.adaptedYaml, contains('8081:81'));
      expect(adapted.adaptedYaml, contains('8631:631'));
      expect(adapted.adaptedYaml, contains('8853:853/tcp'));

      // Explicit manual override below 1024 remains blocked.
      final invalidOverride = adapter.adapt(
        rawYaml: lowPortYaml,
        appName: 'adguard',
        portOverrides: {analysis.portCandidates.first.id: 80},
      );
      expect(invalidOverride.isValid, isFalse);
      expect(invalidOverride.errorReason, contains('1024'));
    });

    test('strips standalone container_name: while scoping intra-stack network_mode: container: sidecars', () {
      const standaloneYaml = '''
services:
  app:
    image: nginx:1.27-alpine
    container_name: my_fixed_nginx
    ports:
      - "8088:80"
''';
      final standaloneAdapted = adapter.adapt(
        rawYaml: standaloneYaml,
        appName: 'web-instance-2',
      );
      expect(standaloneAdapted.isValid, isTrue);
      expect(standaloneAdapted.adaptedYaml, isNot(contains('container_name')));

      const sidecarYaml = '''
services:
  vpn:
    image: qmcgaw/gluetun:v3.39
    container_name: gluetun
  downloader:
    image: lscr.io/linuxserver/qbittorrent:5.0.0
    container_name: qbittorrent
    network_mode: container:gluetun
  helper:
    image: alpine:3.20
    network_mode: container:external-preexisting
''';
      final sidecarAdapted = adapter.adapt(
        rawYaml: sidecarYaml,
        appName: 'dl-stack',
      );
      expect(sidecarAdapted.isValid, isTrue);
      expect(sidecarAdapted.adaptedYaml, contains('container_name: dl-stack-gluetun'));
      expect(
        sidecarAdapted.adaptedYaml,
        contains('network_mode: "container:dl-stack-gluetun"'),
      );
      // Unreferenced container_name on downloader is removed.
      expect(sidecarAdapted.adaptedYaml, isNot(contains('container_name: qbittorrent')));
      // External container reference not declared in this stack stays untouched.
      expect(
        sidecarAdapted.adaptedYaml,
        contains('network_mode: "container:external-preexisting"'),
      );
    });

    test('expands YAML merge keys (<<: *anchor) cleanly and reuses shared named volumes across services', () {
      const mergeKeyYaml = '''
services:
  web: &web_base
    image: example/gramps:1.0
    container_name: grampsweb
    ports:
      - "8081:5000"
    volumes:
      - /DATA/AppData/gramps/db:/app/db
  worker:
    <<: *web_base
    container_name: grampsweb-worker
    ports: []
    command: celery worker
''';
      final analysis = adapter.analyze(mergeKeyYaml, appNameHint: 'gramps');
      expect(analysis.isValidYaml, isTrue);
      expect(analysis.volumeCandidates.length, 2);
      expect(
        analysis.volumeCandidates[0].suggestedNamedVolume,
        equals(analysis.volumeCandidates[1].suggestedNamedVolume),
      );

      final adapted = adapter.adapt(rawYaml: mergeKeyYaml, appName: 'gramps');
      expect(adapted.isValid, isTrue);
      expect(adapted.adaptedYaml, isNot(contains('<<:')));
      expect(adapted.adaptedYaml, isNot(contains('container_name:')));
      expect(adapted.adaptedYaml, isNot(contains('/DATA/AppData')));
      expect(adapted.adaptedYaml, contains('gramps_db:/app/db'));
    });

    test('resolves built-in PUID/PGID/TZ/AppID safely, preserves escaped \$\$ shell vars, and flags custom placeholders', () {
      const varsYaml = r'''
services:
  app:
    image: example/app:1.0
    user: "$PUID:$PGID"
    command:
      - sh
      - -c
      - 'ln -s /usr/share/zoneinfo/$$TZ /etc/localtime && echo $$STATIC_CRON_TOKEN && echo $AppID'
    environment:
      - PUID=1000
      - USER_ID=$PUID
      - GROUP_ID=${PGID}
      - TZ=${TZ:-UTC}
      - OPTIONAL_MODE=${OPTIONAL_MODE:-standard}
      - OPENAI_API_KEY=$OPENAI_API_KEY
      - REQUIRED_SECRET=${REQUIRED_SECRET:?must set}
  worker:
    image: example/worker:1.0
    environment:
      AZURACAST_PUID: $PUID
      AZURACAST_PGID: $PGID
      OPENAI_ACCESS_TOKEN: ${OPENAI_ACCESS_TOKEN}
''';
      final analysis = adapter.analyze(varsYaml, appNameHint: 'my-ai');
      expect(analysis.isValidYaml, isTrue);
      expect(
        analysis.unresolvedEnvPlaceholders,
        equals(['OPENAI_API_KEY', 'REQUIRED_SECRET', 'OPENAI_ACCESS_TOKEN']),
      );

      // Even with convertPermissionsToApps568 == false, literal $PUID/$PGID/$TZ resolve cleanly
      // while explicit numeric PUID=1000 is respected and escaped $$ vars stay intact.
      final adaptedKeepExplicit = adapter.adapt(
        rawYaml: varsYaml,
        appName: 'my-ai',
        convertPermissionsToApps568: false,
        timezone: 'Asia/Shanghai',
      );
      expect(adaptedKeepExplicit.isValid, isTrue);
      expect(adaptedKeepExplicit.adaptedYaml, contains('PUID=1000'));
      expect(adaptedKeepExplicit.adaptedYaml, contains('USER_ID=568'));
      expect(adaptedKeepExplicit.adaptedYaml, contains('GROUP_ID=568'));
      expect(adaptedKeepExplicit.adaptedYaml, contains('TZ=Asia/Shanghai'));
      expect(adaptedKeepExplicit.adaptedYaml, contains('user: "568:568"'));
      expect(adaptedKeepExplicit.adaptedYaml, contains('AZURACAST_PUID: "568"'));
      expect(adaptedKeepExplicit.adaptedYaml, contains('AZURACAST_PGID: "568"'));
      expect(adaptedKeepExplicit.adaptedYaml, contains('echo my-ai'));
      expect(adaptedKeepExplicit.adaptedYaml, contains(r'$$TZ'));
      expect(adaptedKeepExplicit.adaptedYaml, contains(r'$$STATIC_CRON_TOKEN'));
      expect(adaptedKeepExplicit.adaptedYaml, isNot(contains(r'$PUID')));
      expect(adaptedKeepExplicit.adaptedYaml, isNot(contains(r'$PGID')));
      expect(
        adaptedKeepExplicit.unresolvedEnvPlaceholders,
        equals(['OPENAI_API_KEY', 'REQUIRED_SECRET', 'OPENAI_ACCESS_TOKEN']),
      );
    });

    test('CatalogCategoryPresenter localizes Social and Others categories cleanly in ZH & EN', () {
      final l10nZh = AppLocalizationsZh();
      final l10nEn = AppLocalizationsEn();
      expect(
        CatalogCategoryPresenter.localizedLabel('Social', l10nZh),
        '社交与社区',
      );
      expect(
        CatalogCategoryPresenter.localizedLabel('Social', l10nEn),
        'Social',
      );
      expect(
        CatalogCategoryPresenter.localizedLabel('Others', l10nZh),
        '其他应用',
      );
      expect(
        CatalogCategoryPresenter.localizedLabel('Other', l10nZh),
        '其他应用',
      );
      expect(
        CatalogCategoryPresenter.localizedLabel('Others', l10nEn),
        'Others',
      );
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
        expect(app.displayTitle(preferChineseMetadata: true), '导航首页');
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
