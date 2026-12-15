part of 'embedded_demo_truenas_server.dart';

extension _EmbeddedDemoRpcProtection on EmbeddedDemoTrueNasServer {
  bool _tryHandleDataProtectionRpc(
    _DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'replication.query':
        replyOk(List<Map<String, dynamic>>.from(_replicationTasks));
      case 'replication.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final dir = (payload['direction']?.toString() ?? 'PUSH').toUpperCase();
        final periodic = payload['periodic_snapshot_tasks'] is List
            ? (payload['periodic_snapshot_tasks'] as List)
            : const [];
        final alsoSchemas = payload['also_include_naming_schema'] is List
            ? (payload['also_include_naming_schema'] as List)
            : const [];
        final nameRegex = payload['name_regex']?.toString().trim() ?? '';
        if (dir == 'PUSH' &&
            periodic.isEmpty &&
            alsoSchemas.isEmpty &&
            nameRegex.isEmpty) {
          replyErr(
            -32602,
            '[EINVAL] replication_create.periodic_snapshot_tasks: You must bind a periodic snapshot task or provide "also_include_naming_schema" or "name_regex"',
          );
          return true;
        }
        if (periodic.isNotEmpty && payload['schedule'] != null) {
          replyErr(
            -32602,
            '[EINVAL] replication_create.schedule: Schedule cannot be set when periodic_snapshot_tasks is bound',
          );
          return true;
        }
        final created = {
          'id': _nextReplicationId++,
          'state': {'state': 'PENDING'},
          ...payload,
        };
        _replicationTasks.add(created);
        replyOk(created);
      case 'replication.update':
        final rid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedRepl;
        for (final r in _replicationTasks) {
          if (r['id'] == rid) {
            r.addAll(patch);
            updatedRepl = r;
            break;
          }
        }
        replyOk(updatedRepl ?? true);
      case 'replication.delete':
        final rid = (params.first as num).toInt();
        _replicationTasks.removeWhere((r) => r['id'] == rid);
        replyOk(true);
      case 'replication.run':
        if (isV27OrNewer && (params.length < 2 || params[1] is! Map)) {
          replyErr(
            -32602,
            '[EINVAL] replication.run requires 2 arguments (id, options) on TrueNAS 27.0+',
          );
          return true;
        }
        final rid = (params.first as num).toInt();
        for (final r in _replicationTasks) {
          if (r['id'] == rid) r['state'] = {'state': 'FINISHED'};
        }
        final rJob = _nextJobId++;
        _jobs[rJob] = {
          'id': rJob,
          'method': 'replication.run',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Replication #$rid finished.'},
          'result': true,
          'error': null,
        };
        replyOk(rJob);
      case 'cloudsync.providers':
        replyOk([
          {'name': 'S3', 'title': 'Amazon S3 / S3-Compatible (Aliyun OSS, MinIO, R2)', 'buckets': true},
          {'name': 'B2', 'title': 'Backblaze B2', 'buckets': true},
          {'name': 'WEBDAV', 'title': 'WebDAV (Nextcloud / Jianguoyun)', 'buckets': false},
          {'name': 'SFTP', 'title': 'SFTP / SSH Remote Server', 'buckets': false},
          {'name': 'ONEDRIVE', 'title': 'Microsoft OneDrive', 'buckets': false},
          {'name': 'GCS', 'title': 'Google Cloud Storage', 'buckets': true},
        ]);
      case 'cloudsync.credentials.query':
        replyOk(List<Map<String, dynamic>>.from(_cloudCredentials));
      case 'cloudsync.credentials.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final created = {'id': _nextCloudCredId++, ...payload};
        _cloudCredentials.add(created);
        replyOk(created);
      case 'cloudsync.credentials.update':
        final cid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedCred;
        for (final c in _cloudCredentials) {
          if (c['id'] == cid) {
            c.addAll(patch);
            updatedCred = c;
            break;
          }
        }
        replyOk(updatedCred ?? true);
      case 'cloudsync.credentials.delete':
        final cid = (params.first as num).toInt();
        _cloudCredentials.removeWhere((c) => c['id'] == cid);
        replyOk(true);
      case 'cloudsync.credentials.verify':
        replyOk({'valid': true, 'excerpt': 'Connection verified OK (Demo).'});
      case 'cloudsync.query':
        replyOk(List<Map<String, dynamic>>.from(_cloudSyncTasks));
      case 'cloudsync.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final credId = (payload['credentials'] as num?)?.toInt();
        final matchedCred = _cloudCredentials.cast<Map<String, dynamic>?>().firstWhere(
              (c) => c != null && c['id'] == credId,
              orElse: () => null,
            );
        final created = {
          'id': _nextCloudSyncId++,
          'state': {'state': 'PENDING'},
          ...payload,
          'credentials': ?matchedCred,
        };
        _cloudSyncTasks.add(created);
        replyOk(created);
      case 'cloudsync.update':
        final tid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedSync;
        for (final t in _cloudSyncTasks) {
          if (t['id'] == tid) {
            t.addAll(patch);
            updatedSync = t;
            break;
          }
        }
        replyOk(updatedSync ?? true);
      case 'cloudsync.delete':
        final tid = (params.first as num).toInt();
        _cloudSyncTasks.removeWhere((t) => t['id'] == tid);
        replyOk(true);
      case 'cloudsync.sync':
        final tid = (params.first as num).toInt();
        for (final t in _cloudSyncTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'FINISHED'};
        }
        final cJob = _nextJobId++;
        _jobs[cJob] = {
          'id': cJob,
          'method': 'cloudsync.sync',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Cloud Sync #$tid completed.'},
          'result': true,
          'error': null,
        };
        replyOk(cJob);
      case 'cloudsync.abort':
        final tid = (params.first as num).toInt();
        for (final t in _cloudSyncTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'ABORTED'};
        }
        replyOk(true);
      case 'cloud_backup.query':
        replyOk(List<Map<String, dynamic>>.from(_cloudBackupTasks));
      case 'cloud_backup.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final credId = (payload['credentials'] as num?)?.toInt();
        final matchedCred = _cloudCredentials.cast<Map<String, dynamic>?>().firstWhere(
              (c) => c != null && c['id'] == credId,
              orElse: () => null,
            );
        final created = {
          'id': _nextCloudBackupId++,
          'state': {'state': 'PENDING'},
          ...payload,
          'credentials': ?matchedCred,
        };
        _cloudBackupTasks.add(created);
        replyOk(created);
      case 'cloud_backup.update':
        final tid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedCb;
        for (final t in _cloudBackupTasks) {
          if (t['id'] == tid) {
            t.addAll(patch);
            updatedCb = t;
            break;
          }
        }
        replyOk(updatedCb ?? true);
      case 'cloud_backup.delete':
        final tid = (params.first as num).toInt();
        _cloudBackupTasks.removeWhere((t) => t['id'] == tid);
        replyOk(true);
      case 'cloud_backup.sync':
        final tid = (params.first as num).toInt();
        for (final t in _cloudBackupTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'FINISHED'};
        }
        final cbJob = _nextJobId++;
        _jobs[cbJob] = {
          'id': cbJob,
          'method': 'cloud_backup.sync',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Encrypted Cloud Backup #$tid finished.'},
          'result': true,
          'error': null,
        };
        replyOk(cbJob);
      case 'cloud_backup.abort':
        final tid = (params.first as num).toInt();
        for (final t in _cloudBackupTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'ABORTED'};
        }
        replyOk(true);
      case 'keychaincredential.query':
        replyOk(List<Map<String, dynamic>>.from(_keychainCredentials));
      case 'keychaincredential.create':
      case 'keychaincredential.setup_ssh_connection':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final created = {'id': _nextKeychainId++, ...payload};
        _keychainCredentials.add(created);
        replyOk(created);
      case 'keychaincredential.update':
        final kid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedKc;
        for (final k in _keychainCredentials) {
          if (k['id'] == kid) {
            k.addAll(patch);
            updatedKc = k;
            break;
          }
        }
        replyOk(updatedKc ?? true);
      case 'keychaincredential.delete':
        final kid = (params.first as num).toInt();
        _keychainCredentials.removeWhere((k) => k['id'] == kid);
        replyOk(true);
      case 'keychaincredential.generate_ssh_key_pair':
        replyOk({
          'private_key':
              '-----BEGIN OPENSSH PRIVATE KEY-----\nDEMO-GENERATED-ED25519-PRIVATE-KEY\n-----END OPENSSH PRIVATE KEY-----',
          'public_key':
              'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGeneratedByPoolDeckDemoKeyPair pooldeck@demo',
        });
      case 'keychaincredential.remote_ssh_host_key_scan':
        final arg = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : const <String, dynamic>{};
        final host = arg['host']?.toString() ?? '192.168.1.99';
        replyOk('$host ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDemoScannedHostKey');
      case 'rsynctask.query':
        replyOk(List<Map<String, dynamic>>.from(_rsyncTasks));
      case 'rsynctask.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        if (payload.containsKey('ssh_connect_mode')) {
          replyErr(
            -32602,
            '[EINVAL] rsynctask_create: Additional property ssh_connect_mode not allowed',
          );
          return true;
        }
        final mode = (payload['mode']?.toString() ?? 'MODULE').toUpperCase();
        if (mode == 'SSH' &&
            payload['ssh_credentials'] == null &&
            payload['remoteport'] == null) {
          replyErr(
            -32602,
            '[EINVAL] rsync_task_create.remoteport: This field is required',
          );
          return true;
        }
        final created = {
          'id': _nextRsyncId++,
          'job': {'state': 'PENDING'},
          ...payload,
        };
        _rsyncTasks.add(created);
        replyOk(created);
      case 'rsynctask.update':
        final tid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedRsync;
        for (final r in _rsyncTasks) {
          if (r['id'] == tid) {
            r.addAll(patch);
            updatedRsync = r;
            break;
          }
        }
        replyOk(updatedRsync ?? true);
      case 'rsynctask.delete':
        final tid = (params.first as num).toInt();
        _rsyncTasks.removeWhere((r) => r['id'] == tid);
        replyOk(true);
      case 'rsynctask.run':
        final tid = (params.first as num).toInt();
        for (final r in _rsyncTasks) {
          if (r['id'] == tid) r['job'] = {'state': 'FINISHED'};
        }
        final rsJob = _nextJobId++;
        _jobs[rsJob] = {
          'id': rsJob,
          'method': 'rsynctask.run',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Rsync task #$tid completed.'},
          'result': true,
          'error': null,
        };
        replyOk(rsJob);
      default:
        return false;
    }
    return true;
  }
}
