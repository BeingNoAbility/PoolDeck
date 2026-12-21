import 'package:pooldeck/data/models/truenas_dtos.dart';

/// Semantic destination kinds resolved from a TrueNAS [AlertDto].
enum AlertDestinationKind {
  systemUpdate,
  storagePools,
  storageDatasets,
  protectionReplication,
  protectionCloudSync,
  protectionCloudBackup,
  protectionRsync,
  protectionSnapshots,
  appsInstalled,
  appsMarketplace,
  spacesSmb,
  spacesNfs,
  spacesAccounts,
  virtualization,
  systemNotifications,
  systemNetwork,
  systemSecurity,
  systemServices,
  systemAutomation,
  systemGeneral,
  systemAudit,
}

/// Sealed navigation target for an alert in the Activity Center.
sealed class AlertDestination {
  const AlertDestination({required this.kind});
  final AlertDestinationKind kind;
}

/// Navigates via GoRouter to [route].
final class RouteAlertDestination extends AlertDestination {
  const RouteAlertDestination({
    required super.kind,
    required this.route,
  });

  final String route;
}

/// Launches an in-app modal/side sheet (such as `SystemUpdateStatusSheet`).
final class SheetAlertDestination extends AlertDestination {
  const SheetAlertDestination({required super.kind});
}

/// Pure-Dart structured alert router keyed on TrueNAS official `alert.klass`,
/// `alert.source`, structured `alert.args`, and strict word-boundary fallbacks.
class AlertDestinationResolver {
  const AlertDestinationResolver._();

  static final RegExp _htmlBlockTagRe = RegExp(
    r'<(?:br\s*/?|/(?:p|div|li|tr|h[1-6]))>',
    caseSensitive: false,
  );
  static final RegExp _htmlTagRe = RegExp(r'<[^>]+>');
  static final RegExp _quotedRe = RegExp(r'''["']([^"']{2,160})["']''');
  static final RegExp _quotedPoolRe = RegExp(
    r'''\bpool\s+["']([A-Za-z0-9._-]+)["']''',
    caseSensitive: false,
  );
  static final RegExp _plainPoolRe = RegExp(
    r'\bpool\s+([A-Za-z0-9._-]+)\b',
    caseSensitive: false,
  );
  static final RegExp _validAppNameRe = RegExp(r'^[a-z0-9][a-z0-9._-]{0,62}$');
  static final RegExp _validPoolNameRe = RegExp(r'^[A-Za-z][A-Za-z0-9._-]{0,62}$');
  static final RegExp _digitsOnlyRe = RegExp(r'^\d+$');
  static final RegExp _sepNormRe = RegExp(r'\s+(?:-|->)\s+');
  static final RegExp _wsCollapseRe = RegExp(r'\s+');

  static const Set<String> _poolStopWords = {
    'is', 'was', 'are', 'has', 'have', 'state', 'status', 'space', 'usage',
    'capacity', 'scrub', 'resilver', 'healthy', 'degraded', 'faulted',
    'online', 'offline', 'unavailable', 'disk', 'disks', 'boot',
    'the', 'a', 'an', 'for', 'of', 'in', 'on', 'to', 'with', 'import',
  };

  static const Set<String> _quoteStopWords = {
    'online', 'offline', 'degraded', 'faulted', 'success', 'failed', 'error',
    'warning', 'critical', 'info', 'notice', 'running', 'stopped',
  };

  /// Strips HTML tags and common entities from TrueNAS alert copy before
  /// extracting quoted identifiers or running fallback word-boundary matches.
  static String stripHtmlInline(String raw) {
    if (raw.isEmpty) return '';
    return raw
        .replaceAll(_htmlBlockTagRe, ' ')
        .replaceAll(_htmlTagRe, '')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll(_wsCollapseRe, ' ')
        .trim();
  }

  /// Resolves [alert] to a structured destination, or `null` when unknown.
  static AlertDestination? resolve(AlertDto alert) {
    final cleanFormatted = stripHtmlInline(alert.formatted);
    final klassLower = alert.klass.trim().toLowerCase();
    final sourceLower = alert.source.trim().toLowerCase();
    final hasKlass = klassLower.isNotEmpty && klassLower != 'general';
    final hasSource = sourceLower.isNotEmpty && sourceLower != 'general';

    if (hasKlass) {
      final byKlass = _resolveByClass(klassLower, alert, cleanFormatted);
      if (byKlass != null) return byKlass;
    }
    if (hasSource && sourceLower != klassLower) {
      final bySource = _resolveByClass(sourceLower, alert, cleanFormatted);
      if (bySource != null) return bySource;
    }
    if (hasKlass || hasSource) return null;
    return _resolveByFallbackText(alert, cleanFormatted);
  }

  static bool _hasAnyPrefix(String lower, List<String> prefixes) =>
      prefixes.any(lower.startsWith);

  static AlertDestination? _resolveByClass(
    String keyLower,
    AlertDto alert,
    String cleanFormatted,
  ) {
    // 1. System Update
    if (keyLower == 'hasupdate' ||
        keyLower == 'updateavailable' ||
        keyLower.startsWith('systemupdate')) {
      return const SheetAlertDestination(
        kind: AlertDestinationKind.systemUpdate,
      );
    }

    // 2. Data Protection (BEFORE pool/zfs so task names with "pool"/"zfs" never misroute)
    final protection = _resolveProtectionClass(keyLower, alert, cleanFormatted);
    if (protection != null) return protection;

    // 3. Boot Pool & Automation (BEFORE generic Pool*)
    if (_hasAnyPrefix(keyLower, const [
      'bootpool',
      'bootenv',
      'cronjob',
      'initshutdown',
    ])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemAutomation,
        route: '/system?tab=automation',
      );
    }

    // 4. Storage Pools & Disks
    if (_hasAnyPrefix(keyLower, const [
      'pool',
      'scrub',
      'volume',
      'zpool',
      'smart',
      'disk',
      'drive',
      'nvme',
      'ssdwear',
      'enclosure',
      'multipath',
      'vdev',
      'resilver',
    ])) {
      return _buildPoolsRoute(keyLower, alert, cleanFormatted);
    }

    // 5. Datasets
    if (_hasAnyPrefix(keyLower, const ['quota', 'dataset', 'zvol'])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.storageDatasets,
        route: '/storage?tab=datasets',
      );
    }

    // 6. Catalog (BEFORE App* so AppCatalog* never falls into installed apps)
    if (_hasAnyPrefix(keyLower, const ['catalog', 'appcatalog', 'appscatalog'])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.appsMarketplace,
        route: '/apps?tab=marketplace',
      );
    }

    // 7. Apps
    if (_hasAnyPrefix(keyLower, const [
      'appupdate',
      'app',
      'application',
      'chart',
      'docker',
      'kubernetes',
      'container',
    ])) {
      return _buildAppsRoute(keyLower, alert, cleanFormatted);
    }

    // 8–10. Sharing, Virtualization & System Ops
    return _resolveInfraAndSystemClass(keyLower);
  }

  static AlertDestination? _resolveProtectionClass(
    String keyLower,
    AlertDto alert,
    String cleanFormatted,
  ) {
    if (keyLower.startsWith('replication')) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionReplication,
        'replication',
        alert,
        cleanFormatted,
      );
    }
    if (keyLower.startsWith('cloudsync')) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionCloudSync,
        'cloudsync',
        alert,
        cleanFormatted,
      );
    }
    if (keyLower.startsWith('cloudbackup')) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionCloudBackup,
        'cloudbackup',
        alert,
        cleanFormatted,
      );
    }
    if (keyLower.startsWith('rsync')) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionRsync,
        'rsync',
        alert,
        cleanFormatted,
      );
    }
    if (keyLower.startsWith('snapshot') ||
        keyLower.startsWith('periodicsnapshot')) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionSnapshots,
        'snapshots',
        alert,
        cleanFormatted,
      );
    }
    return null;
  }

  static AlertDestination? _resolveInfraAndSystemClass(String keyLower) {
    // 8. Sharing & Accounts
    if (_hasAnyPrefix(keyLower, const [
      'nfs',
      'iscsi',
      'nvmeof',
      'fibrechannel',
      's3',
    ])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.spacesNfs,
        route: '/spaces?tab=nfs',
      );
    }
    if (_hasAnyPrefix(keyLower, const [
      'timemachine',
      'smb',
      'webshare',
      'share',
    ])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.spacesSmb,
        route: '/spaces?tab=smb',
      );
    }
    if (_hasAnyPrefix(keyLower, const [
      'activedirectory',
      'ldap',
      'directoryservice',
    ])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.spacesAccounts,
        route: '/spaces?tab=accounts',
      );
    }

    // 9. Virtualization
    if (_hasAnyPrefix(keyLower, const ['vm', 'virt', 'lxc', 'incus'])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.virtualization,
        route: '/virtualization',
      );
    }

    // 10. System Ops
    if (_hasAnyPrefix(keyLower, const ['ups', 'mail', 'alertservice'])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemNotifications,
        route: '/system?tab=notifications',
      );
    }
    if (_hasAnyPrefix(keyLower, const [
      'ntp',
      'apikey',
      'systemgeneral',
      'clock',
      'timezone',
    ])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemGeneral,
        route: '/system?tab=general',
      );
    }
    if (_hasAnyPrefix(keyLower, const [
      'network',
      'interface',
      'linkstate',
      'linkdown',
      'linkup',
      'linkagg',
      'lagg',
      'bond',
      'vlan',
      'defaultgateway',
      'failover',
    ])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemNetwork,
        route: '/system?tab=network',
      );
    }
    if (_hasAnyPrefix(keyLower, const [
      'certificate',
      'acme',
      'tls',
      'ssl',
      'twofactor',
      'totp',
    ])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemSecurity,
        route: '/system?tab=security',
      );
    }
    if (keyLower.startsWith('sshloginfailures')) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemAudit,
        route: '/system?tab=audit',
      );
    }
    if (_hasAnyPrefix(keyLower, const ['service', 'ssh'])) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemServices,
        route: '/system?tab=services',
      );
    }
    return null;
  }

  static final RegExp _fbAppCtxRe = RegExp(
    r'\b(?:apps?|applications?|containers?|docker|charts?)\b',
    caseSensitive: false,
  );
  static final RegExp _fbUpdateWordRe =
      RegExp(r'\bupdates?\b', caseSensitive: false);
  static final RegExp _fbSysUpdateRe = RegExp(
    r'\bsystem update\b|\btruenas\b.*\bupdate\b|\bupdate\b.*\btruenas\b|\bsystem\s*(?:->|→)\s*update\b',
    caseSensitive: false,
  );
  static final RegExp _fbReplRe =
      RegExp(r'\breplication\b', caseSensitive: false);
  static final RegExp _fbCloudSyncRe =
      RegExp(r'\bcloud\s*sync\b', caseSensitive: false);
  static final RegExp _fbCloudBackupRe =
      RegExp(r'\bcloud\s*backup\b|\brestic\b', caseSensitive: false);
  static final RegExp _fbRsyncRe = RegExp(r'\brsync\b', caseSensitive: false);
  static final RegExp _fbSnapRe =
      RegExp(r'\b(?:periodic\s+)?snapshots?\b', caseSensitive: false);
  static final RegExp _fbBootCronRe = RegExp(
    r'\bboot\s*(?:pool|environment)\b|\bcron\s*job\b',
    caseSensitive: false,
  );
  static final RegExp _fbPoolsRe = RegExp(
    r'\b(?:zpool|pools?|scrub|s\.?m\.?a\.?r\.?t\.?|disks?|drives?|nvme|resilver|vdev|enclosure)\b',
    caseSensitive: false,
  );
  static final RegExp _fbDatasetsRe =
      RegExp(r'\b(?:datasets?|zvols?|quotas?)\b', caseSensitive: false);
  static final RegExp _fbCatalogRe =
      RegExp(r'\bcatalogs?\b', caseSensitive: false);
  static final RegExp _fbAppsRe = RegExp(
    r'\b(?:apps?|applications?|docker|kubernetes|containers?)\b',
    caseSensitive: false,
  );
  static final RegExp _fbNfsRe =
      RegExp(r'\b(?:nfs|iscsi|nvme-?of)\b', caseSensitive: false);
  static final RegExp _fbSmbRe =
      RegExp(r'\b(?:smb|cifs|time\s*machine|shares?)\b', caseSensitive: false);
  static final RegExp _fbDirSvcRe =
      RegExp(r'\b(?:active\s*directory|ldap)\b', caseSensitive: false);
  static final RegExp _fbVirtRe = RegExp(
    r'\b(?:virtual\s*machines?|vms?|lxc|incus)\b',
    caseSensitive: false,
  );
  static final RegExp _fbNotifyRe =
      RegExp(r'\b(?:ups|smtp|mail)\b', caseSensitive: false);
  static final RegExp _fbGeneralRe =
      RegExp(r'\b(?:ntp|api\s*keys?|clock\s*skew|timezone)\b', caseSensitive: false);
  static final RegExp _fbNetRe = RegExp(
    r'\b(?:network|interfaces?|vlan|lagg|default\s*gateway|failover)\b',
    caseSensitive: false,
  );
  static final RegExp _fbSecRe = RegExp(
    r'\b(?:certificates?|certs?|acme|tls|ssl|2fa|totp)\b',
    caseSensitive: false,
  );
  static final RegExp _fbSvcRe =
      RegExp(r'\b(?:ssh|services?)\b', caseSensitive: false);

  static AlertDestination? _resolveByFallbackText(
    AlertDto alert,
    String text,
  ) {
    if (text.isEmpty) return null;
    if (_fbAppCtxRe.hasMatch(text) && _fbUpdateWordRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.appsInstalled,
        route: '/apps?tab=installed',
      );
    }
    if (_fbSysUpdateRe.hasMatch(text)) {
      return const SheetAlertDestination(
        kind: AlertDestinationKind.systemUpdate,
      );
    }
    if (_fbReplRe.hasMatch(text)) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionReplication,
        'replication',
        alert,
        text,
      );
    }
    if (_fbCloudSyncRe.hasMatch(text)) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionCloudSync,
        'cloudsync',
        alert,
        text,
      );
    }
    if (_fbCloudBackupRe.hasMatch(text)) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionCloudBackup,
        'cloudbackup',
        alert,
        text,
      );
    }
    if (_fbRsyncRe.hasMatch(text)) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionRsync,
        'rsync',
        alert,
        text,
      );
    }
    if (_fbSnapRe.hasMatch(text)) {
      return _buildProtectionRoute(
        AlertDestinationKind.protectionSnapshots,
        'snapshots',
        alert,
        text,
      );
    }
    if (_fbBootCronRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemAutomation,
        route: '/system?tab=automation',
      );
    }
    if (_fbPoolsRe.hasMatch(text)) {
      return _buildPoolsRoute('', alert, text);
    }
    if (_fbDatasetsRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.storageDatasets,
        route: '/storage?tab=datasets',
      );
    }
    if (_fbCatalogRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.appsMarketplace,
        route: '/apps?tab=marketplace',
      );
    }
    if (_fbAppsRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.appsInstalled,
        route: '/apps?tab=installed',
      );
    }
    return _resolveInfraFallbackText(text);
  }

  static AlertDestination? _resolveInfraFallbackText(String text) {
    if (_fbNfsRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.spacesNfs,
        route: '/spaces?tab=nfs',
      );
    }
    if (_fbSmbRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.spacesSmb,
        route: '/spaces?tab=smb',
      );
    }
    if (_fbDirSvcRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.spacesAccounts,
        route: '/spaces?tab=accounts',
      );
    }
    if (_fbVirtRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.virtualization,
        route: '/virtualization',
      );
    }
    if (_fbNotifyRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemNotifications,
        route: '/system?tab=notifications',
      );
    }
    if (_fbGeneralRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemGeneral,
        route: '/system?tab=general',
      );
    }
    if (_fbNetRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemNetwork,
        route: '/system?tab=network',
      );
    }
    if (_fbSecRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemSecurity,
        route: '/system?tab=security',
      );
    }
    if (_fbSvcRe.hasMatch(text)) {
      return const RouteAlertDestination(
        kind: AlertDestinationKind.systemServices,
        route: '/system?tab=services',
      );
    }
    return null;
  }

  static RouteAlertDestination _buildProtectionRoute(
    AlertDestinationKind kind,
    String section,
    AlertDto alert,
    String cleanFormatted,
  ) {
    final task = _extractTaskHint(alert.args, cleanFormatted);
    final query = <String, String>{
      'tab': 'protection',
      'section': section,
      if (task != null && task.isNotEmpty) 'task': task,
    };
    final route = Uri(path: '/storage', queryParameters: query).toString();
    return RouteAlertDestination(kind: kind, route: route);
  }

  static RouteAlertDestination _buildPoolsRoute(
    String keyLower,
    AlertDto alert,
    String cleanFormatted,
  ) {
    final pool = _extractPoolHint(keyLower, alert.args, cleanFormatted);
    final query = <String, String>{
      'tab': 'pools',
      if (pool != null && pool.isNotEmpty) 'pool': pool,
    };
    final route = Uri(path: '/storage', queryParameters: query).toString();
    return RouteAlertDestination(
      kind: AlertDestinationKind.storagePools,
      route: route,
    );
  }

  static RouteAlertDestination _buildAppsRoute(
    String keyLower,
    AlertDto alert,
    String cleanFormatted,
  ) {
    String? appName;
    if (_hasAnyPrefix(keyLower, const [
      'appupdate',
      'appnotrunning',
      'chartrelease',
    ])) {
      appName = _extractValidatedAppName(alert.args, cleanFormatted);
    }
    final query = <String, String>{
      'tab': 'installed',
      if (appName != null && appName.isNotEmpty) 'app': appName,
    };
    final route = Uri(path: '/apps', queryParameters: query).toString();
    return RouteAlertDestination(
      kind: AlertDestinationKind.appsInstalled,
      route: route,
    );
  }

  static String? _extractTaskHint(Object? args, String cleanFormatted) {
    final fromArgs = _readFromArgs(
      args,
      const ['name', 'description', 'task', 'dataset', 'path', 'id'],
    );
    if (fromArgs != null && fromArgs.isNotEmpty) return fromArgs;
    for (final m in _quotedRe.allMatches(cleanFormatted)) {
      final candidate = m.group(1)?.trim() ?? '';
      if (candidate.isNotEmpty &&
          !_quoteStopWords.contains(candidate.toLowerCase())) {
        return candidate;
      }
    }
    return null;
  }

  static String? _extractPoolHint(
    String keyLower,
    Object? args,
    String cleanFormatted,
  ) {
    final fromMap = _readMapKeyFromArgs(args, const ['pool', 'volume']);
    if (fromMap != null && _validPoolNameRe.hasMatch(fromMap)) {
      return fromMap;
    }
    final allowBarePoolArg = keyLower.isEmpty ||
        _hasAnyPrefix(keyLower, const [
          'pool',
          'volume',
          'zpool',
          'scrub',
          'resilver',
        ]);
    if (allowBarePoolArg) {
      final bare = _readFromArgs(args, const ['pool', 'volume']);
      if (bare != null &&
          _validPoolNameRe.hasMatch(bare) &&
          !_poolStopWords.contains(bare.toLowerCase())) {
        return bare;
      }
    }
    final quoted = _quotedPoolRe.firstMatch(cleanFormatted)?.group(1)?.trim();
    if (quoted != null &&
        _validPoolNameRe.hasMatch(quoted) &&
        !_poolStopWords.contains(quoted.toLowerCase())) {
      return quoted;
    }
    final plain = _plainPoolRe.firstMatch(cleanFormatted)?.group(1)?.trim();
    if (plain != null &&
        _validPoolNameRe.hasMatch(plain) &&
        !_poolStopWords.contains(plain.toLowerCase())) {
      return plain;
    }
    return null;
  }

  static String? _readMapKeyFromArgs(Object? args, List<String> mapKeys) {
    if (args is Map) {
      for (final key in mapKeys) {
        final v = args[key];
        if (v != null) {
          final s = v.toString().trim();
          if (s.isNotEmpty) return s;
        }
      }
      return null;
    }
    if (args is List && args.isNotEmpty && args.first is Map) {
      return _readMapKeyFromArgs(args.first, mapKeys);
    }
    return null;
  }

  static String? _extractValidatedAppName(Object? args, String cleanFormatted) {
    String? pickIfValid(String? raw) {
      final candidate = raw?.trim().toLowerCase() ?? '';
      return _validAppNameRe.hasMatch(candidate) ? candidate : null;
    }

    final fromArgs = _readFromArgs(
      args,
      const ['app', 'app_name', 'name', 'chart_release'],
    );
    final validArg = pickIfValid(fromArgs);
    if (validArg != null) return validArg;

    for (final m in _quotedRe.allMatches(cleanFormatted)) {
      final validQuoted = pickIfValid(m.group(1));
      if (validQuoted != null && !_quoteStopWords.contains(validQuoted)) {
        return validQuoted;
      }
    }
    return null;
  }

  static String? _readFromArgs(Object? args, List<String> mapKeys) {
    if (args is Map) {
      for (final key in mapKeys) {
        final v = args[key];
        if (v != null) {
          final s = v.toString().trim();
          if (s.isNotEmpty) return s;
        }
      }
      return null;
    }
    if (args is List && args.isNotEmpty) {
      final first = args.first;
      if (first is Map) return _readFromArgs(first, mapKeys);
      if (first is String || first is num) {
        final s = first.toString().trim();
        if (s.isNotEmpty) return s;
      }
      return null;
    }
    if (args is String) {
      final s = args.trim();
      if (s.isNotEmpty) return s;
    }
    return null;
  }

  /// Normalizes task labels so `'a - b'`, `'a -> b'`, and `'a → b'` match.
  static String normalizeTaskToken(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll('→', '->')
      .replaceAll(_sepNormRe, ' -> ')
      .replaceAll(_wsCollapseRe, ' ');

  /// Resolves at most **one** winning task ID from [tasks] for [focusTask].
  ///
  /// - Purely numeric queries (`^\d+$`) match exact [id] ONLY (never substring
  ///   matching `'tank/vol1'`).
  /// - Non-numeric queries prefer exact normalized match, then closest-length
  ///   containment match (requiring normalized query length `>= 3`).
  static int? resolveBestMatchingTaskId({
    required String? focusTask,
    required Iterable<({int id, List<String> candidates})> tasks,
  }) {
    final raw = focusTask?.trim() ?? '';
    if (raw.isEmpty) return null;
    if (_digitsOnlyRe.hasMatch(raw)) {
      final targetId = int.tryParse(raw);
      if (targetId == null) return null;
      for (final task in tasks) {
        if (task.id == targetId) return task.id;
      }
      return null;
    }

    final normQuery = normalizeTaskToken(raw);
    if (normQuery.isEmpty) return null;

    for (final task in tasks) {
      for (final candidate in task.candidates) {
        final normCandidate = normalizeTaskToken(candidate);
        if (normCandidate.isNotEmpty && normCandidate == normQuery) {
          return task.id;
        }
      }
    }

    if (normQuery.length < 3) return null;
    int? bestId;
    int? bestDelta;
    for (final task in tasks) {
      for (final candidate in task.candidates) {
        final normCandidate = normalizeTaskToken(candidate);
        if (normCandidate.length < 3) continue;
        if (normCandidate.contains(normQuery) ||
            normQuery.contains(normCandidate)) {
          final delta = (normCandidate.length - normQuery.length).abs();
          if (bestDelta == null || delta < bestDelta) {
            bestDelta = delta;
            bestId = task.id;
          }
        }
      }
    }
    return bestId;
  }
}
