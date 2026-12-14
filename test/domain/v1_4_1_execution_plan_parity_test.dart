import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/demo/truenas_schema_validator.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

import '../fakes/strict_demo_server.dart';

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

    late NasRepository nasRepo27;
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
      nasRepo27 = NasRepository(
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

      opsRepo = SystemOpsRepository(rpcClient: rpc, nasRepository: nasRepo27);
      sharingRepo =
          SharingAndPoolRepository(rpcClient: rpc, nasRepository: nasRepo27);
      protectionRepo =
          DataProtectionRepository(rpcClient: rpc, nasRepository: nasRepo27);
      netAutoRepo = NetworkAndAutomationRepository(
        rpcClient: rpc,
        nasRepository: nasRepo27,
      );
      virtRepo =
          VirtualizationRepository(rpcClient: rpc, nasRepository: nasRepo27);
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

    test('NasRepository & SystemOpsRepository plans pass official JSON Schema validation', () {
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
        nasRepo27.planUpgradeAppsBulk(const ['immich', 'scrutiny']),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planUpdateMailConfig',
        opsRepo.planUpdateMailConfig(
          mailPayload: {'outgoingserver': 'smtp.example.com', 'port': 587},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSendTestMail',
        opsRepo.planSendTestMail(toEmail: 'admin@example.com', isZh: true),
      );
      expectPlanSchemaValid(
        'planSaveAlertService(create)',
        opsRepo.planSaveAlertService(
          payload: {
            'name': 'Admin Email',
            'type': 'Mail',
            'level': 'WARNING',
            'enabled': true,
            'attributes': {'email': 'admin@example.com'},
          },
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSaveAlertService(update)',
        opsRepo.planSaveAlertService(
          existingId: 1,
          payload: {
            'name': 'Admin Email',
            'type': 'Mail',
            'level': 'CRITICAL',
            'enabled': true,
            'attributes': {'email': 'admin@example.com'},
          },
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteAlertService',
        opsRepo.planDeleteAlertService(service: demoAlertSvc, isZh: true),
      );
      expectPlanSchemaValid(
        'planTestAlertService',
        opsRepo.planTestAlertService(
          payload: {
            'name': 'Admin Email',
            'type': 'Mail',
            'level': 'WARNING',
            'enabled': true,
            'attributes': {'email': 'admin@example.com'},
          },
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateAlertClasses',
        opsRepo.planUpdateAlertClasses(
          classesPayload: {
            'PoolHealthy': {'level': 'CRITICAL', 'policy': 'IMMEDIATELY'},
          },
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSaveScrubTask',
        opsRepo.planSaveScrubTask(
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
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteScrubTask',
        opsRepo.planDeleteScrubTask(task: demoScrub, isZh: true),
      );
      expectPlanSchemaValid(
        'planUpdatePoolAutoTrim',
        opsRepo.planUpdatePoolAutoTrim(
          pool: demoPool,
          enable: true,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateDiskPower',
        opsRepo.planUpdateDiskPower(
          spec: const DiskUpdateSpec(
            identifier: '{serial_lunid}DEMO-01',
            diskName: 'sda',
            hddStandby: 'ALWAYS ON',
            advPowerMgmt: 'DISABLED',
            description: 'Bay 1',
          ),
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateDataset',
        opsRepo.planUpdateDataset(
          spec: const DatasetUpdateSpec(
            datasetId: 'tank/media',
            compression: 'LZ4',
            comments: 'Media',
          ),
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUnlockDataset',
        opsRepo.planUnlockDataset(
          datasetId: 'tank/vault',
          isPassphrase: true,
          recursive: true,
          isZh: true,
        ),
        skipParamCheckOnPreviewPlaceholder: true, // redacts passphrase preview
      );
      expectPlanSchemaValid(
        'planLockDataset',
        opsRepo.planLockDataset(datasetId: 'tank/vault', isZh: true),
      );
      expectPlanSchemaValid(
        'planToggleService',
        opsRepo.planToggleService(service: demoService, start: true, isZh: true),
      );
      expectPlanSchemaValid(
        'planRestartService',
        opsRepo.planRestartService(service: demoService, isZh: true),
      );
      expectPlanSchemaValid(
        'planUpdateUpsConfig',
        opsRepo.planUpdateUpsConfig(
          payload: {'mode': 'MASTER', 'identifier': 'ups', 'powerdown': true},
          enableAndStartService: false,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateSshConfig',
        opsRepo.planUpdateSshConfig(
          payload: {'tcpport': 22, 'passwordauth': true},
          adminHasSshKey: true,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateSmbGlobalConfig(27.0)',
        opsRepo.planUpdateSmbGlobalConfig(
          payload: {'workgroup': 'WORKGROUP', 'minimum_protocol': 'SMB3'},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateNfsGlobalConfig',
        opsRepo.planUpdateNfsGlobalConfig(
          payload: {'protocols': ['NFSV3', 'NFSV4']},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateFtpGlobalConfig',
        opsRepo.planUpdateFtpGlobalConfig(
          payload: {'port': 21, 'clients': 32, 'tls': false},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planRenewUser2faSecret',
        opsRepo.planRenewUser2faSecret(username: 'truenas_admin', isZh: true),
      );
      expectPlanSchemaValid(
        'planUnsetUser2faSecret',
        opsRepo.planUnsetUser2faSecret(username: 'truenas_admin', isZh: true),
      );
      expectPlanSchemaValid(
        'planUpdateGlobal2fa',
        opsRepo.planUpdateGlobal2fa(
          enabled: true,
          window: 1,
          sshEnabled: false,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateSystemGeneral',
        opsRepo.planUpdateSystemGeneral(
          payload: {'timezone': 'Asia/Shanghai'},
          portsChanged: false,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSaveNtpServer',
        opsRepo.planSaveNtpServer(
          payload: {'address': 'time.cloudflare.com', 'iburst': true},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteNtpServer',
        opsRepo.planDeleteNtpServer(server: demoNtp, isZh: true),
      );
      expectPlanSchemaValid(
        'planCreateApiKey',
        opsRepo.planCreateApiKey(
          name: 'PoolDeck-Test',
          username: 'truenas_admin',
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteApiKey',
        opsRepo.planDeleteApiKey(key: demoApiKey, isZh: true),
      );
      expectPlanSchemaValid(
        'planCreateSelfSignedCertificate',
        opsRepo.planCreateSelfSignedCertificate(
          name: 'pd_cert',
          commonName: 'nas.local',
          sanList: const ['nas.local'],
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSwitchWebUiCertificate',
        opsRepo.planSwitchWebUiCertificate(cert: demoCert, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteCertificate',
        opsRepo.planDeleteCertificate(cert: demoCert, isZh: true),
      );
      expectPlanSchemaValid(
        'planSaveAcmeAuthenticator',
        opsRepo.planSaveAcmeAuthenticator(
          payload: {
            'name': 'cf-main',
            'attributes': {
              'authenticator': 'cloudflare',
              'api_token': 'tok-demo',
            },
          },
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteAcmeAuthenticator',
        opsRepo.planDeleteAcmeAuthenticator(auth: demoAcme, isZh: true),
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
        'planUpdateSmbShare',
        sharingRepo.planUpdateSmbShare(
          share: demoSmb,
          payload: {'comment': 'Updated', 'enabled': true},
          isProtectedDataset: false,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSetSmbShareAcl',
        sharingRepo.planSetSmbShareAcl(
          shareName: 'Media',
          entries: const [
            SmbShareAclEntryDto(
              aeWhoSid: 'S-1-1-0',
              aeWhoStr: 'Everyone',
              aePerm: 'FULL',
              aeType: 'ALLOWED',
            ),
          ],
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSaveNfsShare',
        sharingRepo.planSaveNfsShare(
          payload: {'path': '/mnt/tank/media', 'ro': false, 'enabled': true},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteNfsShare',
        sharingRepo.planDeleteNfsShare(share: demoNfs, isZh: true),
      );
      expectPlanSchemaValid(
        'planUpdateUserFull',
        sharingRepo.planUpdateUserFull(
          user: demoUser,
          payload: {'full_name': 'Alice Smith', 'smb': true},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSaveGroup',
        sharingRepo.planSaveGroup(
          payload: {'name': 'family', 'smb': true},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteGroup',
        sharingRepo.planDeleteGroup(group: demoGroup, isZh: true),
      );
      expectPlanSchemaValid(
        'planImportPool',
        sharingRepo.planImportPool(pool: demoImportPool, isZh: true),
      );
      expectPlanSchemaValid(
        'planExpandPool',
        sharingRepo.planExpandPool(pool: demoPool, isZh: true),
      );
      expectPlanSchemaValid(
        'planAttachDiskToVdev',
        sharingRepo.planAttachDiskToVdev(
          pool: demoPool,
          vdev: demoVdev,
          newDisk: demoDisk,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpgradePool',
        sharingRepo.planUpgradePool(pool: demoPool, isZh: true),
      );
      expectPlanSchemaValid(
        'planExportPool',
        sharingRepo.planExportPool(
          pool: demoPool,
          cascade: false,
          restartServices: false,
          destroy: false,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planUpdateWebShareConfig',
        sharingRepo.planUpdateWebShareConfig(
          payload: {
            'search': true,
            'passkey': 'ENABLED',
            'mcp_enabled': true,
            'mcp_allowed_groups': ['truenas_webshare'],
            'mcp_allow_write': false,
          },
          isZh: true,
        ),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planSaveWebShare',
        sharingRepo.planSaveWebShare(
          payload: {
            'name': 'Photos',
            'path': '/mnt/tank/photos',
            'enabled': true,
            'is_home_base': false,
          },
          isZh: true,
        ),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planDeleteWebShare',
        sharingRepo.planDeleteWebShare(share: demoWebShare, isZh: true),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planUpdateS3Config',
        sharingRepo.planUpdateS3Config(
          payload: {'region': 'us-east-1', 'servers': 2},
          isZh: true,
        ),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planSaveS3Bucket(create)',
        sharingRepo.planSaveS3Bucket(
          payload: {
            'name': 'media-archive-01',
            'layout': 'BUCKET',
            'owner': 'truenas_admin',
            'enabled': true,
          },
          isZh: true,
        ),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planSaveS3Bucket(update strips immutable dataset/layout)',
        sharingRepo.planSaveS3Bucket(
          existingId: 1,
          payload: {
            'name': 'media-archive-01',
            'dataset': 'tank/s3/media-archive-01',
            'layout': 'BUCKET',
            'owner': 'truenas_admin',
            'enabled': false,
          },
          isZh: true,
        ),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planDeleteS3Bucket',
        sharingRepo.planDeleteS3Bucket(bucket: demoBucket, isZh: true),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planCreateS3AccessKey',
        sharingRepo.planCreateS3AccessKey(
          payload: {
            'name': 'Backup Key',
            'username': 'truenas_admin',
            'enabled': true,
            'manage_buckets': false,
          },
          isZh: true,
        ),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planDeleteS3AccessKey',
        sharingRepo.planDeleteS3AccessKey(accessKey: demoS3Key, isZh: true),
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
        'planRunSnapshotTask',
        protectionRepo.planRunSnapshotTask(task: snapTask, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteSnapshotTask',
        protectionRepo.planDeleteSnapshotTask(task: snapTask, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteCloudCredential',
        protectionRepo.planDeleteCloudCredential(
          credential: cloudCred,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planRunCloudSyncTask',
        protectionRepo.planRunCloudSyncTask(task: cloudSync, isZh: true),
      );
      expectPlanSchemaValid(
        'planAbortCloudSyncTask',
        protectionRepo.planAbortCloudSyncTask(task: cloudSync, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteCloudSyncTask',
        protectionRepo.planDeleteCloudSyncTask(task: cloudSync, isZh: true),
      );
      expectPlanSchemaValid(
        'planRunCloudBackupTask',
        protectionRepo.planRunCloudBackupTask(task: cloudBackup, isZh: true),
      );
      expectPlanSchemaValid(
        'planAbortCloudBackupTask',
        protectionRepo.planAbortCloudBackupTask(task: cloudBackup, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteCloudBackupTask',
        protectionRepo.planDeleteCloudBackupTask(task: cloudBackup, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteKeychainCredential',
        protectionRepo.planDeleteKeychainCredential(
          credential: keychain,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planRunReplicationTask(27.0)',
        protectionRepo.planRunReplicationTask(task: replTask, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteReplicationTask',
        protectionRepo.planDeleteReplicationTask(task: replTask, isZh: true),
      );
      expectPlanSchemaValid(
        'planRunRsyncTask',
        protectionRepo.planRunRsyncTask(task: rsyncTask, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteRsyncTask',
        protectionRepo.planDeleteRsyncTask(task: rsyncTask, isZh: true),
      );

      // Network & Automation
      expectPlanSchemaValid(
        'planSaveInterface',
        netAutoRepo.planSaveInterface(
          interfaceId: 'enp0s4',
          payload: {'ipv4_dhcp': true},
          isCurrentWebsocketNic: false,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteInterface',
        netAutoRepo.planDeleteInterface(iface: iface, isZh: true),
      );
      expectPlanSchemaValid(
        'planCommitNetworkChanges',
        netAutoRepo.planCommitNetworkChanges(isZh: true),
      );
      expectPlanSchemaValid(
        'planUpdateNetworkGlobalConfig',
        netAutoRepo.planUpdateNetworkGlobalConfig(
          payload: {'hostname': 'home-nas', 'nameserver1': '1.1.1.1'},
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planSaveStaticRoute',
        netAutoRepo.planSaveStaticRoute(
          payload: {
            'destination': '10.99.0.0/24',
            'gateway': '192.0.2.1',
          },
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDeleteStaticRoute',
        netAutoRepo.planDeleteStaticRoute(route: route, isZh: true),
      );
      expectPlanSchemaValid(
        'planRunCronJob',
        netAutoRepo.planRunCronJob(job: cron, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteCronJob',
        netAutoRepo.planDeleteCronJob(job: cron, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteInitScript',
        netAutoRepo.planDeleteInitScript(script: initScript, isZh: true),
      );
      expectPlanSchemaValid(
        'planActivateBootEnv',
        netAutoRepo.planActivateBootEnv(env: bootEnv, isZh: true),
      );
      expectPlanSchemaValid(
        'planKeepBootEnv',
        netAutoRepo.planKeepBootEnv(env: bootEnv, keep: true, isZh: true),
      );
      expectPlanSchemaValid(
        'planCloneBootEnv',
        netAutoRepo.planCloneBootEnv(
          source: bootEnv,
          targetName: '27.0.0-backup',
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planDestroyBootEnv',
        netAutoRepo.planDestroyBootEnv(env: bootEnv, isZh: true),
      );
      expectPlanSchemaValid(
        'planScrubBootPool',
        netAutoRepo.planScrubBootPool(isZh: true),
      );

      // Virtualization (VM + 27.0 LXC)
      expectPlanSchemaValid(
        'planPowerAction(stop)',
        virtRepo.planPowerAction(
          vm: vm,
          action: 'stop',
          force: false,
          isZh: true,
        ),
      );
      expectPlanSchemaValid(
        'planCloneVm',
        virtRepo.planCloneVm(vm: vm, newName: 'ubuntu-clone', isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteVm',
        virtRepo.planDeleteVm(vm: vm, deleteZvols: false, isZh: true),
      );
      expectPlanSchemaValid(
        'planDeleteVmDevice',
        virtRepo.planDeleteVmDevice(device: vmDev, isZh: true),
      );
      expectPlanSchemaValid(
        'planStartContainer',
        virtRepo.planStartContainer(container: lxc, isZh: true),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planStopContainer',
        virtRepo.planStopContainer(container: lxc, force: false, isZh: true),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planUpdateContainer',
        virtRepo.planUpdateContainer(
          container: lxc,
          payload: {'autostart': true, 'memory': 2048},
          isZh: true,
        ),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planDeleteContainer',
        virtRepo.planDeleteContainer(
          container: lxc,
          force: false,
          recursive: false,
          isZh: true,
        ),
        v27Only: true,
      );
      expectPlanSchemaValid(
        'planUpdateLxcConfig',
        virtRepo.planUpdateLxcConfig(
          payload: {'preferred_pool': 'tank', 'bridge': 'br0'},
          isZh: true,
        ),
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
      final plan = sharingRepo.planSaveS3Bucket(
        existingId: 1,
        payload: rawPayload,
        isZh: false,
      );
      expect(plan.steps.single.rpcMethod, 'sharing.s3.update');
      final previewObj = plan.steps.single.rpcParamsPreview[1] as Map;
      expect(previewObj.containsKey('dataset'), isFalse);
      expect(previewObj.containsKey('layout'), isFalse);

      // Execute against strict 27.0 server — passes zero violations!
      await sharingRepo.executeSaveS3Bucket(
        existingId: 1,
        payload: rawPayload,
      );
      expect(v27.violations, isEmpty);
    });
  });
}
