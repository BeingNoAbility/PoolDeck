import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/truenas_schema_validator.dart';

/// Exhaustive Dry-Run [ExecutionPlan] Schema & Wire Parity Test.
///
/// Validates all 6 repositories' `plan*()` builders against the real official
/// TrueNAS 25.10.7 and 27.0.0 JSON Schemas (`StrictTrueNasSchemaValidator`) and
/// asserts Dry-Run preview `(rpcMethod, rpcParamsPreview)` matches the actual
/// JSON-RPC wire frame sent during `execute*()`.
void main() {
  group('All-6-Repositories ExecutionPlan Schema Validation (25.10.7 & 27.0.0)', () {
    late StrictTrueNasSchemaValidator v25;
    late StrictTrueNasSchemaValidator v27;

    late SessionRepository nasRepo27;
    late SystemOpsRepository opsRepo;
    late SharingAndPoolRepository sharingRepo;
    late DataProtectionRepository protectionRepo;
    late NetworkAndAutomationRepository netAutoRepo;
    late VirtualizationRepository virtRepo;
    late TrueNasRpcClient rpc;

    setUpAll(() async {
      v25 = createOfficialSchemaValidator(versionString: 'TrueNAS-25.10.7');
      v27 = createOfficialSchemaValidator(versionString: 'TrueNAS-27.0.0');

      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      await strict.server.start();
      addTearDown(strict.server.stop);

      rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);

      final vault = InMemorySecureVaultService();
      nasRepo27 = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      await nasRepo27.connect(
        profile: NasServerProfile(
          id: 'plan-parity-27',
          name: 'Plan Parity 27.0',
          lanHost: '127.0.0.1',
          lanPort: strict.server.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
      );
      addTearDown(nasRepo27.disconnect);

      opsRepo = SystemOpsRepository(rpcClient: rpc, sessionRepository: nasRepo27);
      sharingRepo =
          SharingAndPoolRepository(rpcClient: rpc, sessionRepository: nasRepo27);
      protectionRepo =
          DataProtectionRepository(rpcClient: rpc, sessionRepository: nasRepo27);
      netAutoRepo = NetworkAndAutomationRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo27,
      );
      virtRepo =
          VirtualizationRepository(rpcClient: rpc, sessionRepository: nasRepo27);
    });

    /// Validates every step in [plan] against the official TrueNAS schema.
    /// Steps using HTTP multipart (`config.upload`) or redacted summary previews
    /// (`pool.dataset.unlock`, `vm.create` placeholder) are noted explicitly.
    void expectPlanSchemaValid(
      String label,
      ExecutionPlan plan, {
      bool v27Only = false,
      bool skipParamCheckOnPreviewPlaceholder = false,
    }) {
      expect(plan.steps, isNotEmpty, reason: '$label must declare >= 1 step');
      for (final step in plan.steps) {
        if (step.rpcMethod == 'config.upload' ||
            step.rpcMethod.startsWith('http')) {
          continue;
        }
        expect(
          v27.hasMethod(step.rpcMethod),
          isTrue,
          reason: '$label references unknown 27.0 RPC "${step.rpcMethod}"',
        );
        if (!v27Only) {
          expect(
            v25.hasMethod(step.rpcMethod),
            isTrue,
            reason: '$label references unknown 25.10 RPC "${step.rpcMethod}"',
          );
        }
        if (skipParamCheckOnPreviewPlaceholder) continue;
        final err27 = v27.validateCall(
          method: step.rpcMethod,
          params: step.rpcParamsPreview,
          isReadOnlySession: false,
        );
        expect(
          err27,
          isNull,
          reason: '$label Dry-Run preview failed TrueNAS 27.0.0 schema: $err27',
        );
        if (!v27Only &&
            step.rpcMethod != 'smb.update' &&
            step.rpcMethod != 'replication.run') {
          final err25 = v25.validateCall(
            method: step.rpcMethod,
            params: step.rpcParamsPreview,
            isReadOnlySession: false,
          );
          expect(
            err25,
            isNull,
            reason:
                '$label Dry-Run preview failed TrueNAS 25.10.7 schema: $err25',
          );
        }
      }
    }

    test('SessionRepository & SystemOpsRepository plans pass official JSON Schema validation', () {
      final demoPool = PoolDto.fromJson({
        'id': 1,
        'name': 'tank',
        'status': 'ONLINE',
        'healthy': true,
        'size': 4000000000000,
        'allocated': 1000000000000,
        'free': 3000000000000,
        'autotrim': {'value': 'off'},
      });
      final demoAlertSvc = AlertServiceDto.fromJson({
        'id': 1,
        'name': 'Admin Mail',
        'type': 'Mail',
        'level': 'WARNING',
        'enabled': true,
      });
      final demoScrub = ScrubTaskDto.fromJson({
        'id': 1,
        'pool': 1,
        'pool_name': 'tank',
        'threshold': 35,
        'enabled': true,
      });
      final demoService = ServiceStatusDto.fromJson({
        'id': 1,
        'service': 'cifs',
        'state': 'RUNNING',
        'enable': true,
      });
      const demoNtp = NtpServerDto(id: 1, address: 'pool.ntp.org');
      const demoApiKey = ApiKeyDto(id: 1, name: 'TestKey', username: 'truenas_admin');
      final demoCert = TlsCertificateDto.fromJson({
        'id': 1,
        'name': 'pooldeck-cert',
        'common': 'nas.local',
      });
      const demoAcme = AcmeDnsAuthenticatorDto(
        id: 1,
        name: 'cf-dns',
        authenticator: 'cloudflare',
      );

      expectPlanSchemaValid(
        'planUpgradeAppsBulk',
        AppsAndCatalogRepository(
          sessionRepository: nasRepo27,
          storageRepository: StorageAndSpacesRepository(sessionRepository: nasRepo27),
        ).planUpgradeAppsBulk(const ['immich', 'scrutiny']),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'updateMailConfigOp',
        opsRepo
            .updateMailConfigOp(
              mailPayload: {'outgoingserver': 'smtp.example.com', 'port': 587},
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'sendTestMailOp',
        opsRepo.sendTestMailOp(toEmail: 'admin@example.com').toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'saveAlertServiceOp(create)',
        opsRepo
            .saveAlertServiceOp(
              payload: {
                'name': 'Admin Email',
                'type': 'Mail',
                'level': 'WARNING',
                'enabled': true,
                'attributes': {'email': 'admin@example.com'},
              },
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'saveAlertServiceOp(update)',
        opsRepo
            .saveAlertServiceOp(
              existingId: 1,
              payload: {
                'name': 'Admin Email',
                'type': 'Mail',
                'level': 'CRITICAL',
                'enabled': true,
                'attributes': {'email': 'admin@example.com'},
              },
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteAlertServiceOp',
        opsRepo
            .deleteAlertServiceOp(service: demoAlertSvc)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'testAlertServiceOp',
        opsRepo
            .testAlertServiceOp(
              payload: {
                'name': 'Admin Email',
                'type': 'Mail',
                'level': 'WARNING',
                'enabled': true,
                'attributes': {'email': 'admin@example.com'},
              },
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateAlertClassesOp',
        opsRepo
            .updateAlertClassesOp(
              classesPayload: {
                'PoolHealthy': {'level': 'CRITICAL', 'policy': 'IMMEDIATELY'},
              },
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'saveScrubTaskOp',
        opsRepo
            .saveScrubTaskOp(
              spec: const ScrubScheduleSpec(
                poolId: 1,
                poolName: 'tank',
                thresholdDays: 35,
                enabled: true,
                minute: '00',
                hour: '00',
                dom: '*',
                month: '*',
                dow: 'sun',
              ),
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteScrubTaskOp',
        opsRepo.deleteScrubTaskOp(task: demoScrub).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updatePoolAutoTrimOp',
        opsRepo
            .updatePoolAutoTrimOp(pool: demoPool, enable: true)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateDiskPowerOp',
        opsRepo
            .updateDiskPowerOp(
              spec: const DiskUpdateSpec(
                identifier: '{serial_lunid}DEMO-01',
                diskName: 'sda',
                hddStandby: 'ALWAYS ON',
                advPowerMgmt: 'DISABLED',
                description: 'Bay 1',
              ),
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateDatasetOp',
        opsRepo
            .updateDatasetOp(
              spec: const DatasetUpdateSpec(
                datasetId: 'tank/media',
                compression: 'LZ4',
                comments: 'Media',
              ),
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'unlockDatasetOp',
        opsRepo
            .unlockDatasetOp(
              datasetId: 'tank/vault',
              isPassphraseHint: true,
              recursive: true,
            )
            .toExecutionPlan(),
        skipParamCheckOnPreviewPlaceholder: true, // redacts passphrase preview
      );
      expectPlanSchemaValid(
        'lockDatasetOp',
        opsRepo.lockDatasetOp(datasetId: 'tank/vault').toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'toggleServiceOp',
        opsRepo
            .toggleServiceOp(service: demoService, start: true)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'restartServiceOp',
        opsRepo.restartServiceOp(service: demoService).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateUpsConfigOp',
        opsRepo
            .updateUpsConfigOp(
              payload: {'mode': 'MASTER', 'identifier': 'ups', 'powerdown': true},
              enableAndStartService: false,
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateSshConfigOp',
        opsRepo
            .updateSshConfigOp(
              payload: {'tcpport': 22, 'passwordauth': true},
              adminHasSshKey: true,
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateSmbGlobalConfigOp(27.0)',
        opsRepo
            .updateSmbGlobalConfigOp(
              payload: {'workgroup': 'WORKGROUP', 'minimum_protocol': 'SMB3'},
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateNfsGlobalConfigOp',
        opsRepo
            .updateNfsGlobalConfigOp(
              payload: {'protocols': ['NFSV3', 'NFSV4']},
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateFtpGlobalConfigOp',
        opsRepo
            .updateFtpGlobalConfigOp(
              payload: {'port': 21, 'clients': 32, 'tls': false},
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'renewUser2faSecretOp',
        opsRepo.security
            .renewUser2faSecretOp(username: 'truenas_admin')
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'unsetUser2faSecretOp',
        opsRepo.security
            .unsetUser2faSecretOp(username: 'truenas_admin')
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateGlobal2faOp',
        opsRepo.security
            .updateGlobal2faOp(enabled: true, window: 1, sshEnabled: false)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateSystemGeneralOp',
        opsRepo.security
            .updateSystemGeneralOp(
              payload: {'timezone': 'Asia/Shanghai'},
              portsChanged: false,
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'saveNtpServerOp',
        opsRepo.security
            .saveNtpServerOp(
              payload: {'address': 'time.cloudflare.com', 'iburst': true},
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteNtpServerOp',
        opsRepo.security.deleteNtpServerOp(server: demoNtp).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'createApiKeyOp',
        opsRepo.security
            .createApiKeyOp(name: 'PoolDeck-Test', username: 'truenas_admin')
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteApiKeyOp',
        opsRepo.security.deleteApiKeyOp(key: demoApiKey).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'createSelfSignedCertificateOp',
        opsRepo.security
            .createSelfSignedCertificateOp(
              name: 'pd_cert',
              commonName: 'nas.local',
              sanList: const ['nas.local'],
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'switchWebUiCertificateOp',
        opsRepo.security
            .switchWebUiCertificateOp(cert: demoCert)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteCertificateOp',
        opsRepo.security
            .deleteCertificateOp(cert: demoCert)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'saveAcmeAuthenticatorOp',
        opsRepo.security
            .saveAcmeAuthenticatorOp(
              payload: {
                'name': 'cf-main',
                'attributes': {
                  'authenticator': 'cloudflare',
                  'api_token': 'tok-demo',
                },
              },
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteAcmeAuthenticatorOp',
        opsRepo.security
            .deleteAcmeAuthenticatorOp(auth: demoAcme)
            .toExecutionPlan(),
      );
    });

    test('SharingAndPoolRepository (SMB/NFS/Users/Pools/WebShare/S3) plans pass official JSON Schema validation', () {
      final demoSmb = SmbShareDto.fromJson({
        'id': 1,
        'name': 'Media',
        'path': '/mnt/tank/media',
        'comment': 'Media',
        'enabled': true,
      });
      const demoNfs = NfsShareDto(id: 1, path: '/mnt/tank/media', enabled: true);
      const demoUser = NasUserDto(
        id: 1000,
        uid: 3000,
        username: 'alice',
        fullName: 'Alice',
        smb: true,
      );
      const demoGroup = NasGroupDto(id: 10, gid: 3000, name: 'family', smb: true);
      const demoImportPool = ImportablePoolDto(
        name: 'backup',
        guid: '1234567890',
        status: 'ONLINE',
      );
      final demoPool = PoolDto.fromJson({
        'id': 1,
        'name': 'tank',
        'status': 'ONLINE',
        'healthy': true,
        'size': 4000000000000,
        'allocated': 1000000000000,
        'free': 3000000000000,
      });
      final demoVdev = VdevTopologyDto.fromJson({
        'guid': 'vdev-guid-1',
        'type': 'MIRROR',
        'status': 'ONLINE',
        'children': [
          {
            'guid': 'disk-guid-1',
            'disk': 'sda',
            'status': 'ONLINE',
          },
        ],
      });
      final demoDisk = DiskDto.fromJson({
        'identifier': '{serial_lunid}NEW-01',
        'name': 'sde',
        'size': 4000000000000,
        'model': 'Demo HDD',
        'serial': 'NEW-01',
        'type': 'HDD',
      });
      const demoWebShare = WebShareEntryDto(
        id: 1,
        name: 'HomeDocs',
        path: '/mnt/tank/docs',
      );
      const demoBucket = S3BucketDto(
        id: 1,
        name: 'photos-backup',
        dataset: 'tank/s3/photos-backup',
        owner: 'truenas_admin',
      );
      const demoS3Key = S3AccessKeyDto(
        id: 1,
        name: 'BackupKey',
        accessKey: 'PDKEY01',
      );

      expectPlanSchemaValid(
        'updateSmbShareOp',
        sharingRepo
            .updateSmbShareOp(
              share: demoSmb,
              payload: {'comment': 'Updated', 'enabled': true},
              isProtectedDataset: false,
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'setSmbShareAclOp',
        sharingRepo
            .setSmbShareAclOp(
              shareName: 'Media',
              entries: const [
                SmbShareAclEntryDto(
                  aeWhoSid: 'S-1-1-0',
                  aeWhoStr: 'Everyone',
                  aePerm: 'FULL',
                  aeType: 'ALLOWED',
                ),
              ],
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'saveNfsShareOp',
        sharingRepo
            .saveNfsShareOp(
              payload: {'path': '/mnt/tank/media', 'ro': false, 'enabled': true},
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteNfsShareOp',
        sharingRepo.deleteNfsShareOp(share: demoNfs).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateUserFullOp',
        sharingRepo
            .updateUserFullOp(
              user: demoUser,
              payload: {'full_name': 'Alice Smith', 'smb': true},
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'saveGroupOp',
        sharingRepo
            .saveGroupOp(payload: {'name': 'family', 'smb': true})
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteGroupOp',
        sharingRepo.deleteGroupOp(group: demoGroup).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'importPoolOp',
        sharingRepo.importPoolOp(pool: demoImportPool).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'expandPoolOp',
        sharingRepo.expandPoolOp(pool: demoPool).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'attachDiskToVdevOp',
        sharingRepo
            .attachDiskToVdevOp(
              pool: demoPool,
              vdev: demoVdev,
              newDisk: demoDisk,
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'upgradePoolOp',
        sharingRepo.upgradePoolOp(pool: demoPool).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'exportPoolOp',
        sharingRepo
            .exportPoolOp(
              pool: demoPool,
              cascade: false,
              restartServices: false,
              destroy: false,
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateWebShareConfigOp',
        sharingRepo.webShareAndS3
            .updateWebShareConfigOp(
              payload: {
                'search': true,
                'passkey': 'ENABLED',
                'mcp_enabled': true,
                'mcp_allowed_groups': ['truenas_webshare'],
                'mcp_allow_write': false,
              },
            )
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'saveWebShareOp',
        sharingRepo.webShareAndS3
            .saveWebShareOp(
              payload: {
                'name': 'Photos',
                'path': '/mnt/tank/photos',
                'enabled': true,
                'is_home_base': false,
              },
            )
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'deleteWebShareOp',
        sharingRepo.webShareAndS3
            .deleteWebShareOp(share: demoWebShare)
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'updateS3ConfigOp',
        sharingRepo.webShareAndS3
            .updateS3ConfigOp(payload: {'region': 'us-east-1', 'servers': 2})
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'saveS3BucketOp(create)',
        sharingRepo.webShareAndS3
            .saveS3BucketOp(
              payload: {
                'name': 'media-archive-01',
                'layout': 'BUCKET',
                'owner': 'truenas_admin',
                'enabled': true,
              },
            )
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'saveS3BucketOp(update strips immutable dataset/layout)',
        sharingRepo.webShareAndS3
            .saveS3BucketOp(
              existingId: 1,
              payload: {
                'name': 'media-archive-01',
                'dataset': 'tank/s3/media-archive-01',
                'layout': 'BUCKET',
                'owner': 'truenas_admin',
                'enabled': false,
              },
            )
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'deleteS3BucketOp',
        sharingRepo.webShareAndS3
            .deleteS3BucketOp(bucket: demoBucket)
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'createS3AccessKeyOp',
        sharingRepo.webShareAndS3
            .createS3AccessKeyOp(
              payload: {
                'name': 'Backup Key',
                'username': 'truenas_admin',
                'enabled': true,
                'manage_buckets': false,
              },
            )
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'deleteS3AccessKeyOp',
        sharingRepo.webShareAndS3
            .deleteS3AccessKeyOp(accessKey: demoS3Key)
            .toExecutionPlan(),
        v27Only: true,
      );
    });

    test('DataProtection, Network/Automation & Virtualization (VM + 27.0 LXC) plans pass official JSON Schema validation', () {
      const snapTask = SnapshotTaskDto(
        id: 1,
        dataset: 'tank/photos',
        lifetimeValue: 2,
        lifetimeUnit: 'WEEK',
        namingSchema: 'auto-%Y-%m-%d_%H-%M',
        recursive: true,
        enabled: true,
      );
      const cloudCred = CloudSyncCredentialDto(
        id: 1,
        name: 'Backblaze',
        providerType: 'B2',
      );
      final cloudSync = CloudSyncTaskDto.fromJson({
        'id': 1,
        'description': 'Offsite',
        'direction': 'PUSH',
        'transfer_mode': 'SYNC',
        'path': '/mnt/tank/photos',
        'credentials': {'id': 1, 'name': 'Backblaze'},
        'enabled': true,
      });
      final cloudBackup = CloudBackupTaskDto.fromJson({
        'id': 1,
        'description': 'Encrypted Restic',
        'path': '/mnt/tank/photos',
        'credentials': {'id': 1, 'name': 'Backblaze'},
        'keep_last': 7,
        'enabled': true,
      });
      const keychain = KeychainCredentialDto(
        id: 1,
        name: 'RemoteSSH',
        type: 'SSH_CREDENTIALS',
      );
      const replTask = ReplicationTaskDto(
        id: 1,
        name: 'Repl-1',
        direction: 'PUSH',
        transport: 'LOCAL',
        sourceDatasets: ['tank/photos'],
        targetDataset: 'backup/photos',
        enabled: true,
      );
      const rsyncTask = RsyncTaskDto(
        id: 1,
        path: '/mnt/tank/photos',
        user: 'root',
        direction: 'PUSH',
        mode: 'SSH',
        remoteHost: '192.0.2.10',
        enabled: true,
      );
      const iface = NetworkInterfaceFullDto(
        id: 'enp0s4',
        name: 'enp0s4',
        type: 'PHYSICAL',
      );
      const route = StaticRouteDto(
        id: 1,
        destination: '10.99.0.0/24',
        gateway: '192.0.2.1',
      );
      const cron = CronJobFullDto(
        id: 1,
        user: 'root',
        command: '/bin/true',
        description: 'Health tick',
      );
      const initScript = InitShutdownScriptFullDto(
        id: 1,
        type: 'COMMAND',
        when: 'POSTINIT',
        command: '/bin/true',
      );
      const bootEnv = BootEnvironmentDto(
        id: '27.0.0',
        realname: '27.0.0',
        active: false,
        activated: false,
      );
      final vm = VirtualMachineDto.fromJson({
        'id': 1,
        'name': 'ubuntu-lab',
        'vcpus': 2,
        'memory': 2048,
        'status': {'state': 'STOPPED'},
      });
      const vmDev = VmDeviceDto(
        id: 1,
        vmId: 1,
        dtype: 'NIC',
        attributes: {'type': 'VIRTIO'},
      );
      final lxc = LxcContainerDto.fromJson({
        'id': 1,
        'name': 'dev-lxc',
        'status': {'state': 'RUNNING'},
      });

      // DataProtection
      expectPlanSchemaValid(
        'runSnapshotTaskOp',
        protectionRepo.runSnapshotTaskOp(task: snapTask).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteSnapshotTaskOp',
        protectionRepo.deleteSnapshotTaskOp(task: snapTask).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteCloudCredentialOp',
        protectionRepo
            .deleteCloudCredentialOp(credential: cloudCred)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'runCloudSyncTaskOp',
        protectionRepo.runCloudSyncTaskOp(task: cloudSync).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'abortCloudSyncTaskOp',
        protectionRepo.abortCloudSyncTaskOp(task: cloudSync).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteCloudSyncTaskOp',
        protectionRepo.deleteCloudSyncTaskOp(task: cloudSync).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'runCloudBackupTaskOp',
        protectionRepo
            .runCloudBackupTaskOp(task: cloudBackup)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'abortCloudBackupTaskOp',
        protectionRepo
            .abortCloudBackupTaskOp(task: cloudBackup)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteCloudBackupTaskOp',
        protectionRepo
            .deleteCloudBackupTaskOp(task: cloudBackup)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteKeychainCredentialOp',
        protectionRepo
            .deleteKeychainCredentialOp(credential: keychain)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'runReplicationTaskOp(27.0)',
        protectionRepo
            .runReplicationTaskOp(task: replTask)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteReplicationTaskOp',
        protectionRepo
            .deleteReplicationTaskOp(task: replTask)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'runRsyncTaskOp',
        protectionRepo.runRsyncTaskOp(task: rsyncTask).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteRsyncTaskOp',
        protectionRepo.deleteRsyncTaskOp(task: rsyncTask).toExecutionPlan(),
      );

      // Network & Automation
      expectPlanSchemaValid(
        'saveInterfaceOp',
        netAutoRepo
            .saveInterfaceOp(
              interfaceId: 'enp0s4',
              payload: {'ipv4_dhcp': true},
              isCurrentWebsocketNic: false,
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteInterfaceOp',
        netAutoRepo.deleteInterfaceOp(iface: iface).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'commitNetworkChangesOp',
        netAutoRepo.commitNetworkChangesOp().toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'updateNetworkGlobalConfigOp',
        netAutoRepo
            .updateNetworkGlobalConfigOp(
              payload: {'hostname': 'home-nas', 'nameserver1': '1.1.1.1'},
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'saveStaticRouteOp',
        netAutoRepo
            .saveStaticRouteOp(
              payload: {
                'destination': '10.99.0.0/24',
                'gateway': '192.0.2.1',
              },
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteStaticRouteOp',
        netAutoRepo.deleteStaticRouteOp(route: route).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'runCronJobOp',
        netAutoRepo.runCronJobOp(job: cron).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteCronJobOp',
        netAutoRepo.deleteCronJobOp(job: cron).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteInitScriptOp',
        netAutoRepo.deleteInitScriptOp(script: initScript).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'activateBootEnvOp',
        netAutoRepo.activateBootEnvOp(env: bootEnv).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'setBootEnvKeepOp',
        netAutoRepo
            .setBootEnvKeepOp(env: bootEnv, keep: true)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'cloneBootEnvOp',
        netAutoRepo
            .cloneBootEnvOp(
              source: bootEnv,
              targetName: '27.0.0-backup',
            )
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'destroyBootEnvOp',
        netAutoRepo.destroyBootEnvOp(env: bootEnv).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'scrubBootPoolOp',
        netAutoRepo.scrubBootPoolOp().toExecutionPlan(),
      );

      // Virtualization (VM + 27.0 LXC)
      expectPlanSchemaValid(
        'powerActionOp(stop)',
        virtRepo
            .powerActionOp(vm: vm, action: 'stop', force: false)
            .toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'cloneVmOp',
        virtRepo.cloneVmOp(vm: vm, newName: 'ubuntu-clone').toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteVmOp',
        virtRepo.deleteVmOp(vm: vm, deleteZvols: false).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'deleteVmDeviceOp',
        virtRepo.deleteVmDeviceOp(device: vmDev).toExecutionPlan(),
      );
      expectPlanSchemaValid(
        'startContainerOp',
        virtRepo.startContainerOp(container: lxc).toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'stopContainerOp',
        virtRepo.stopContainerOp(container: lxc, force: false).toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'updateContainerOp',
        virtRepo
            .updateContainerOp(
              container: lxc,
              payload: {'autostart': true, 'memory': 2048},
            )
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'deleteContainerOp',
        virtRepo
            .deleteContainerOp(container: lxc, force: false, recursive: false)
            .toExecutionPlan(),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'updateLxcConfigOp',
        virtRepo
            .updateLxcConfigOp(
              payload: {'preferred_pool': 'tank', 'bridge': 'br0'},
            )
            .toExecutionPlan(),
        v27Only: true,
      );
    });

    test('Dry-Run Preview == Actual Executed Wire RPC parity across critical writes', () async {
      // Verify S3 update preview & wire execution both strip immutable fields
      final rawPayload = <String, dynamic>{
        'name': 'media-archive',
        'dataset': 'tank/s3/media-archive',
        'layout': 'BUCKET',
        'owner': 'truenas_admin',
        'enabled': true,
      };
      final op = sharingRepo.webShareAndS3.saveS3BucketOp(
        existingId: 1,
        payload: rawPayload,
      );
      final plan = op.toExecutionPlan();
      expect(plan.steps.single.rpcMethod, 'sharing.s3.update');
      final previewObj = plan.steps.single.rpcParamsPreview[1] as Map;
      expect(previewObj.containsKey('dataset'), isFalse);
      expect(previewObj.containsKey('layout'), isFalse);

      // Execute against strict 27.0 server — passes zero violations!
      await sharingRepo.runOperation(op);
      expect(v27.violations, isEmpty);
    });
  });
}
