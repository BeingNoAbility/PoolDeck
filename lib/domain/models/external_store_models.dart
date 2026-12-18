import 'package:pooldeck/domain/models/localized_message.dart';

/// Hard download size cap (50 MB) for third-party `x-casaos` store archives.
const int kExternalStoreMaxDownloadBytes = 50 * 1024 * 1024;

/// Hard decompressed total size cap (50 MB) protecting against ZIP bombs.
const int kExternalStoreMaxDecompressedBytes = 50 * 1024 * 1024;

/// Hard per-YAML cap (512 KB) inside third-party store archives.
const int kExternalStoreMaxSingleYamlBytes = 512 * 1024;

/// Security exception thrown when a third-party app store ZIP violates size
/// caps or attempts a ZIP Slip directory traversal attack.
class UnsafeExternalStoreArchiveException implements Exception {
  const UnsafeExternalStoreArchiveException(this.message);
  final String message;

  @override
  String toString() => 'UnsafeExternalStoreArchiveException: $message';
}

/// Curated opt-in preset definition for well-known `x-casaos` repositories.
class ExternalStorePreset {
  const ExternalStorePreset({
    required this.id,
    required this.name,
    required this.zipUrl,
    required this.descriptionEn,
    required this.descriptionMessage,
  });

  final String id;
  final String name;
  final String zipUrl;
  final String descriptionEn;
  final LocalizedMessage descriptionMessage;
}

/// Built-in opt-in `x-casaos` store presets (NEVER auto-enabled at startup).
const List<ExternalStorePreset> kBuiltInExternalStorePresets = [
  ExternalStorePreset(
    id: 'casaos-official',
    name: 'CasaOS AppStore',
    zipUrl:
        'https://github.com/IceWhaleTech/CasaOS-AppStore/releases/latest/download/main.zip',
    descriptionEn:
        'Official CasaOS community catalog (~180 popular home apps, ~1.5 MB release ZIP).',
    descriptionMessage:
        LocalizedMessage(DomainModelL10nKey.extStoreCasaOsDesc),
  ),
  ExternalStorePreset(
    id: 'linuxserver-casaos',
    name: 'LinuxServer.io AppStore',
    zipUrl:
        'https://github.com/WisdomSky/LinuxServer-AppStore/archive/refs/heads/main.zip',
    descriptionEn:
        '240+ actively maintained LinuxServer.io Docker Compose apps (~2.9 MB ZIP).',
    descriptionMessage:
        LocalizedMessage(DomainModelL10nKey.extStoreLinuxServerDesc),
  ),
  ExternalStorePreset(
    id: 'casaos-appstore-play',
    name: 'CasaOS AppStore Play',
    zipUrl:
        'https://github.com/Cp0204/CasaOS-AppStore-Play/releases/latest/download/AppStore.zip',
    descriptionEn:
        'Popular bilingual community Docker Compose catalog (~150 apps, ~0.2 MB release ZIP).',
    descriptionMessage:
        LocalizedMessage(DomainModelL10nKey.extStoreBigBearDesc),
  ),
  ExternalStorePreset(
    id: 'casaos-coolstore',
    name: 'CasaOS Coolstore',
    zipUrl:
        'https://github.com/WisdomSky/CasaOS-Coolstore/archive/refs/heads/main.zip',
    descriptionEn:
        'Curated third-party self-hosted apps by WisdomSky (~60 apps, ~1.3 MB ZIP).',
    descriptionMessage:
        LocalizedMessage(DomainModelL10nKey.extStoreWisdomSkyDesc),
  ),
];

/// Persisted user subscription for a third-party `x-casaos` ZIP app store.
class ExternalAppStoreSource {
  const ExternalAppStoreSource({
    required this.id,
    required this.name,
    required this.zipUrl,
    this.mirrorPrefix = '',
    this.lastSyncedAt,
    this.appCount = 0,
  });

  final String id;
  final String name;
  final String zipUrl;
  final String mirrorPrefix;
  final DateTime? lastSyncedAt;
  final int appCount;

  Uri get effectiveDownloadUri {
    final cleanUrl = zipUrl.trim();
    final prefix = mirrorPrefix.trim();
    if (prefix.isEmpty) return Uri.parse(cleanUrl);
    final normPrefix = prefix.endsWith('/') ? prefix : '$prefix/';
    return Uri.parse('$normPrefix$cleanUrl');
  }

  ExternalAppStoreSource copyWith({
    String? name,
    String? zipUrl,
    String? mirrorPrefix,
    DateTime? lastSyncedAt,
    int? appCount,
  }) {
    return ExternalAppStoreSource(
      id: id,
      name: name ?? this.name,
      zipUrl: zipUrl ?? this.zipUrl,
      mirrorPrefix: mirrorPrefix ?? this.mirrorPrefix,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      appCount: appCount ?? this.appCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'zipUrl': zipUrl,
        'mirrorPrefix': mirrorPrefix,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        'appCount': appCount,
      };

  factory ExternalAppStoreSource.fromJson(Map<String, dynamic> json) {
    return ExternalAppStoreSource(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      zipUrl: json['zipUrl']?.toString() ?? '',
      mirrorPrefix: json['mirrorPrefix']?.toString() ?? '',
      lastSyncedAt: json['lastSyncedAt'] != null
          ? DateTime.tryParse(json['lastSyncedAt'].toString())
          : null,
      appCount: (json['appCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Locally cached third-party app entry parsed from an `x-casaos` Compose file.
class ExternalStoreAppEntry {
  const ExternalStoreAppEntry({
    required this.sourceId,
    required this.sourceName,
    required this.appKey,
    required this.titleEn,
    required this.titleZh,
    required this.taglineEn,
    required this.taglineZh,
    required this.category,
    required this.iconUrl,
    required this.author,
    required this.portMap,
    required this.composeYaml,
  });

  final String sourceId;
  final String sourceName;
  final String appKey;
  final String titleEn;
  final String titleZh;
  final String taglineEn;
  final String taglineZh;
  final String category;
  final String iconUrl;
  final String author;
  final String portMap;
  final String composeYaml;

  String displayTitle({required bool preferChineseMetadata}) {
    if (preferChineseMetadata && titleZh.isNotEmpty) return titleZh;
    if (titleEn.isNotEmpty) return titleEn;
    if (titleZh.isNotEmpty) return titleZh;
    return appKey;
  }

  String displayTagline({required bool preferChineseMetadata}) {
    if (preferChineseMetadata && taglineZh.isNotEmpty) return taglineZh;
    if (taglineEn.isNotEmpty) return taglineEn;
    return taglineZh;
  }

  Map<String, dynamic> toJson() => {
        'sourceId': sourceId,
        'sourceName': sourceName,
        'appKey': appKey,
        'titleEn': titleEn,
        'titleZh': titleZh,
        'taglineEn': taglineEn,
        'taglineZh': taglineZh,
        'category': category,
        'iconUrl': iconUrl,
        'author': author,
        'portMap': portMap,
        'composeYaml': composeYaml,
      };

  factory ExternalStoreAppEntry.fromJson(Map<String, dynamic> json) {
    return ExternalStoreAppEntry(
      sourceId: json['sourceId']?.toString() ?? '',
      sourceName: json['sourceName']?.toString() ?? '',
      appKey: json['appKey']?.toString() ?? '',
      titleEn: json['titleEn']?.toString() ?? '',
      titleZh: json['titleZh']?.toString() ?? '',
      taglineEn: json['taglineEn']?.toString() ?? '',
      taglineZh: json['taglineZh']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Utilities',
      iconUrl: json['iconUrl']?.toString() ?? '',
      author: json['author']?.toString() ?? '',
      portMap: json['portMap']?.toString() ?? '',
      composeYaml: json['composeYaml']?.toString() ?? '',
    );
  }
}
