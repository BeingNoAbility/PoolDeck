import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';

class DatasetDto {
  const DatasetDto({
    required this.id,
    required this.name,
    required this.pool,
    required this.mountpoint,
    required this.comments,
    required this.usedBytes,
    required this.availableBytes,
    required this.aclType,
    required this.aclMode,
    this.type = 'FILESYSTEM',
    this.isEncrypted = false,
    this.locked = false,
    this.recordSize = '',
    this.compression = '',
    this.quotaBytes = 0,
    this.refQuotaBytes = 0,
    this.atime = '',
    this.sync = '',
    this.encryptionRoot = '',
    this.keyFormat = '',
    this.keyLoaded = false,
  });

  final String id;
  final String name;
  final String pool;
  final String mountpoint;
  final String comments;
  final int usedBytes;
  final int availableBytes;
  final String aclType;
  final String aclMode;
  final String type; // FILESYSTEM or VOLUME (ZVOL)
  final bool isEncrypted;
  final bool locked;
  final String recordSize;
  final String compression;
  final int quotaBytes;
  final int refQuotaBytes;
  final String atime;
  final String sync;
  final String encryptionRoot;
  final String keyFormat; // PASSPHRASE, HEX, or empty
  final bool keyLoaded;

  bool get isZvol => type.toUpperCase() == 'VOLUME';

  /// True when this dataset owns its own encryption root (i.e. can be directly
  /// unlocked/locked via `pool.dataset.unlock` / `pool.dataset.lock`).
  bool get isEncryptionRoot =>
      isEncrypted &&
      (encryptionRoot.isEmpty ||
          encryptionRoot == name ||
          encryptionRoot == id);

  bool get isPassphraseEncrypted => keyFormat.toUpperCase() == 'PASSPHRASE';

  int get nestingDepth => name.split('/').length - 1;

  static int _extractParsedInt(dynamic field) {
    if (field is num) return field.toInt();
    if (field is Map && field['parsed'] is num) {
      return (field['parsed'] as num).toInt();
    }
    return 0;
  }

  static String _extractValueString(dynamic field) {
    if (field is String) return field;
    if (field is Map && field['value'] != null) {
      return field['value'].toString();
    }
    return '';
  }

  factory DatasetDto.fromJson(
    Map<String, dynamic> json, {
    TrueNasApiDialect? dialect,
  }) {
    final resolvedComments = dialect != null
        ? dialect.extractDatasetComments(json)
        : () {
            final top = _extractValueString(json['comments']);
            if (top.isNotEmpty) return top;
            final userProps = json['user_properties'];
            if (userProps is Map) {
              return _extractValueString(userProps['comments']);
            }
            return '';
          }();
    return DatasetDto(
      id: json['id']?.toString() ?? json['name']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      pool: json['pool']?.toString() ?? '',
      mountpoint: json['mountpoint']?.toString() ?? '',
      comments: resolvedComments,
      usedBytes: _extractParsedInt(json['used']),
      availableBytes: _extractParsedInt(json['available']),
      aclType: _extractValueString(json['acltype']).toUpperCase(),
      aclMode: _extractValueString(json['aclmode']).toUpperCase(),
      type: (json['type']?.toString() ?? 'FILESYSTEM').toUpperCase(),
      isEncrypted: json['encrypted'] as bool? ?? false,
      locked: json['locked'] as bool? ?? false,
      recordSize: _extractValueString(json['recordsize']),
      compression: _extractValueString(json['compression']),
      quotaBytes: _extractParsedInt(json['quota']),
      refQuotaBytes: _extractParsedInt(json['refquota']),
      atime: _extractValueString(json['atime']).toUpperCase(),
      sync: _extractValueString(json['sync']).toUpperCase(),
      encryptionRoot: json['encryption_root']?.toString() ?? '',
      keyFormat: _extractValueString(json['key_format']).toUpperCase(),
      keyLoaded: json['key_loaded'] as bool? ?? false,
    );
  }
}

class AclEntryDto {
  const AclEntryDto({
    required this.tag,
    required this.type,
    this.id,
    this.who,
    this.basicPerm,
    this.hasAdvancedFlags = false,
    this.rawPerms,
    this.rawFlags,
  });

  final String tag; // owner@, group@, everyone@, USER, GROUP
  final String type; // ALLOW, DENY
  final int? id;
  final String? who;
  final String? basicPerm; // FULL_CONTROL, MODIFY, READ, TRAVERSE
  final bool hasAdvancedFlags;
  final Map<String, dynamic>? rawPerms;
  final Map<String, dynamic>? rawFlags;

  /// Converts this entry back into a clean TrueNAS `filesystem.setacl` DACL map
  /// so non-family ACEs (e.g. `USER/GROUP 568 apps`) can be preserved losslessly.
  Map<String, dynamic> toSetAclEntry() {
    return <String, dynamic>{
      'tag': tag,
      if (id != null) 'id': id,
      'type': type,
      'perms': rawPerms ?? {'BASIC': basicPerm ?? 'READ'},
      'flags': rawFlags ?? const {'BASIC': 'INHERIT'},
    };
  }

  factory AclEntryDto.fromJson(Map<String, dynamic> json) {
    final flags = json['flags'];
    var advanced = false;
    Map<String, dynamic>? rawFlags;
    if (flags is Map) {
      rawFlags = Map<String, dynamic>.from(flags);
      if (flags.containsKey('BASIC')) {
        advanced = false;
      } else {
        // TrueNAS expanded NFSv4 flags always carry 5 boolean keys
        // (FILE_INHERIT, DIRECTORY_INHERIT, NO_PROPAGATE_INHERIT, INHERIT_ONLY,
        // INHERITED). Only flag genuinely non-standard TRUE inheritance flags!
        const standardFlags = {
          'FILE_INHERIT',
          'DIRECTORY_INHERIT',
          'INHERITED',
        };
        advanced = flags.entries.any(
          (e) =>
              e.value == true &&
              !standardFlags.contains(e.key.toString().toUpperCase()),
        );
      }
    }
    String? basic;
    Map<String, dynamic>? rawPerms;
    final perms = json['perms'];
    if (perms is Map) {
      rawPerms = Map<String, dynamic>.from(perms);
      if (perms['BASIC'] != null) {
        basic = perms['BASIC'].toString().toUpperCase();
      } else if (perms['WRITE_ACL'] == true || perms['WRITE_OWNER'] == true) {
        basic = 'FULL_CONTROL';
      } else if (perms['WRITE_DATA'] == true || perms['APPEND_DATA'] == true) {
        basic = 'MODIFY';
      } else if (perms['READ_DATA'] == true) {
        basic = 'READ';
      }
    }
    return AclEntryDto(
      tag: json['tag']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'ALLOW').toUpperCase(),
      id: (json['id'] as num?)?.toInt(),
      who: json['who']?.toString(),
      basicPerm: basic,
      hasAdvancedFlags: advanced,
      rawPerms: rawPerms,
      rawFlags: rawFlags,
    );
  }
}

class FilesystemAclDto {
  const FilesystemAclDto({
    required this.path,
    required this.aclType,
    required this.trivial,
    this.entries = const [],
  });

  final String path;
  final String aclType; // NFS4, POSIX1E
  final bool trivial;
  final List<AclEntryDto> entries;

  factory FilesystemAclDto.fromJson(Map<String, dynamic> json) {
    final rawAcl = json['acl'];
    final entries = rawAcl is List
        ? rawAcl
            .whereType<Map<String, dynamic>>()
            .map(AclEntryDto.fromJson)
            .toList()
        : const <AclEntryDto>[];
    return FilesystemAclDto(
      path: json['path']?.toString() ?? '',
      aclType: (json['acltype']?.toString() ?? 'POSIX1E').toUpperCase(),
      trivial: json['trivial'] as bool? ?? true,
      entries: entries,
    );
  }
}

class SmbShareDto {
  const SmbShareDto({
    required this.id,
    required this.name,
    required this.path,
    required this.comment,
    required this.enabled,
    required this.purpose,
    this.browsable = true,
    this.accessBasedShareEnumeration = false,
    this.guestOk = false,
    this.options = const {},
  });

  final int id;
  final String name;
  final String path;
  final String comment;
  final bool enabled;
  final String purpose;
  final bool browsable;
  final bool accessBasedShareEnumeration;
  final bool guestOk;
  final Map<String, dynamic> options;

  factory SmbShareDto.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final optsMap = rawOpts is Map ? rawOpts : const <dynamic, dynamic>{};
    return SmbShareDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      comment: json['comment']?.toString() ?? '',
      enabled: json['enabled'] as bool? ?? true,
      purpose: json['purpose']?.toString() ?? 'DEFAULT_SHARE',
      browsable: json['browsable'] as bool? ?? true,
      accessBasedShareEnumeration:
          (json['abe'] as bool?) ??
              (json['access_based_share_enumeration'] as bool?) ??
              (optsMap['abe'] as bool?) ??
              false,
      guestOk: (json['guestok'] as bool?) ??
          (optsMap['guestok'] as bool?) ??
          false,
      options: rawOpts is Map
          ? Map<String, dynamic>.from(rawOpts)
          : const <String, dynamic>{},
    );
  }
}

/// A local TrueNAS user (e.g. family member with SMB access or admin).
class NasUserDto {
  const NasUserDto({
    required this.id,
    required this.uid,
    required this.username,
    required this.fullName,
    this.smb = false,
    this.builtin = false,
    this.locked = false,
    this.roles = const [],
    this.email = '',
    this.sshPubKey = '',
    this.twoFactorConfigured = false,
    this.shell = '/usr/sbin/nologin',
    this.home = '',
    this.primaryGroupId,
    this.auxiliaryGroupIds = const [],
  });

  final int id;
  final int uid;
  final String username;
  final String fullName;
  final bool smb;
  final bool builtin;
  final bool locked;
  final List<String> roles;
  final String email;
  final String sshPubKey;
  final bool twoFactorConfigured;
  final String shell;
  final String home;
  final int? primaryGroupId;
  final List<int> auxiliaryGroupIds;

  bool get hasSshPubKey => sshPubKey.trim().isNotEmpty;

  bool get isAdmin => roles.contains('FULL_ADMIN');

  /// True for ANY TrueNAS RBAC administrative/operator account (`FULL_ADMIN`,
  /// `READONLY_ADMIN`, `SHARING_ADMIN`, etc.) so privileged accounts are never
  /// mixed into everyday family SMB member lists.
  bool get isPrivilegedAccount =>
      roles.isNotEmpty &&
      roles.any(
        (r) =>
            r.contains('ADMIN') ||
            r == 'FULL_ADMIN' ||
            r == 'READONLY_ADMIN' ||
            r == 'SHARING_ADMIN',
      );

  factory NasUserDto.fromJson(Map<String, dynamic> json) {
    final rawRoles = json['roles'];
    final roles = rawRoles is List
        ? rawRoles.map((e) => e.toString()).toList()
        : const <String>[];
    final grp = json['group'];
    final primaryGrp = grp is Map
        ? (grp['id'] as num?)?.toInt()
        : (grp as num?)?.toInt();
    final rawGroups = json['groups'];
    final auxGroups = rawGroups is List
        ? rawGroups.whereType<num>().map((e) => e.toInt()).toList(growable: false)
        : const <int>[];
    return NasUserDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      uid: (json['uid'] as num?)?.toInt() ?? 0,
      username: json['username']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? json['username']?.toString() ?? '',
      smb: json['smb'] as bool? ?? false,
      builtin: json['builtin'] as bool? ?? false,
      locked: json['locked'] as bool? ?? false,
      roles: roles,
      email: json['email']?.toString() ?? '',
      sshPubKey: json['sshpubkey']?.toString() ?? '',
      twoFactorConfigured: json['twofactor_auth_configured'] as bool? ?? false,
      shell: json['shell']?.toString() ?? '/usr/sbin/nologin',
      home: json['home']?.toString() ?? '',
      primaryGroupId: primaryGrp,
      auxiliaryGroupIds: auxGroups,
    );
  }
}

/// A ZFS snapshot returned by TrueNAS `pool.snapshot.query` (25.10 & 27.0+).
class SnapshotDto {
  const SnapshotDto({
    required this.id,
    required this.dataset,
    required this.snapshotName,
    this.usedBytes = 0,
    this.referencedBytes = 0,
    this.createdAt,
    this.createTxg,
  });

  final String id; // e.g. "tank/photos@manual-2026-12-08"
  final String dataset;
  final String snapshotName;
  final int usedBytes;
  final int referencedBytes;
  final DateTime? createdAt;
  final int? createTxg;

  static int? _parseNullableInt(dynamic raw) {
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  static int _parsePropInt(Map<String, dynamic> props, String key) {
    final field = props[key];
    final direct = _parseNullableInt(field);
    if (direct != null) return direct;
    if (field is Map) {
      return _parseNullableInt(field['parsed']) ??
          _parseNullableInt(field['rawvalue']) ??
          _parseNullableInt(field['value']) ??
          0;
    }
    return 0;
  }

  static int? _parsePropNullableInt(Map<String, dynamic> props, String key) {
    final field = props[key];
    final direct = _parseNullableInt(field);
    if (direct != null) return direct;
    if (field is Map) {
      return _parseNullableInt(field['parsed']) ??
          _parseNullableInt(field['rawvalue']) ??
          _parseNullableInt(field['value']);
    }
    return null;
  }

  static DateTime? _parseEpochOrIso(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map && raw[r'$date'] is num) {
      return DateTime.fromMillisecondsSinceEpoch((raw[r'$date'] as num).toInt());
    }
    if (raw is num) {
      final n = raw.toInt();
      if (n <= 0) return null;
      return n.abs() >= 1000000000000
          ? DateTime.fromMillisecondsSinceEpoch(n)
          : DateTime.fromMillisecondsSinceEpoch(n * 1000);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      final asInt = int.tryParse(trimmed);
      if (asInt != null && asInt > 0) {
        return asInt.abs() >= 1000000000000
            ? DateTime.fromMillisecondsSinceEpoch(asInt)
            : DateTime.fromMillisecondsSinceEpoch(asInt * 1000);
      }
      return DateTime.tryParse(trimmed);
    }
    return null;
  }

  static DateTime? _parseCreation(dynamic creation) {
    if (creation is Map) {
      return _parseEpochOrIso(creation['parsed']) ??
          _parseEpochOrIso(creation['rawvalue']) ??
          _parseEpochOrIso(creation['value']);
    }
    return _parseEpochOrIso(creation);
  }

  factory SnapshotDto.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? json['name']?.toString() ?? '';
    final props = json['properties'] is Map
        ? Map<String, dynamic>.from(json['properties'] as Map)
        : const <String, dynamic>{};

    final created = _parseCreation(props['creation']);
    final createTxg = _parsePropNullableInt(props, 'createtxg');

    final parts = id.split('@');
    final dataset = json['dataset']?.toString() ?? parts.first;
    final snapName = json['snapshot_name']?.toString() ??
        (parts.length > 1 ? parts.sublist(1).join('@') : id);

    return SnapshotDto(
      id: id,
      dataset: dataset,
      snapshotName: snapName,
      usedBytes: _parsePropInt(props, 'used'),
      referencedBytes: _parsePropInt(props, 'referenced'),
      createdAt: created,
      createTxg: createTxg,
    );
  }
}

/// A scheduled periodic snapshot task (`pool.snapshottask.query`).
class SnapshotTaskDto {
  const SnapshotTaskDto({
    required this.id,
    required this.dataset,
    required this.recursive,
    required this.lifetimeValue,
    required this.lifetimeUnit,
    required this.enabled,
    this.namingSchema = '',
    this.exclude = const [],
    this.scheduleMinute = '00',
    this.scheduleHour = '03',
    this.scheduleDom = '*',
    this.scheduleMonth = '*',
    this.scheduleDow = '*',
    this.scheduleSummary = '',
  });

  final int id;
  final String dataset;
  final bool recursive;
  final int lifetimeValue;
  final String lifetimeUnit; // HOUR, DAY, WEEK, MONTH
  final bool enabled;
  final String namingSchema;
  final List<String> exclude;
  final String scheduleMinute;
  final String scheduleHour;
  final String scheduleDom;
  final String scheduleMonth;
  final String scheduleDow;
  final String scheduleSummary;

  static String _summarizeSchedule(dynamic raw) {
    if (raw is! Map) return '';
    final minute = raw['minute']?.toString() ?? '0';
    final hour = raw['hour']?.toString() ?? '*';
    final dom = raw['dom']?.toString() ?? '*';
    final dow = raw['dow']?.toString() ?? '*';
    if (minute.startsWith('*/')) {
      return 'Every ${minute.substring(2)}m';
    }
    if (hour == '*') {
      return 'Hourly (:$minute)';
    }
    if (dom == '*' && dow == '*') {
      return 'Daily at ${hour.padLeft(2, '0')}:${minute.padLeft(2, '0')}';
    }
    return '$minute $hour $dom * $dow';
  }

  factory SnapshotTaskDto.fromJson(Map<String, dynamic> json) {
    final rawExclude = json['exclude'];
    final exclude = rawExclude is List
        ? rawExclude.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final sched = json['schedule'] is Map ? json['schedule'] as Map : const {};
    return SnapshotTaskDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      dataset: json['dataset']?.toString() ?? '',
      recursive: json['recursive'] as bool? ?? true,
      lifetimeValue: (json['lifetime_value'] as num?)?.toInt() ?? 14,
      lifetimeUnit: (json['lifetime_unit']?.toString() ?? 'DAY').toUpperCase(),
      enabled: json['enabled'] as bool? ?? true,
      namingSchema: json['naming_schema']?.toString() ?? '',
      exclude: exclude,
      scheduleMinute: sched['minute']?.toString() ?? '00',
      scheduleHour: sched['hour']?.toString() ?? '03',
      scheduleDom: sched['dom']?.toString() ?? '*',
      scheduleMonth: sched['month']?.toString() ?? '*',
      scheduleDow: sched['dow']?.toString() ?? '*',
      scheduleSummary: _summarizeSchedule(json['schedule']),
    );
  }
}

