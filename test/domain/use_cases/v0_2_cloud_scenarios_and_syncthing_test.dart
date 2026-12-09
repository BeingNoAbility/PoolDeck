import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/syncthing_peer_backup_use_case.dart';

void main() {
  group('v0.2 Curated Templates (ZeroTier, PhotoPrism, Syncthing)', () {
    const useCase = CuratedAppsUseCase();

    test('validates ZeroTier 16-hex Network ID and builds host-network Compose', () {
      final invalid = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.zerotier,
          appName: 'zerotier',
          zeroTierNetworkId: 'not-hex',
        ),
      );
      expect(invalid.isValid, isFalse);

      final valid = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.zerotier,
          appName: 'zerotier',
          zeroTierNetworkId: '8056C2E21C000001',
        ),
      );
      expect(valid.isValid, isTrue);
      expect(valid.composeYaml, contains('zerotier/zerotier:1.14.2'));
      expect(valid.composeYaml, contains('["8056c2e21c000001"]'));
    });

    test('builds read-only PhotoPrism and API-key-protected Syncthing stacks with redaction', () {
      final pp = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.photoprism,
          appName: 'photoprism',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 2342,
        ),
        deterministicSecretOverride: 'PhotoSecret2026',
      );
      expect(pp.isValid, isTrue);
      expect(pp.composeYaml, contains('photoprism/photoprism:240915'));
      expect(pp.composeYaml, contains('"/mnt/tank/photos:/photoprism/originals:ro"'));
      expect(pp.composeYaml, contains('PHOTOPRISM_ADMIN_PASSWORD=PhotoSecret2026'));
      expect(pp.redactedPreviewYaml, isNot(contains('PhotoSecret2026')));

      final st = useCase.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.syncthing,
          appName: 'syncthing',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8384,
        ),
        deterministicSecretOverride: 'SyncApiSecretKey99',
      );
      expect(st.isValid, isTrue);
      expect(st.generatedApiKey, equals('SyncApiSecretKey99'));
      expect(st.composeYaml, contains('syncthing/syncthing:1.29.2'));
      expect(st.composeYaml, contains('STGUIAPIKEY=SyncApiSecretKey99'));
      expect(st.redactedPreviewYaml, isNot(contains('SyncApiSecretKey99')));
      expect(st.redactedPreviewYaml, contains('***REDACTED_API_KEY***'));
    });
  });

  group('AppFingerprintDetector', () {
    const detector = AppFingerprintDetector();

    test('detects veteran catalog & custom apps via container image and stopped-name fallback', () {
      const apps = [
        InstalledAppDto(
          id: 'my-media-server',
          name: 'my-media-server',
          state: 'RUNNING',
          customApp: false,
          containerImages: ['plexinc/pms-docker:1.41.0'],
        ),
        InstalledAppDto(
          id: 'family-ai',
          name: 'family-ai',
          state: 'RUNNING',
          customApp: true,
          containerImages: ['ghcr.io/immich-app/immich-server:v1.132.3'],
        ),
        InstalledAppDto(
          id: 'syncthing',
          name: 'syncthing',
          state: 'STOPPED',
          customApp: false,
          containerImages: [], // Stopped app may omit container_details
        ),
      ];

      final matches = detector.detectAll(apps);
      expect(matches.length, equals(3));

      final plex = matches.firstWhere((m) => m.fingerprintId == 'plex');
      expect(plex.category, equals(CloudServiceCategory.mediaCenter));
      expect(plex.isCatalogInstall, isTrue);
      expect(plex.matchedByImage, isTrue);

      final immich = matches.firstWhere((m) => m.fingerprintId == 'immich');
      expect(immich.category, equals(CloudServiceCategory.photoLibrary));
      expect(immich.isCatalogInstall, isFalse);

      final st = matches.firstWhere((m) => m.fingerprintId == 'syncthing');
      expect(st.category, equals(CloudServiceCategory.encryptedPeerBackup));
      expect(st.matchedByImage, isFalse);
    });
  });

  group('SyncthingPeerBackupUseCase', () {
    const useCase = SyncthingPeerBackupUseCase();
    const validPeerId =
        'MFZWI3D-BONSGYC-YLTPOEB-2GSZ3LO-OR2W45L-UNFXW4Z-LNEB2WO-4D2OMQA';

    test('validates peer IDs, redacts passphrase in Dry-Run, and pairs sender & receiver vaults', () async {
      final client = InMemoryDemoSyncthingClient();
      final strongKey = useCase.generateStrongEncryptionPassphrase();
      expect(strongKey.length, greaterThanOrEqualTo(20));

      final senderReq = SyncthingEncryptedPairRequest(
        peerDeviceId: validPeerId,
        peerName: 'Friend Home NAS',
        folderLabel: 'FamilyPhotos',
        role: SyncthingBackupRole.senderToFriend,
        encryptionPassword: strongKey,
      );
      expect(useCase.validateRequest(senderReq), isNull);

      final plan = useCase.buildPairPlan(senderReq);
      expect(plan.steps.length, equals(2));
      expect(plan.steps.last.rpcParamsPreview.toString(), isNot(contains(strongKey)));
      expect(
        plan.steps.last.rpcParamsPreview.toString(),
        contains('***REDACTED_PASSPHRASE***'),
      );

      await useCase.applyEncryptedPair(client: client, request: senderReq);
      final overview1 = await client.fetchOverview();
      expect(overview1.devices.single.untrusted, isTrue);
      expect(overview1.folders.single.hasEncryptedPeer, isTrue);
      expect(overview1.folders.single.type, equals('sendonly'));

      final rxReq = const SyncthingEncryptedPairRequest(
        peerDeviceId: validPeerId,
        peerName: 'Friend Home NAS',
        folderLabel: 'FriendsEncryptedBox',
        role: SyncthingBackupRole.receiverForFriend,
      );
      await useCase.applyEncryptedPair(client: client, request: rxReq);
      final overview2 = await client.fetchOverview();
      expect(
        overview2.folders.any((f) => f.isReceiveEncrypted),
        isTrue,
      );
    });
  });
}
