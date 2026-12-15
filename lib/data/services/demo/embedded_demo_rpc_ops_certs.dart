part of 'embedded_demo_truenas_server.dart';

extension _EmbeddedDemoRpcOpsCerts on EmbeddedDemoTrueNasServer {
  bool _tryHandleOpsAndCertsRpc(
    _DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'auth.twofactor.config':
        replyOk(Map<String, dynamic>.from(_twoFactorConfig));
      case 'auth.twofactor.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _twoFactorConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_twoFactorConfig));
      case 'ssh.config':
        replyOk(Map<String, dynamic>.from(_sshConfig));
      case 'ssh.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _sshConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_sshConfig));
      case 'smb.config':
        final cfg = Map<String, dynamic>.from(_smbConfig);
        if (isV27OrNewer) {
          final minProto = cfg['minimum_protocol']?.toString() ??
              (cfg['enable_smb1'] == true ? 'SMB1' : 'SMB2');
          cfg.remove('enable_smb1');
          cfg['minimum_protocol'] = minProto;
          cfg['search_protocols'] = const <String>[];
          cfg['stateful_failover'] = false;
        }
        replyOk(cfg);
      case 'smb.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        if (isV27OrNewer && patch.containsKey('enable_smb1')) {
          replyErr(
            -32602,
            '[EINVAL] smb_update: Additional properties are not allowed (enable_smb1 removed in TrueNAS 27.0)',
          );
          return true;
        }
        if (!isV27OrNewer && patch.containsKey('minimum_protocol')) {
          replyErr(
            -32602,
            '[EINVAL] smb_update: Additional properties are not allowed (minimum_protocol)',
          );
          return true;
        }
        _smbConfig.addAll(patch);
        final outCfg = Map<String, dynamic>.from(_smbConfig);
        if (isV27OrNewer) {
          outCfg.remove('enable_smb1');
          outCfg['minimum_protocol'] ??= 'SMB2';
        }
        replyOk(outCfg);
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
      case 'nfs.config':
        replyOk(Map<String, dynamic>.from(_nfsConfig));
      case 'nfs.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _nfsConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_nfsConfig));
      case 'ftp.config':
        replyOk(Map<String, dynamic>.from(_ftpConfig));
      case 'ftp.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        final nextTls = patch['tls'] is bool
            ? patch['tls'] as bool
            : (_ftpConfig['tls'] as bool? ?? false);
        final nextCert = patch.containsKey('ssltls_certificate')
            ? patch['ssltls_certificate']
            : _ftpConfig['ssltls_certificate'];
        if (nextTls && nextCert == null) {
          replyErr(
            -32602,
            '[EINVAL] ftp_update.ssltls_certificate: Please provide a valid certificate id when TLS is enabled',
          );
          return true;
        }
        _ftpConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_ftpConfig));
      case 'system.general.config':
        replyOk(Map<String, dynamic>.from(_systemGeneralConfig));
      case 'system.general.ui_certificate_choices':
        replyOk({
          for (final c in _certificates)
            c['id'].toString(): c['name'].toString(),
        });
      case 'system.general.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        if (patch['ui_certificate'] is num) {
          final targetId = (patch['ui_certificate'] as num).toInt();
          final found = _certificates
              .where((c) => c['id'] == targetId)
              .firstOrNull;
          if (found != null) {
            patch['ui_certificate'] = {
              'id': found['id'],
              'name': found['name'],
            };
          }
        }
        _systemGeneralConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_systemGeneralConfig));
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
      case 'system.ntpserver.query':
        replyOk(List<Map<String, dynamic>>.from(_ntpServers));
      case 'system.ntpserver.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final created = {'id': _nextNtpId++, ...payload};
        _ntpServers.add(created);
        replyOk(created);
      case 'system.ntpserver.update':
        final nid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final n in _ntpServers) {
          if (n['id'] == nid) {
            n.addAll(patch);
            updated = n;
            break;
          }
        }
        replyOk(updated ?? true);
      case 'system.ntpserver.delete':
        final nid = (params.first as num).toInt();
        _ntpServers.removeWhere((n) => n['id'] == nid);
        replyOk(true);
      case 'core.get_methods':
        replyOk(
          _buildSimulatedMethodsSchema(
            socketReadOnly: simulateReadOnlyUser ||
                _downgradedReadOnlySockets.contains(socket),
          ),
        );
      case 'certificate.query':
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final select = opts['select'] is List
            ? (opts['select'] as List).map((e) => e.toString()).toSet()
            : null;
        final cloned = EmbeddedDemoTrueNasServer._cloneListOfMaps(_certificates);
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
        final found = _certificates.where((c) => c['id'] == cid).firstOrNull;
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
        final cid = _nextCertId++;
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
              (isImported ? (data['name']?.toString() ?? sanList.first) : sanList.first),
          'SAN': sanList,
          'from': now.toUtc().toIso8601String(),
          'until': now.add(Duration(days: lifetime)).toUtc().toIso8601String(),
          'acme': createType == 'CERTIFICATE_CREATE_ACME'
              ? {'uri': data['acme_directory_uri']?.toString() ?? ''}
              : null,
          'key_length': (data['key_length'] as num?)?.toInt() ??
              (isImported ? 256 : 2048),
          'key_type': data['key_type']?.toString() ??
              (isImported ? 'EC' : 'RSA'),
        };
        _certificates.add(created);
        replyOk(Map<String, dynamic>.from(created));
      case 'certificate.update':
        final cid = (params[0] as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final c in _certificates) {
          if (c['id'] == cid) {
            c.addAll(patch);
            updated = Map<String, dynamic>.from(c);
          }
        }
        replyOk(updated ?? true);
      case 'certificate.delete':
        final cid = (params.first as num).toInt();
        final activeCert = _systemGeneralConfig['ui_certificate'];
        final activeId = activeCert is Map ? (activeCert['id'] as num?)?.toInt() : null;
        if (activeId == cid) {
          replyErr(-32000, 'Cannot delete active WebUI TLS certificate.');
        } else {
          _certificates.removeWhere((c) => c['id'] == cid);
          replyOk(true);
        }
      case 'acme.dns.authenticator.query':
        replyOk(EmbeddedDemoTrueNasServer._cloneListOfMaps(_acmeAuthenticators));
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
      case 'acme.dns.authenticator.create':
        final data = Map<String, dynamic>.from(params.first as Map);
        final aid = _nextAcmeId++;
        final attrs = data['attributes'] is Map
            ? Map<String, dynamic>.from(data['attributes'] as Map)
            : <String, dynamic>{};
        final authType = attrs['authenticator']?.toString() ??
            data['authenticator']?.toString() ??
            'cloudflare';
        final item = <String, dynamic>{
          'id': aid,
          'name': data['name']?.toString() ?? 'acme-$aid',
          'attributes': {'authenticator': authType, ...attrs},
        };
        _acmeAuthenticators.add(item);
        replyOk(Map<String, dynamic>.from(item));
      case 'acme.dns.authenticator.update':
        final aid = (params[0] as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final a in _acmeAuthenticators) {
          if (a['id'] == aid) {
            a.addAll(patch);
            updated = Map<String, dynamic>.from(a);
          }
        }
        replyOk(updated ?? true);
      case 'acme.dns.authenticator.delete':
        final aid = (params.first as num).toInt();
        _acmeAuthenticators.removeWhere((a) => a['id'] == aid);
        replyOk(true);
      default:
        return false;
    }
    return true;
  }
}
