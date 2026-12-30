
/// Lightweight read-only filesystem entry returned by TrueNAS `filesystem.listdir`.
class FileEntryDto {
  const FileEntryDto({
    required this.name,
    required this.path,
    required this.type,
    this.sizeBytes = 0,
    this.mtime,
  });

  final String name;
  final String path;
  final String type; // DIRECTORY, FILE, SYMLINK, OTHER
  final int sizeBytes;
  final DateTime? mtime;

  bool get isDirectory => type == 'DIRECTORY';
  bool get isFile => type == 'FILE';

  factory FileEntryDto.fromJson(Map<String, dynamic> json) {
    DateTime? parsedMtime;
    final rawMtime = json['mtime'];
    if (rawMtime is num && rawMtime > 0) {
      parsedMtime = DateTime.fromMillisecondsSinceEpoch(
        (rawMtime.toDouble() * 1000).round(),
      );
    }
    return FileEntryDto(
      name: json['name']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'OTHER').toUpperCase(),
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      mtime: parsedMtime,
    );
  }
}

// --- Official TrueNAS Catalog, Container Logs & File Operations DTOs ---

/// Summary of an official TrueNAS Catalog application returned by `app.available`.
class CatalogAppSummaryDto {
  const CatalogAppSummaryDto({
    required this.name,
    required this.title,
    required this.train,
    this.latestVersion = '',
    this.latestAppVersion = '',
    this.latestHumanVersion = '',
    this.categories = const [],
    this.tags = const [],
    this.description = '',
    this.iconUrl = '',
    this.homeUrl = '',
    this.recommended = false,
    this.installed = false,
    this.healthy = true,
    this.popularityRank = 0,
    this.risks = const [],
  });

  final String name;
  final String title;
  final String train;
  final String latestVersion;
  final String latestAppVersion;
  final String latestHumanVersion;
  final List<String> categories;
  final List<String> tags;
  final String description;
  final String iconUrl;
  final String homeUrl;
  final bool recommended;
  final bool installed;
  final bool healthy;
  final int popularityRank;
  final List<String> risks;

  factory CatalogAppSummaryDto.fromJson(
    Map<String, dynamic> json, {
    String? fallbackTrain,
  }) {
    final rawCats = json['categories'];
    final rawTags = json['tags'];
    final rawRisks = json['risks'];
    final rawTrain = json['train']?.toString().trim();
    final effectiveTrain = (rawTrain != null && rawTrain.isNotEmpty)
        ? rawTrain
        : (fallbackTrain != null && fallbackTrain.trim().isNotEmpty
            ? fallbackTrain.trim()
            : 'stable');
    return CatalogAppSummaryDto(
      name: json['name']?.toString() ?? '',
      title: json['title']?.toString() ?? json['name']?.toString() ?? '',
      train: effectiveTrain,
      latestVersion: json['latest_version']?.toString() ?? '',
      latestAppVersion: json['latest_app_version']?.toString() ?? '',
      latestHumanVersion: json['latest_human_version']?.toString() ??
          json['latest_version']?.toString() ??
          '',
      categories: rawCats is List
          ? rawCats.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : const [],
      tags: rawTags is List
          ? rawTags.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : const [],
      description: json['description']?.toString() ?? '',
      iconUrl: json['icon_url']?.toString() ?? '',
      homeUrl: json['home']?.toString() ?? '',
      recommended: json['recommended'] as bool? ?? false,
      installed: json['installed'] as bool? ?? false,
      healthy: json['healthy'] as bool? ?? true,
      popularityRank: (json['popularity_rank'] as num?)?.toInt() ?? 0,
      risks: rawRisks is List
          ? rawRisks
              .whereType<Map>()
              .map((r) => r['label']?.toString() ?? r['key']?.toString() ?? '')
              .where((s) => s.isNotEmpty)
              .toList()
          : const [],
    );
  }
}

/// Single question node inside TrueNAS `catalog.get_app_details` `schema.questions`.
class CatalogQuestionDto {
  const CatalogQuestionDto({
    required this.variable,
    required this.label,
    required this.type,
    this.description = '',
    this.required = false,
    this.defaultValue,
    this.isPrivate = false,
    this.enumValues = const [],
    this.attrs = const [],
    this.hasShowIf = false,
    this.minItems = 0,
  });

  final String variable;
  final String label;
  final String type; // string, int, boolean, dict, list, hostpath, ...
  final String description;
  final bool required;
  final dynamic defaultValue;
  final bool isPrivate;
  final List<({String value, String description})> enumValues;
  final List<CatalogQuestionDto> attrs;
  final bool hasShowIf;
  final int minItems;

  factory CatalogQuestionDto.fromJson(Map<String, dynamic> json) {
    final schema = json['schema'] is Map
        ? Map<String, dynamic>.from(json['schema'] as Map)
        : const <String, dynamic>{};
    final rawEnums = schema['enum'];
    final enums = <({String value, String description})>[];
    if (rawEnums is List) {
      for (final e in rawEnums.whereType<Map>()) {
        final v = e['value']?.toString() ?? '';
        final d = e['description']?.toString() ?? v;
        enums.add((value: v, description: d));
      }
    }
    final rawAttrs = schema['attrs'];
    final subAttrs = rawAttrs is List
        ? rawAttrs
            .whereType<Map>()
            .map((m) => CatalogQuestionDto.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const <CatalogQuestionDto>[];

    final showIf = schema['show_if'] ?? json['show_if'];
    final hasShowIf = showIf is List && showIf.isNotEmpty;
    final rawMinItems = schema['min_items'] ?? schema['minItems'];
    final parsedMinItems = (rawMinItems is num && rawMinItems.toInt() > 0)
        ? rawMinItems.toInt()
        : (schema['empty'] == false ? 1 : 0);

    return CatalogQuestionDto(
      variable: json['variable']?.toString() ?? '',
      label: json['label']?.toString() ?? json['variable']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      type: (schema['type']?.toString() ?? 'string').toLowerCase(),
      required: schema['required'] as bool? ?? false,
      defaultValue: schema['default'],
      isPrivate: schema['private'] as bool? ?? false,
      enumValues: enums,
      attrs: subAttrs,
      hasShowIf: hasShowIf,
      minItems: parsedMinItems,
    );
  }
}

/// Full official app details from `catalog.get_app_details`.
class CatalogAppDetailsDto {
  const CatalogAppDetailsDto({
    required this.summary,
    required this.latestVersionKey,
    this.questions = const [],
    this.defaultValues = const {},
  });

  final CatalogAppSummaryDto summary;
  final String latestVersionKey;
  final List<CatalogQuestionDto> questions;
  final Map<String, dynamic> defaultValues;

  factory CatalogAppDetailsDto.fromJson(
    Map<String, dynamic> json, {
    String? fallbackTrain,
  }) {
    final summary = CatalogAppSummaryDto.fromJson(
      json,
      fallbackTrain: fallbackTrain,
    );
    final versions = json['versions'] is Map
        ? Map<String, dynamic>.from(json['versions'] as Map)
        : const <String, dynamic>{};
    String versionKey = summary.latestVersion;
    Map<String, dynamic> versionBody = const {};
    if (versions.isNotEmpty) {
      if (versions.containsKey(versionKey) && versions[versionKey] is Map) {
        versionBody = Map<String, dynamic>.from(versions[versionKey] as Map);
      } else {
        versionKey = versions.keys.first;
        if (versions[versionKey] is Map) {
          versionBody = Map<String, dynamic>.from(versions[versionKey] as Map);
        }
      }
    }
    final schema = versionBody['schema'] is Map
        ? Map<String, dynamic>.from(versionBody['schema'] as Map)
        : const <String, dynamic>{};
    final rawQuestions = schema['questions'];
    final questions = rawQuestions is List
        ? rawQuestions
            .whereType<Map>()
            .map((m) => CatalogQuestionDto.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const <CatalogQuestionDto>[];
    final rawValues = versionBody['values'];
    final defaultValues = rawValues is Map
        ? Map<String, dynamic>.from(rawValues)
        : const <String, dynamic>{};

    return CatalogAppDetailsDto(
      summary: summary,
      latestVersionKey: versionKey,
      questions: questions,
      defaultValues: defaultValues,
    );
  }
}

/// Upgrade diff summary returned by `app.upgrade_summary`.
class AppUpgradeSummaryDto {
  const AppUpgradeSummaryDto({
    this.latestVersion = '',
    this.latestHumanVersion = '',
    this.upgradeVersion = '',
    this.upgradeHumanVersion = '',
    this.changelog = '',
    this.availableVersions = const [],
  });

  final String latestVersion;
  final String latestHumanVersion;
  final String upgradeVersion;
  final String upgradeHumanVersion;
  final String changelog;
  final List<String> availableVersions;

  factory AppUpgradeSummaryDto.fromJson(Map<String, dynamic> json) {
    final rawAvail = json['available_versions_for_upgrade'];
    final avail = <String>[];
    if (rawAvail is List) {
      for (final item in rawAvail) {
        if (item is Map && item['version'] != null) {
          avail.add(item['version'].toString());
        } else if (item != null) {
          avail.add(item.toString());
        }
      }
    }
    return AppUpgradeSummaryDto(
      latestVersion: json['latest_version']?.toString() ?? '',
      latestHumanVersion: json['latest_human_version']?.toString() ?? '',
      upgradeVersion: json['upgrade_version']?.toString() ?? '',
      upgradeHumanVersion: json['upgrade_human_version']?.toString() ?? '',
      changelog: json['changelog']?.toString() ?? '',
      availableVersions: avail,
    );
  }
}

/// Outdated container image report returned by `app.outdated_docker_images`.
class OutdatedAppImageDto {
  const OutdatedAppImageDto({
    required this.imageName,
    this.currentTag = '',
    this.updateAvailable = true,
  });

  final String imageName;
  final String currentTag;
  final bool updateAvailable;
}

/// Rich container metadata parsed from TrueNAS 25.10 `app.container_ids` Map.
class ContainerInfoDto {
  const ContainerInfoDto({
    required this.id,
    required this.serviceName,
    this.state = 'running',
  });

  final String id;
  final String serviceName;
  final String state;
}

/// Single real-time log line emitted by `app.container_log_follow`.
class ContainerLogLineDto {
  const ContainerLogLineDto({
    required this.data,
    this.timestamp,
    this.containerId = '',
  });

  final String data;
  final DateTime? timestamp;
  final String containerId;
}

/// File/directory metadata returned by `filesystem.stat`.
class FileStatDto {
  const FileStatDto({
    required this.realpath,
    required this.type,
    required this.sizeBytes,
    this.mtime,
    this.user = '',
    this.group = '',
    this.hasAcl = false,
  });

  final String realpath;
  final String type;
  final int sizeBytes;
  final DateTime? mtime;
  final String user;
  final String group;
  final bool hasAcl;

  bool get isDirectory => type == 'DIRECTORY';
  bool get isFile => type == 'FILE';

  factory FileStatDto.fromJson(Map<String, dynamic> json) {
    DateTime? parsedMtime;
    final rawMtime = json['mtime'];
    if (rawMtime is num && rawMtime > 0) {
      parsedMtime = DateTime.fromMillisecondsSinceEpoch(
        (rawMtime.toDouble() * 1000).round(),
      );
    }
    return FileStatDto(
      realpath: json['realpath']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'OTHER').toUpperCase(),
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      mtime: parsedMtime,
      user: json['user']?.toString() ?? '',
      group: json['group']?.toString() ?? '',
      hasAcl: json['acl'] as bool? ?? false,
    );
  }
}
