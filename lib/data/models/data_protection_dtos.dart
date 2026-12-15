/// Strongly-typed DTOs for the 3-2-1 Data Protection Hub:
/// - Cloud Sync (`cloudsync.*` & `cloudsync.credentials.*`)
/// - Encrypted Cloud Backup / Restic (`cloud_backup.*`)
/// - ZFS Replication (`replication.*`) & SSH Keychain (`keychaincredential.*`)
/// - Rsync Tasks (`rsynctask.*`)
library;

import 'package:pooldeck/domain/models/localized_message.dart';

/// Common schedule helper normalizing TrueNAS cron map `{minute, hour, dom, month, dow}`.
class CronScheduleDto {
  const CronScheduleDto({
    this.minute = '00',
    this.hour = '03',
    this.dom = '*',
    this.month = '*',
    this.dow = '*',
  });

  final String minute;
  final String hour;
  final String dom;
  final String month;
  final String dow;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'minute': minute,
        'hour': hour,
        'dom': dom,
        'month': month,
        'dow': dow,
      };

  LocalizedMessage get summaryMessage {
    final hh = hour.padLeft(2, '0');
    final mm = minute.padLeft(2, '0');
    if (hour == '*') {
      return LocalizedMessage(DomainModelL10nKey.cronSummaryHourly, {'p0': mm});
    }
    if (dom == '*' && dow == '*') {
      return LocalizedMessage(
        DomainModelL10nKey.cronSummaryDaily,
        {'p0': hh, 'p1': mm},
      );
    }
    if (dow != '*' && dom == '*') {
      return LocalizedMessage(
        DomainModelL10nKey.cronSummaryWeekly,
        {'p0': dow, 'p1': hh, 'p2': mm},
      );
    }
    if (dom != '*') {
      return LocalizedMessage(
        DomainModelL10nKey.cronSummaryMonthly,
        {'p0': dom, 'p1': hh, 'p2': mm},
      );
    }
    return LocalizedMessage.literal('$minute $hour $dom $month $dow');
  }

  factory CronScheduleDto.fromJson(dynamic raw) {
    if (raw is! Map) return const CronScheduleDto();
    return CronScheduleDto(
      minute: raw['minute']?.toString() ?? '00',
      hour: raw['hour']?.toString() ?? '03',
      dom: raw['dom']?.toString() ?? '*',
      month: raw['month']?.toString() ?? '*',
      dow: raw['dow']?.toString() ?? '*',
    );
  }
}

/// Cloud storage provider metadata (`cloudsync.providers`).
class CloudSyncProviderDto {
  const CloudSyncProviderDto({
    required this.name,
    required this.title,
    this.supportsBuckets = true,
  });

  final String name; // S3, B2, WEBDAV, SFTP, ONEDRIVE, ...
  final String title;
  final bool supportsBuckets;

  factory CloudSyncProviderDto.fromJson(Map<String, dynamic> json) {
    final name = (json['name']?.toString() ?? '').toUpperCase();
    return CloudSyncProviderDto(
      name: name,
      title: json['title']?.toString() ?? name,
      supportsBuckets: json['buckets'] as bool? ??
          const {'S3', 'B2', 'GCS', 'STORJ_IX', 'AZUREBLOB'}.contains(name),
    );
  }
}

/// Saved cloud storage credential (`cloudsync.credentials.query`).
class CloudSyncCredentialDto {
  const CloudSyncCredentialDto({
    required this.id,
    required this.name,
    required this.providerType,
    this.attributes = const {},
  });

  final int id;
  final String name;
  final String providerType; // S3, B2, WEBDAV, SFTP, ONEDRIVE, ...
  final Map<String, dynamic> attributes;

  factory CloudSyncCredentialDto.fromJson(Map<String, dynamic> json) {
    final rawProv = json['provider'];
    String provType = 'S3';
    Map<String, dynamic> attrs = const {};
    if (rawProv is Map) {
      provType = (rawProv['type']?.toString() ?? 'S3').toUpperCase();
      attrs = Map<String, dynamic>.from(rawProv)..remove('type');
    } else if (rawProv is String && rawProv.isNotEmpty) {
      provType = rawProv.toUpperCase();
      if (json['attributes'] is Map) {
        attrs = Map<String, dynamic>.from(json['attributes'] as Map);
      }
    }
    return CloudSyncCredentialDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'Cloud Cred #${json['id'] ?? ''}',
      providerType: provType,
      attributes: attrs,
    );
  }
}

/// Full rclone Cloud Sync task (`cloudsync.query`).
class CloudSyncTaskDto {
  const CloudSyncTaskDto({
    required this.id,
    required this.description,
    required this.direction,
    required this.transferMode,
    required this.path,
    required this.credentialsId,
    required this.credentialsName,
    required this.providerType,
    this.bucket = '',
    this.folder = '',
    this.encryption = false,
    this.schedule = const CronScheduleDto(),
    this.enabled = true,
    this.state = 'PENDING',
    this.lastError = '',
  });

  final int id;
  final String description;
  final String direction; // PUSH, PULL
  final String transferMode; // SYNC, COPY, MOVE
  final String path;
  final int credentialsId;
  final String credentialsName;
  final String providerType;
  final String bucket;
  final String folder;
  final bool encryption;
  final CronScheduleDto schedule;
  final bool enabled;
  final String state; // SUCCESS, FINISHED, RUNNING, FAILED, ERROR, PENDING
  final String lastError;

  bool get isRunning => state == 'RUNNING';
  bool get hasError => state == 'ERROR' || state == 'FAILED';

  factory CloudSyncTaskDto.fromJson(Map<String, dynamic> json) {
    final creds = json['credentials'];
    var credId = 0;
    var credName = '';
    var provType = 'CLOUD';
    if (creds is Map) {
      credId = (creds['id'] as num?)?.toInt() ?? 0;
      credName = creds['name']?.toString() ?? '';
      final p = creds['provider'];
      if (p is Map) {
        provType = (p['type']?.toString() ?? 'CLOUD').toUpperCase();
      } else if (p != null) {
        provType = p.toString().toUpperCase();
      }
    } else if (creds is num) {
      credId = creds.toInt();
    }
    final attrs = json['attributes'] is Map
        ? Map<String, dynamic>.from(json['attributes'] as Map)
        : const <String, dynamic>{};
    final st = json['state'];
    final stStr = st is Map
        ? (st['state']?.toString() ?? 'PENDING')
        : (st?.toString() ?? 'PENDING');
    final errStr = st is Map ? (st['error']?.toString() ?? '') : '';

    return CloudSyncTaskDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      description: json['description']?.toString() ?? 'Cloud Sync #${json['id'] ?? ''}',
      direction: (json['direction']?.toString() ?? 'PUSH').toUpperCase(),
      transferMode: (json['transfer_mode']?.toString() ?? 'COPY').toUpperCase(),
      path: json['path']?.toString() ?? '',
      credentialsId: credId,
      credentialsName: credName,
      providerType: provType,
      bucket: attrs['bucket']?.toString() ?? '',
      folder: attrs['folder']?.toString() ?? '',
      encryption: json['encryption'] as bool? ?? false,
      schedule: CronScheduleDto.fromJson(json['schedule']),
      enabled: json['enabled'] as bool? ?? true,
      state: stStr.toUpperCase(),
      lastError: errStr,
    );
  }
}

/// Encrypted deduplicated Restic Cloud Backup task (`cloud_backup.query`).
class CloudBackupTaskDto {
  const CloudBackupTaskDto({
    required this.id,
    required this.description,
    required this.path,
    required this.credentialsId,
    required this.credentialsName,
    required this.providerType,
    this.bucket = '',
    this.folder = '',
    this.keepLast = 5,
    this.schedule = const CronScheduleDto(),
    this.enabled = true,
    this.state = 'PENDING',
    this.lastError = '',
  });

  final int id;
  final String description;
  final String path;
  final int credentialsId;
  final String credentialsName;
  final String providerType;
  final String bucket;
  final String folder;
  final int keepLast;
  final CronScheduleDto schedule;
  final bool enabled;
  final String state;
  final String lastError;

  bool get isRunning => state == 'RUNNING';
  bool get hasError => state == 'ERROR' || state == 'FAILED';

  factory CloudBackupTaskDto.fromJson(Map<String, dynamic> json) {
    final creds = json['credentials'];
    var credId = 0;
    var credName = '';
    var provType = 'CLOUD';
    if (creds is Map) {
      credId = (creds['id'] as num?)?.toInt() ?? 0;
      credName = creds['name']?.toString() ?? '';
      final p = creds['provider'];
      if (p is Map) {
        provType = (p['type']?.toString() ?? 'CLOUD').toUpperCase();
      } else if (p != null) {
        provType = p.toString().toUpperCase();
      }
    } else if (creds is num) {
      credId = creds.toInt();
    }
    final attrs = json['attributes'] is Map
        ? Map<String, dynamic>.from(json['attributes'] as Map)
        : const <String, dynamic>{};
    final st = json['state'];
    final stStr = st is Map
        ? (st['state']?.toString() ?? 'PENDING')
        : (st?.toString() ?? 'PENDING');
    final errStr = st is Map ? (st['error']?.toString() ?? '') : '';

    return CloudBackupTaskDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      description: json['description']?.toString() ?? 'Cloud Backup #${json['id'] ?? ''}',
      path: json['path']?.toString() ?? '',
      credentialsId: credId,
      credentialsName: credName,
      providerType: provType,
      bucket: attrs['bucket']?.toString() ?? '',
      folder: attrs['folder']?.toString() ?? '',
      keepLast: (json['keep_last'] as num?)?.toInt() ?? 5,
      schedule: CronScheduleDto.fromJson(json['schedule']),
      enabled: json['enabled'] as bool? ?? true,
      state: stStr.toUpperCase(),
      lastError: errStr,
    );
  }
}

/// TrueNAS Keychain Credential (SSH Key Pair or SSH Connection) (`keychaincredential.query`).
class KeychainCredentialDto {
  const KeychainCredentialDto({
    required this.id,
    required this.name,
    required this.type,
    this.host = '',
    this.port = 22,
    this.username = 'root',
    this.publicKey = '',
  });

  final int id;
  final String name;
  final String type; // SSH_KEY_PAIR, SSH_CREDENTIALS
  final String host;
  final int port;
  final String username;
  final String publicKey;

  bool get isSshConnection => type == 'SSH_CREDENTIALS';
  bool get isSshKeyPair => type == 'SSH_KEY_PAIR';

  factory KeychainCredentialDto.fromJson(Map<String, dynamic> json) {
    final attrs = json['attributes'] is Map
        ? Map<String, dynamic>.from(json['attributes'] as Map)
        : const <String, dynamic>{};
    return KeychainCredentialDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'Keychain #${json['id'] ?? ''}',
      type: (json['type']?.toString() ?? 'SSH_KEY_PAIR').toUpperCase(),
      host: attrs['host']?.toString() ?? '',
      port: (attrs['port'] as num?)?.toInt() ?? 22,
      username: attrs['username']?.toString() ?? 'root',
      publicKey: attrs['public_key']?.toString() ?? '',
    );
  }
}

/// Full ZFS Replication Task (`replication.query`).
class ReplicationTaskDto {
  const ReplicationTaskDto({
    required this.id,
    required this.name,
    required this.direction,
    required this.transport,
    required this.sourceDatasets,
    required this.targetDataset,
    this.sshCredentialsId,
    this.periodicSnapshotTasks = const [],
    this.alsoIncludeNamingSchema = const [],
    this.namingSchema = const [],
    this.nameRegex = '',
    this.recursive = true,
    this.auto = true,
    this.retentionPolicy = 'SOURCE',
    this.schedule = const CronScheduleDto(),
    this.enabled = true,
    this.state = 'PENDING',
    this.lastError = '',
  });

  final int id;
  final String name;
  final String direction; // PUSH, PULL
  final String transport; // LOCAL, SSH, SSH+NETCAT
  final List<String> sourceDatasets;
  final String targetDataset;
  final int? sshCredentialsId;
  final List<int> periodicSnapshotTasks;
  final List<String> alsoIncludeNamingSchema;
  final List<String> namingSchema;
  final String nameRegex;
  final bool recursive;
  final bool auto;
  final String retentionPolicy; // SOURCE, CUSTOM, NONE
  final CronScheduleDto schedule;
  final bool enabled;
  final String state;
  final String lastError;

  bool get isRunning => state == 'RUNNING';
  bool get hasError => state == 'ERROR' || state == 'FAILED';

  factory ReplicationTaskDto.fromJson(Map<String, dynamic> json) {
    final rawSources = json['source_datasets'];
    final sources = rawSources is List
        ? rawSources.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : const <String>[];
    final sshCred = json['ssh_credentials'];
    final sshCredId = sshCred is Map
        ? (sshCred['id'] as num?)?.toInt()
        : (sshCred as num?)?.toInt();
    final st = json['state'];
    final stStr = st is Map
        ? (st['state']?.toString() ?? 'PENDING')
        : (st?.toString() ?? 'PENDING');
    final errStr = st is Map ? (st['error']?.toString() ?? '') : '';

    final rawPeriodic = json['periodic_snapshot_tasks'];
    final periodicIds = rawPeriodic is List
        ? rawPeriodic
            .map((e) => e is Map ? (e['id'] as num?)?.toInt() : (e as num?)?.toInt())
            .whereType<int>()
            .toList(growable: false)
        : const <int>[];
    final rawAlsoSchema = json['also_include_naming_schema'];
    final alsoSchemas = rawAlsoSchema is List
        ? rawAlsoSchema.map((e) => e.toString()).where((s) => s.isNotEmpty).toList(growable: false)
        : const <String>[];
    final rawPullSchema = json['naming_schema'];
    final pullSchemas = rawPullSchema is List
        ? rawPullSchema.map((e) => e.toString()).where((s) => s.isNotEmpty).toList(growable: false)
        : const <String>[];

    return ReplicationTaskDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'Replication #${json['id'] ?? ''}',
      direction: (json['direction']?.toString() ?? 'PUSH').toUpperCase(),
      transport: (json['transport']?.toString() ?? 'LOCAL').toUpperCase(),
      sourceDatasets: sources,
      targetDataset: json['target_dataset']?.toString() ?? '',
      sshCredentialsId: sshCredId,
      periodicSnapshotTasks: periodicIds,
      alsoIncludeNamingSchema: alsoSchemas,
      namingSchema: pullSchemas,
      nameRegex: json['name_regex']?.toString() ?? '',
      recursive: json['recursive'] as bool? ?? true,
      auto: json['auto'] as bool? ?? true,
      retentionPolicy: (json['retention_policy']?.toString() ?? 'SOURCE').toUpperCase(),
      schedule: CronScheduleDto.fromJson(json['schedule']),
      enabled: json['enabled'] as bool? ?? true,
      state: stStr.toUpperCase(),
      lastError: errStr,
    );
  }
}

/// Rsync Synchronization Task (`rsynctask.query`).
class RsyncTaskDto {
  const RsyncTaskDto({
    required this.id,
    required this.path,
    required this.user,
    required this.mode,
    required this.direction,
    this.remoteHost = '',
    this.remotePort = 22,
    this.remotePath = '',
    this.remoteModule = '',
    this.sshCredentialsId,
    this.sshKeyscan = false,
    this.recursive = true,
    this.compress = true,
    this.delete = false,
    this.desc = '',
    this.schedule = const CronScheduleDto(),
    this.enabled = true,
    this.state = 'PENDING',
    this.lastError = '',
  });

  final int id;
  final String path;
  final String user;
  final String mode; // SSH, MODULE
  final String direction; // PUSH, PULL
  final String remoteHost;
  final int remotePort;
  final String remotePath;
  final String remoteModule;
  final int? sshCredentialsId;
  final bool sshKeyscan;
  final bool recursive;
  final bool compress;
  final bool delete;
  final String desc;
  final CronScheduleDto schedule;
  final bool enabled;
  final String state;
  final String lastError;

  bool get isRunning => state == 'RUNNING';
  bool get hasError => state == 'ERROR' || state == 'FAILED';

  String get displayTitle =>
      desc.trim().isNotEmpty ? desc.trim() : '$path ($direction)';

  factory RsyncTaskDto.fromJson(Map<String, dynamic> json) {
    final sshCred = json['ssh_credentials'];
    final sshCredId = sshCred is Map
        ? (sshCred['id'] as num?)?.toInt()
        : (sshCred as num?)?.toInt();
    final st = json['job'];
    final stStr = st is Map
        ? (st['state']?.toString() ?? 'PENDING')
        : (json['state'] is Map
            ? ((json['state'] as Map)['state']?.toString() ?? 'PENDING')
            : 'PENDING');
    final errStr = st is Map ? (st['error']?.toString() ?? '') : '';

    return RsyncTaskDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      path: json['path']?.toString() ?? '',
      user: json['user']?.toString() ?? 'root',
      mode: (json['mode']?.toString() ?? 'SSH').toUpperCase(),
      direction: (json['direction']?.toString() ?? 'PUSH').toUpperCase(),
      remoteHost: json['remotehost']?.toString() ?? '',
      remotePort: (json['remoteport'] as num?)?.toInt() ?? 22,
      remotePath: json['remotepath']?.toString() ?? '',
      remoteModule: json['remotemodule']?.toString() ?? '',
      sshCredentialsId: sshCredId,
      sshKeyscan: json['ssh_keyscan'] as bool? ?? false,
      recursive: json['recursive'] as bool? ?? true,
      compress: json['compress'] as bool? ?? true,
      delete: json['delete'] as bool? ?? false,
      desc: json['desc']?.toString() ?? '',
      schedule: CronScheduleDto.fromJson(json['schedule']),
      enabled: json['enabled'] as bool? ?? true,
      state: stStr.toUpperCase(),
      lastError: errStr,
    );
  }
}
