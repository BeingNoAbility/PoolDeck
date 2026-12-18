import 'dart:developer' as developer;

import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

/// Lazily loads extended read-only TrueNAS system audit telemetry
/// (`certificate.query`, `system.general.config`, `alertservice.query`,
/// `interface.query`, `cronjob.query`, `initshutdownscript.query`,
/// `sharing.nfs.query`) for Config Vault deep security checks.
class DeepAuditRepository {
  DeepAuditRepository({required this.sessionRepository});

  final SessionRepository sessionRepository;

  TrueNasRpcClient get _rpc => sessionRepository.rpcClient;

  Future<DeepAuditContextDto> fetchDeepAuditContext() async {
    if (sessionRepository.client == null) return const DeepAuditContextDto();

    Future<Map<String, dynamic>?> safeMap(String method) async {
      try {
        final res = await _rpc.call(method);
        if (res is Map) return Map<String, dynamic>.from(res);
      } catch (e) {
        developer.log('Deep audit map query $method unavailable.', name: 'pooldeck.deep_audit', error: e);
      }
      return null;
    }

    Future<List<Map<String, dynamic>>?> safeList(
      String method, [
      List<dynamic> params = const [],
    ]) async {
      try {
        final res = await _rpc.call(method, params);
        if (res is List) {
          return res
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(growable: false);
        }
      } catch (e) {
        developer.log('Deep audit list query $method unavailable.', name: 'pooldeck.deep_audit', error: e);
      }
      return null;
    }

    final results = await Future.wait<dynamic>([
      safeMap('system.general.config'),
      safeList('certificate.query', const [
        <dynamic>[],
        {
          'select': [
            'id',
            'name',
            'common',
            'SAN',
            'san',
            'from',
            'until',
            'issuer',
            'organization',
            'DN',
            'acme',
            'key_type',
            'key_length',
            'expired',
          ],
        },
      ]),
      safeList('alertservice.query'),
      safeList('interface.query'),
      safeList('cronjob.query'),
      safeList('initshutdownscript.query'),
      safeList('sharing.nfs.query'),
    ]);

    final sysGen = results[0] as Map<String, dynamic>?;
    final certs = results[1] as List<Map<String, dynamic>>?;
    final alertSvcs = results[2] as List<Map<String, dynamic>>?;
    final certInfo = _extractActiveCert(sysGen, certs);

    return DeepAuditContextDto(
      uiHttpsRedirect: sysGen?['ui_httpsredirect'] is bool
          ? sysGen!['ui_httpsredirect'] as bool
          : null,
      activeCertName: certInfo.name,
      activeCertValidUntil: certInfo.validUntil,
      enabledAlertServiceNames: _extractEnabledAlerts(alertSvcs),
      alertServicesQueried: alertSvcs != null,
      interfaces: _parseInterfaces(results[3] as List<Map<String, dynamic>>?),
      cronJobs: _parseCronJobs(results[4] as List<Map<String, dynamic>>?),
      initScripts: _parseInitScripts(results[5] as List<Map<String, dynamic>>?),
      nfsShares: _parseNfsShares(results[6] as List<Map<String, dynamic>>?),
      fetchedAt: DateTime.now(),
    );
  }

  ({String? name, DateTime? validUntil}) _extractActiveCert(
    Map<String, dynamic>? sysGen,
    List<Map<String, dynamic>>? certs,
  ) {
    if (certs == null || certs.isEmpty) return (name: null, validUntil: null);
    final uiCertObj = sysGen?['ui_certificate'];
    final int? uiCertId = uiCertObj is Map && uiCertObj['id'] is num
        ? (uiCertObj['id'] as num).toInt()
        : (uiCertObj is num ? uiCertObj.toInt() : null);

    Map<String, dynamic>? matched;
    if (uiCertId != null) {
      for (final c in certs) {
        if ((c['id'] as num?)?.toInt() == uiCertId) {
          matched = c;
          break;
        }
      }
    }
    matched ??= certs.first;
    final validUntil = parseTrueNasTimestamp(matched['until']) ??
        parseTrueNasTimestamp(
          matched['parsed'] is Map
              ? (matched['parsed'] as Map)['not_valid_after']
              : null,
        );
    return (name: matched['name']?.toString(), validUntil: validUntil);
  }

  List<String> _extractEnabledAlerts(List<Map<String, dynamic>>? alertSvcs) {
    if (alertSvcs == null) return const [];
    final enabledAlerts = <String>[];
    for (final svc in alertSvcs) {
      if (svc['enabled'] == true) {
        final label = svc['name']?.toString().trim();
        final attrs =
            svc['attributes'] is Map ? svc['attributes'] as Map : null;
        final type = (attrs?['type'] ?? svc['type'])?.toString().trim();
        enabledAlerts.add(
          (label != null && label.isNotEmpty)
              ? label
              : (type ?? 'Alert #${svc['id'] ?? ''}'),
        );
      }
    }
    return enabledAlerts;
  }

  List<NetworkInterfaceAuditDto> _parseInterfaces(
    List<Map<String, dynamic>>? rawIfaces,
  ) {
    if (rawIfaces == null) return const [];
    final interfaces = <NetworkInterfaceAuditDto>[];
    for (final row in rawIfaces) {
      final name = row['name']?.toString() ?? row['id']?.toString() ?? '';
      if (name.isEmpty) continue;
      final state = row['state'] is Map
          ? Map<String, dynamic>.from(row['state'] as Map)
          : const <String, dynamic>{};
      final linkStr = state['link_state']?.toString().toUpperCase() ?? '';
      final media = state['active_media_subtype']?.toString() ??
          state['active_media_type']?.toString() ??
          '';
      final rawAliases = state['aliases'] is List
          ? state['aliases'] as List
          : (row['aliases'] is List ? row['aliases'] as List : const []);
      final addrs = <String>[];
      for (final a in rawAliases.whereType<Map<dynamic, dynamic>>()) {
        final t = a['type']?.toString().toUpperCase() ?? '';
        final ip = a['address']?.toString() ?? '';
        if (ip.isNotEmpty && (t == 'INET' || t == 'INET6')) {
          final mask = a['netmask'];
          addrs.add(mask != null ? '$ip/$mask' : ip);
        }
      }
      interfaces.add(
        NetworkInterfaceAuditDto(
          name: name,
          type: row['type']?.toString() ?? 'PHYSICAL',
          linkUp: linkStr.contains('UP'),
          mediaSubtype: media,
          mtu: (row['mtu'] as num?)?.toInt() ?? 1500,
          addresses: addrs,
        ),
      );
    }
    return interfaces;
  }

  List<CronJobAuditDto> _parseCronJobs(List<Map<String, dynamic>>? rawCrons) {
    if (rawCrons == null) return const [];
    return [
      for (final c in rawCrons)
        () {
          final sched = c['schedule'] is Map ? c['schedule'] as Map : const {};
          return CronJobAuditDto(
            id: (c['id'] as num?)?.toInt() ?? 0,
            description: c['description']?.toString().trim() ?? '',
            command: c['command']?.toString().trim() ?? '',
            user: c['user']?.toString() ?? 'root',
            enabled: c['enabled'] as bool? ?? true,
            scheduleLabel: [
              sched['minute'] ?? '*',
              sched['hour'] ?? '*',
              sched['dom'] ?? '*',
              sched['month'] ?? '*',
              sched['dow'] ?? '*',
            ].join(' '),
          );
        }(),
    ];
  }

  List<InitScriptAuditDto> _parseInitScripts(
    List<Map<String, dynamic>>? rawInit,
  ) {
    if (rawInit == null) return const [];
    return [
      for (final s in rawInit)
        () {
          final type = s['type']?.toString() ?? 'COMMAND';
          final target = type.toUpperCase() == 'SCRIPT'
              ? (s['script']?.toString() ?? '')
              : (s['command']?.toString() ?? '');
          return InitScriptAuditDto(
            id: (s['id'] as num?)?.toInt() ?? 0,
            when: s['when']?.toString() ?? 'POSTINIT',
            type: type,
            target: target.trim(),
            enabled: s['enabled'] as bool? ?? true,
            comment: s['comment']?.toString().trim() ?? '',
          );
        }(),
    ];
  }

  List<NfsShareAuditDto> _parseNfsShares(List<Map<String, dynamic>>? rawNfs) {
    if (rawNfs == null) return const [];
    final out = <NfsShareAuditDto>[];
    for (final n in rawNfs) {
      final path = n['path']?.toString() ?? '';
      if (path.isEmpty) continue;
      out.add(
        NfsShareAuditDto(
          id: (n['id'] as num?)?.toInt() ?? 0,
          path: path,
          enabled: n['enabled'] as bool? ?? true,
          networks: n['networks'] is List
              ? (n['networks'] as List).map((e) => e.toString()).toList()
              : const [],
          hosts: n['hosts'] is List
              ? (n['hosts'] as List).map((e) => e.toString()).toList()
              : const [],
          comment: n['comment']?.toString().trim() ?? '',
        ),
      );
    }
    return out;
  }

  static DateTime? parseTrueNasTimestamp(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map && raw[r'$date'] is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        (raw[r'$date'] as num).toInt(),
        isUtc: true,
      );
    }
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    final iso = DateTime.tryParse(text);
    if (iso != null) return iso;
    final ctime = RegExp(
      r'^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{2}):(\d{2}):(\d{2})\s+(\d{4})',
    ).firstMatch(text);
    if (ctime != null) {
      const months = {
        'jan': 1,
        'feb': 2,
        'mar': 3,
        'apr': 4,
        'may': 5,
        'jun': 6,
        'jul': 7,
        'aug': 8,
        'sep': 9,
        'oct': 10,
        'nov': 11,
        'dec': 12,
      };
      final month = months[ctime.group(1)!.toLowerCase()];
      if (month != null) {
        return DateTime.utc(
          int.parse(ctime.group(6)!),
          month,
          int.parse(ctime.group(2)!),
          int.parse(ctime.group(3)!),
          int.parse(ctime.group(4)!),
          int.parse(ctime.group(5)!),
        );
      }
    }
    return null;
  }
}
