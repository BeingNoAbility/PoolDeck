
import 'package:pooldeck/data/services/demo/embedded_demo_catalog_and_jobs.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

extension DemoRpcOpsCertsExtension on EmbeddedDemoTrueNasServer {
  bool tryHandleOpsAndCertsRpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    if (_tryHandleSystemGeneralAndSmbRpc(socket, method, params, replyOk, replyErr)) {
      return true;
    }
    return _tryHandleCertificateRpc(method, params, replyOk, replyErr);
  }

  bool _tryHandleSystemGeneralAndSmbRpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'smb.status':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "smb.status" does not exist');
          return true;
        }
        final infoLevel =
            params.isNotEmpty ? params.first.toString().toUpperCase() : 'ALL';
        if (infoLevel == 'LOCKS') {
          replyOk([
            {
              'service_path': '/mnt/tank/photos',
              'filename': '2026-Family-Trip.mp4',
              'uid': 1001,
              'username': 'family_member',
              'machine': '192.168.1.88',
              'share_mode': 'DENY_NONE',
            },
          ]);
        } else {
          replyOk([
            {
              'session_id': '4091201',
              'uid': 1001,
              'username': 'family_member',
              'hostname': '192.168.1.88',
              'remote_machine': 'MacBook-Pro',
              'session_dialect': 'SMB3_11',
              'encryption': {'cipher': 'AES-128-GCM', 'degree': 'full'},
              'share_connections': [
                {'service': 'photos', 'machine': '192.168.1.88'},
              ],
            },
          ]);
        }
      case 'system.general.config':
        replyOk(Map<String, dynamic>.from(state.systemGeneralConfig));
      case 'system.general.ui_certificate_choices':
        replyOk({
          for (final c in state.certificates)
            c['id'].toString(): c['name'].toString(),
        });
      case 'system.general.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        if (patch['ui_certificate'] is num) {
          final targetId = (patch['ui_certificate'] as num).toInt();
          final found =
              state.certificates.where((c) => c['id'] == targetId).firstOrNull;
          if (found != null) {
            patch['ui_certificate'] = {
              'id': found['id'],
              'name': found['name'],
            };
          }
        }
        state.systemGeneralConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(state.systemGeneralConfig));
      case 'system.general.timezone_choices':
        replyOk({
          'Asia/Shanghai': 'Asia/Shanghai',
          'Asia/Hong_Kong': 'Asia/Hong_Kong',
          'Asia/Tokyo': 'Asia/Tokyo',
          'Asia/Singapore': 'Asia/Singapore',
          'UTC': 'UTC',
          'America/New_York': 'America/New_York',
          'America/Los_Angeles': 'America/Los_Angeles',
          'Europe/London': 'Europe/London',
          'Europe/Berlin': 'Europe/Berlin',
        });
      case 'system.general.ui_restart':
        replyOk(true);
      case 'core.get_methods':
        replyOk(
          buildSimulatedMethodsSchema(
            socketReadOnly: simulateReadOnlyUser ||
                state.downgradedReadOnlySockets.contains(socket),
          ),
        );
      default:
        return false;
    }
    return true;
  }

  bool _tryHandleCertificateRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'certificate.query':
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final select = opts['select'] is List
            ? (opts['select'] as List).map((e) => e.toString()).toSet()
            : null;
        final cloned =
            DemoServerState.cloneListOfMaps(state.certificates);
        if (select != null && select.isNotEmpty) {
          replyOk(
            cloned
                .map(
                  (m) => Map<String, dynamic>.fromEntries(
                    m.entries.where((e) => select.contains(e.key)),
                  ),
                )
                .toList(),
          );
        } else {
          replyOk(cloned);
        }
      case 'certificate.get_instance':
        final cid = (params.first as num).toInt();
        final found = state.certificates.where((c) => c['id'] == cid).firstOrNull;
        if (found == null) {
          replyErr(-32602, 'Certificate #$cid not found');
        } else {
          replyOk(Map<String, dynamic>.from(found));
        }
      case 'certificate.acme_server_choices':
        replyOk({
          'https://acme-v02.api.letsencrypt.org/directory':
              "Let's Encrypt Production Directory",
          'https://acme-staging-v02.api.letsencrypt.org/directory':
              "Let's Encrypt Staging Directory",
        });
      case 'certificate.create':
        final data = Map<String, dynamic>.from(params.first as Map);
        final cid = state.nextCertId++;
        final createType = data['create_type']?.toString() ?? '';
        final lifetime = (data['lifetime'] as num?)?.toInt() ?? 825;
        final now = DateTime.now();
        final sanRaw = data['san'];
        final sanList = sanRaw is List
            ? sanRaw.map((e) => e.toString()).toList()
            : <String>['$hostname.local'];
        final isImported = createType == 'CERTIFICATE_CREATE_IMPORTED';
        final created = <String, dynamic>{
          'id': cid,
          'name': data['name']?.toString() ?? 'cert-$cid',
          'type': 1,
          'cert_type_existing': true,
          'issuer': createType == 'CERTIFICATE_CREATE_ACME'
              ? "Let's Encrypt"
              : 'self-signed',
          'common': data['common']?.toString() ??
              (isImported
                  ? (data['name']?.toString() ?? sanList.first)
                  : sanList.first),
          'SAN': sanList,
          'from': now.toUtc().toIso8601String(),
          'until': now.add(Duration(days: lifetime)).toUtc().toIso8601String(),
          'acme': createType == 'CERTIFICATE_CREATE_ACME'
              ? {'uri': data['acme_directory_uri']?.toString() ?? ''}
              : null,
          'key_length':
              (data['key_length'] as num?)?.toInt() ?? (isImported ? 256 : 2048),
          'key_type':
              data['key_type']?.toString() ?? (isImported ? 'EC' : 'RSA'),
        };
        state.certificates.add(created);
        replyOk(Map<String, dynamic>.from(created));
      case 'certificate.update':
        final cid = (params[0] as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final c in state.certificates) {
          if (c['id'] == cid) {
            c.addAll(patch);
            updated = Map<String, dynamic>.from(c);
          }
        }
        replyOk(updated ?? true);
      case 'certificate.delete':
        final cid = (params.first as num).toInt();
        final activeCert = state.systemGeneralConfig['ui_certificate'];
        final activeId =
            activeCert is Map ? (activeCert['id'] as num?)?.toInt() : null;
        if (activeId == cid) {
          replyErr(-32000, 'Cannot delete active WebUI TLS certificate.');
        } else {
          state.certificates.removeWhere((c) => c['id'] == cid);
          replyOk(true);
        }
      case 'acme.dns.authenticator.authenticator_schemas':
        replyOk([
          {
            'key': 'cloudflare',
            'title': 'Cloudflare',
            'schema': ['cloudflare_email', 'api_key', 'api_token'],
          },
          {
            'key': 'route53',
            'title': 'AWS Route53',
            'schema': ['access_key_id', 'secret_access_key'],
          },
          {
            'key': 'ovh',
            'title': 'OVH',
            'schema': ['application_key', 'application_secret', 'consumer_key'],
          },
        ]);
      default:
        return false;
    }
    return true;
  }
}
