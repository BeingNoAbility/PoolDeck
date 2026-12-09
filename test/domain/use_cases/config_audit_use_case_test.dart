import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';

void main() {
  group('ConfigAuditUseCase & ConfigVaultService', () {
    const useCase = ConfigAuditUseCase();

    ConfigAuditSnapshot makeAudit({
      String version = 'TrueNAS-25.10.7',
      Map<String, String> pools = const {'tank': 'RAIDZ1 • ONLINE • standardEditable'},
      Map<String, String> spaces = const {'tank/photos': 'SMB:Photos (on) • managed • 2 family ACLs'},
      Map<String, String> apps = const {'jellyfin': 'RUNNING • custom • ports:8096'},
      Map<String, String> tasks = const {'tank/photos#1': 'keep 14 DAY • enabled:true'},
      String? remoteHost = 'truenas.tail1234.ts.net',
      bool hasStripePool = false,
      bool upsConfigured = true,
      String? updateAvail,
    }) {
      return ConfigAuditSnapshot(
        id: 'audit-1',
        serverId: 'srv-1',
        hostname: 'homelab',
        truenasVersion: version,
        capturedAt: DateTime(2026, 12, 8, 12),
        poolSummaries: pools,
        spaceSummaries: spaces,
        userSummaries: const {'alice': 'Alice • smb:true • admin:false'},
        snapshotTaskSummaries: tasks,
        appSummaries: apps,
        serviceSummaries: const {'cifs': 'RUNNING • autostart:true'},
        dockerPool: 'tank',
        remoteHost: remoteHost,
        updateAvailableVersion: updateAvail,
        hasStripePool: hasStripePool,
        hasSmbShares: true,
        upsConfigured: upsConfigured,
      );
    }

    test('computes added, removed, and changed items across timeline snapshots', () {
      final prev = makeAudit();
      final curr = makeAudit(
        version: 'TrueNAS-25.10.8',
        spaces: const {
          'tank/photos': 'SMB:Photos (on) • managed • 3 family ACLs',
          'tank/movies': 'SMB:Movies (on) • managed • 1 family ACLs',
        },
        apps: const {}, // jellyfin removed
      );

      final diffs = useCase.diffSnapshots(previous: prev, current: curr);

      expect(
        diffs.any((d) =>
            d.targetKey == 'system:version' &&
            d.changeType == ConfigDiffType.changed),
        isTrue,
      );
      expect(
        diffs.any((d) =>
            d.targetKey == 'space:tank/photos' &&
            d.changeType == ConfigDiffType.changed),
        isTrue,
      );
      expect(
        diffs.any((d) =>
            d.targetKey == 'space:tank/movies' &&
            d.changeType == ConfigDiffType.added),
        isTrue,
      );
      expect(
        diffs.any((d) =>
            d.targetKey == 'app:jellyfin' &&
            d.changeType == ConfigDiffType.removed),
        isTrue,
      );
    });

    test('evaluates home-NAS safety baseline warnings and clean OK states', () {
      final risky = makeAudit(
        tasks: const {},
        remoteHost: null,
        hasStripePool: true,
        upsConfigured: false,
        updateAvail: '25.10.8',
      );
      final checks = useCase.evaluateBaselineChecklist(risky);

      expect(
        checks
            .where((c) => c.changeType == ConfigDiffType.baselineWarning)
            .length,
        equals(5),
      );

      final healthy = makeAudit();
      final okChecks = useCase.evaluateBaselineChecklist(healthy);
      expect(
        okChecks.every((c) => c.changeType == ConfigDiffType.baselineOk),
        isTrue,
      );
    });

    test('InMemoryConfigVaultService saves official backup SHA-256 and local notes', () async {
      final vault = InMemoryConfigVaultService();
      final rec = await vault.saveOfficialBackupBytes(
        serverId: 'srv-1',
        hostname: 'homelab',
        truenasVersion: 'TrueNAS-25.10.7',
        filename: 'homelab.tar',
        bytes: [1, 2, 3, 4, 5],
        includesSecretSeed: true,
        includesPoolKeys: true,
        note: 'Before 25.10.8 upgrade',
      );

      expect(rec.sizeBytes, equals(5));
      expect(rec.sha256Hex.length, equals(64));
      expect((await vault.loadBackups('srv-1')).single.note,
          equals('Before 25.10.8 upgrade'));

      await vault.saveNote(
        serverId: 'srv-1',
        entry: ConfigNoteEntry(
          targetKey: 'pool:tank',
          label: 'Pool tank',
          note: 'Family archive — never wipe!',
          updatedAt: DateTime(2026, 12, 8),
        ),
      );
      final notes = await vault.loadNotes('srv-1');
      expect(notes['pool:tank']?.note, equals('Family archive — never wipe!'));
    });
  });
}
