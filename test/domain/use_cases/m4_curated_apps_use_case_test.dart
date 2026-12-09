import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';

void main() {
  group('CuratedAppsUseCase', () {
    const useCase = CuratedAppsUseCase();

    test('generates pinned Tailscale compose and redacts auth key in Dry-Run preview', () {
      const secretKey = 'tskey-auth-k1234567890CNTRL-supersecretvalue';
      final built = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.tailscale,
          appName: 'tailscale',
          tailscaleAuthKey: secretKey,
          tailscaleHostname: 'home-nas',
          tailscaleAdvertiseExitNode: true,
        ),
      );

      expect(built.isValid, isTrue);
      expect(built.sanitizedAppName, equals('tailscale'));
      expect(built.composeYaml, contains('image: tailscale/tailscale:v1.80.3'));
      expect(built.composeYaml, contains('network_mode: host'));
      expect(built.composeYaml, contains('TS_AUTHKEY=$secretKey'));
      expect(built.composeYaml, contains('--advertise-exit-node'));

      // Dry-Run preview YAML MUST redact secret key
      expect(built.redactedPreviewYaml, isNot(contains('supersecretvalue')));
      expect(built.redactedPreviewYaml, contains('***REDACTED***'));
    });

    test('generates FileBrowser, Jellyfin (with /dev/dri), and Immich pinned stacks', () {
      final fb = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'filebrowser',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8085,
        ),
        usedPorts: const {8096},
      );
      expect(fb.isValid, isTrue);
      expect(fb.composeYaml, contains('filebrowser/filebrowser:v2.32.0'));
      expect(fb.composeYaml, contains('"/mnt/tank/photos:/srv"'));
      expect(fb.composeYaml, contains('"8085:80"'));

      final jf = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.jellyfin,
          appName: 'jellyfin',
          dataMountPath: '/mnt/tank/movies',
          hostPort: 8096,
          enableHardwareTranscoding: true,
        ),
      );
      expect(jf.isValid, isTrue);
      expect(jf.composeYaml, contains('jellyfin/jellyfin:10.10.7'));
      expect(jf.composeYaml, contains('/dev/dri:/dev/dri'));
      expect(jf.composeYaml, contains('"/mnt/tank/movies:/media:ro"'));

      final immich = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.immich,
          appName: 'immich',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 2283,
        ),
        deterministicSecretOverride: 'StrongTestSecret99',
      );
      expect(immich.isValid, isTrue);
      expect(immich.composeYaml, contains('ghcr.io/immich-app/immich-server:v1.132.3'));
      expect(immich.composeYaml, contains('DB_PASSWORD=StrongTestSecret99'));
      expect(immich.redactedPreviewYaml, isNot(contains('StrongTestSecret99')));
      expect(immich.redactedPreviewYaml, contains('***AUTO_GENERATED_SECRET***'));
    });

    test('rejects invalid app names, port conflicts, and non-/mnt mount paths', () {
      final badName = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'Bad_Name!',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8085,
        ),
      );
      expect(badName.isValid, isFalse);

      final portConflict = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'filebrowser',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8085,
        ),
        usedPorts: const {8085},
      );
      expect(portConflict.isValid, isFalse);
      expect(portConflict.errorReason, contains('8085'));

      final badPath = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'filebrowser',
          dataMountPath: '/etc/shadow',
          hostPort: 8085,
        ),
      );
      expect(badPath.isValid, isFalse);
    });

    test('suggests free ports and normalizes Tailscale remote endpoints cleanly', () {
      expect(
        useCase.suggestAvailablePort(8085, const {8085, 8086}),
        equals(8087),
      );

      final fromUrl =
          useCase.normalizeRemoteEndpoint('https://truenas.tail1234.ts.net/');
      expect(fromUrl?.host, equals('truenas.tail1234.ts.net'));
      expect(fromUrl?.port, equals(443));

      final fromHostPort =
          useCase.normalizeRemoteEndpoint('100.88.42.10:8443');
      expect(fromHostPort?.host, equals('100.88.42.10'));
      expect(fromHostPort?.port, equals(8443));

      final fromBare = useCase.normalizeRemoteEndpoint('home-nas.tail.ts.net');
      expect(fromBare?.host, equals('home-nas.tail.ts.net'));
      expect(fromBare?.port, equals(443));

      expect(useCase.normalizeRemoteEndpoint('   '), isNull);
    });

    test('v0.6 external assets/templates/core_scenarios.json parses <=8 split-backend scenarios & OpenList/qBittorrent compose', () {
      final raw = File('assets/templates/core_scenarios.json').readAsStringSync();
      final scenarios = CuratedAppsUseCase.parseCoreScenariosJson(raw);
      expect(scenarios.length, lessThanOrEqualTo(8));
      expect(scenarios.length, 8);

      final byId = {for (final s in scenarios) s.id: s};
      expect(byId[CuratedAppId.immich]?.installBackend, AppInstallBackend.officialCatalog);
      expect(byId[CuratedAppId.jellyfin]?.installBackend, AppInstallBackend.officialCatalog);
      expect(byId[CuratedAppId.qbittorrent]?.installBackend, AppInstallBackend.officialCatalog);
      expect(byId[CuratedAppId.openlist]?.installBackend, AppInstallBackend.customCompose);
      expect(byId[CuratedAppId.syncthing]?.serviceRunAsUid, 568);

      final ol = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.openlist,
          appName: 'openlist',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 5244,
        ),
      );
      expect(ol.isValid, isTrue);
      expect(ol.composeYaml, contains('openlistteam/openlist'));
      expect(ol.composeYaml, contains('PUID=568'));
      expect(ol.composeYaml, contains('"/mnt/tank/photos:/nas"'));

      final qb = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.qbittorrent,
          appName: 'qbittorrent',
          dataMountPath: '/mnt/tank/downloads',
          hostPort: 8080,
        ),
      );
      expect(qb.isValid, isTrue);
      expect(qb.composeYaml, contains('qbittorrent'));
      expect(qb.composeYaml, contains('"/mnt/tank/downloads:/downloads"'));
    });

    test('v0.6 AppFingerprintDetector multi-matches bundled multi-container stacks (OpenList + qBittorrent + Nyanmisaka Jellyfin)', () {
      const detector = AppFingerprintDetector();
      const bundled = InstalledAppDto(
        id: 'home-media-stack',
        name: 'home-media-stack',
        state: 'RUNNING',
        customApp: true,
        containerImages: [
          'openlistteam/openlist:v4.0.0',
          'lscr.io/linuxserver/qbittorrent:5.0.4',
          'nyanmisaka/jellyfin:latest',
        ],
      );
      final matches = detector.detectMatchesForApp(bundled);
      expect(
        matches.map((m) => m.fingerprintId),
        containsAll(['openlist', 'qbittorrent', 'jellyfin']),
      );
    });
  });
}
