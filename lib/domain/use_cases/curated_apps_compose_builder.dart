part of 'curated_apps_use_case.dart';

extension _CuratedAppsComposeBuilder on CuratedAppsUseCase {
  CuratedAppBuildResult _buildComposeImpl(
    CuratedAppDeployRequest req, {
    required Set<int> usedPorts,
    String? deterministicSecretOverride,
  }) {
    final template = templateFor(req.templateId);
    final appName = req.appName.trim().toLowerCase();
    final validationError = _validateComposeRequest(
      req: req,
      template: template,
      appName: appName,
      usedPorts: usedPorts,
    );
    if (validationError != null) return validationError;

    final tz = _sanitizeScalar(req.timezone, fallback: 'UTC');
    final mountPath = _sanitizePath(req.dataMountPath ?? '');
    final port = req.hostPort ?? template.defaultPort ?? 8085;

    return switch (req.templateId) {
      CuratedAppId.tailscale => _buildTailscaleCompose(req, template, appName),
      CuratedAppId.zerotier => _buildZeroTierCompose(req, template, appName),
      CuratedAppId.filebrowser => _buildFileBrowserCompose(
          template: template,
          appName: appName,
          port: port,
          tz: tz,
          mountPath: mountPath,
          secretOverride: deterministicSecretOverride,
        ),
      CuratedAppId.jellyfin => _buildJellyfinCompose(
          req: req,
          template: template,
          appName: appName,
          port: port,
          tz: tz,
          mountPath: mountPath,
        ),
      CuratedAppId.syncthing => _buildSyncthingCompose(
          req: req,
          template: template,
          appName: appName,
          port: port,
          tz: tz,
          mountPath: mountPath,
          secretOverride: deterministicSecretOverride,
        ),
      CuratedAppId.qbittorrent => _buildSimpleMediaCompose(
          appName: appName,
          yaml: '''
# managed-by: pooldeck (offline fallback template: qbittorrent)
services:
  qbittorrent:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:8080"
      - "6881:6881/tcp"
      - "6881:6881/udp"
    environment:
      - PUID=568
      - PGID=568
      - TZ=$tz
      - WEBUI_PORT=8080
    volumes:
      - qbittorrent-config:/config
      - "$mountPath:/downloads"
volumes:
  qbittorrent-config:
''',
        ),
      CuratedAppId.openlist => _buildSimpleMediaCompose(
          appName: appName,
          yaml: '''
# managed-by: pooldeck (audited template: openlist)
services:
  openlist:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:5244"
    environment:
      - PUID=568
      - PGID=568
      - UMASK=022
      - TZ=$tz
    volumes:
      - openlist-data:/opt/openlist/data
      - "$mountPath:/nas"
volumes:
  openlist-data:
''',
        ),
      CuratedAppId.immich => _buildImmichCompose(
          req: req,
          template: template,
          appName: appName,
          port: port,
          tz: tz,
          mountPath: mountPath,
          secretOverride: deterministicSecretOverride,
        ),
    };
  }

  CuratedAppBuildResult? _validateComposeRequest({
    required CuratedAppDeployRequest req,
    required CuratedAppTemplate template,
    required String appName,
    required Set<int> usedPorts,
  }) {
    if (appName.isEmpty ||
        appName.length > 40 ||
        !CuratedAppsUseCase._validAppNameRegex.hasMatch(appName)) {
      return const CuratedAppBuildResult(
        isValid: false,
        errorReason:
            'App name must be lowercase letters/numbers/hyphens, starting with a letter.',
      );
    }
    if (template.needsMediaFolder) {
      final path = (req.dataMountPath ?? '').trim();
      if (path.isEmpty || !path.startsWith('/mnt/')) {
        return const CuratedAppBuildResult(
          isValid: false,
          errorReason:
              'Please choose a valid TrueNAS Shared Space folder (/mnt/...).',
        );
      }
    }
    if (template.defaultPort != null) {
      final port = req.hostPort ?? template.defaultPort!;
      if (port < 1024 || port > 65535) {
        return const CuratedAppBuildResult(
          isValid: false,
          errorReason: 'Host port must be between 1024 and 65535.',
        );
      }
      if (usedPorts.contains(port)) {
        return CuratedAppBuildResult(
          isValid: false,
          errorReason: 'Port $port is already used by another TrueNAS app.',
        );
      }
    }
    if (template.needsAuthKey) {
      final key = (req.tailscaleAuthKey ?? '').trim();
      if (key.isEmpty || key.length < 10) {
        return const CuratedAppBuildResult(
          isValid: false,
          errorReason: 'Please paste a valid Tailscale Auth Key (tskey-auth-...).',
        );
      }
    }
    if (template.needsZeroTierNetworkId) {
      final netId = (req.zeroTierNetworkId ?? '').trim();
      if (!CuratedAppsUseCase._validZeroTierNetworkRegex.hasMatch(netId)) {
        return const CuratedAppBuildResult(
          isValid: false,
          errorReason:
              'ZeroTier Network ID must be a 16-character hex ID (e.g. 8056c2e21c000001).',
        );
      }
    }
    return null;
  }

  CuratedAppBuildResult _buildSimpleMediaCompose({
    required String appName,
    required String yaml,
  }) =>
      CuratedAppBuildResult(
        isValid: true,
        sanitizedAppName: appName,
        composeYaml: yaml,
        redactedPreviewYaml: yaml,
      );

  CuratedAppBuildResult _buildTailscaleCompose(
    CuratedAppDeployRequest req,
    CuratedAppTemplate template,
    String appName,
  ) {
    final realKey = _sanitizeScalar(req.tailscaleAuthKey ?? '');
    final maskedKey = realKey.length > 14
        ? '${realKey.substring(0, 10)}***REDACTED***'
        : '***REDACTED***';
    final hostname = _sanitizeScalar(
      req.tailscaleHostname,
      fallback: 'truenas-pooldeck',
    );
    final extraArgs = req.tailscaleAdvertiseExitNode
        ? '--advertise-exit-node'
        : '';
    String render(String keyVal) => '''
# managed-by: pooldeck (audited template: tailscale)
services:
  tailscale:
    image: ${template.pinnedImage}
    hostname: "$hostname"
    restart: unless-stopped
    network_mode: host
    cap_add:
      - NET_ADMIN
    devices:
      - /dev/net/tun:/dev/net/tun
    environment:
      - TS_AUTHKEY=$keyVal
      - TS_STATE_DIR=/var/lib/tailscale
      - TS_USERSPACE=false
${extraArgs.isNotEmpty ? '      - TS_EXTRA_ARGS=$extraArgs\n' : ''}    volumes:
      - tailscale-state:/var/lib/tailscale
volumes:
  tailscale-state:
''';
    return CuratedAppBuildResult(
      isValid: true,
      sanitizedAppName: appName,
      composeYaml: render(realKey),
      redactedPreviewYaml: render(maskedKey),
    );
  }

  CuratedAppBuildResult _buildZeroTierCompose(
    CuratedAppDeployRequest req,
    CuratedAppTemplate template,
    String appName,
  ) {
    final netId = _sanitizeScalar(req.zeroTierNetworkId ?? '').toLowerCase();
    // Probe local daemon liveness via `zerotier-cli info` so joining an
    // unauthorized private network does not deadlock TrueNAS in DEPLOYING.
    return _buildSimpleMediaCompose(
      appName: appName,
      yaml: '''
# managed-by: pooldeck (audited template: zerotier)
services:
  zerotier:
    image: ${template.pinnedImage}
    restart: unless-stopped
    network_mode: host
    cap_add:
      - NET_ADMIN
    devices:
      - /dev/net/tun:/dev/net/tun
    command: ["$netId"]
    healthcheck:
      test: ["CMD", "zerotier-cli", "info"]
      interval: 15s
      timeout: 5s
      retries: 3
      start_period: 5s
    volumes:
      - zerotier-state:/var/lib/zerotier-one
volumes:
  zerotier-state:
''',
    );
  }

  CuratedAppBuildResult _buildFileBrowserCompose({
    required CuratedAppTemplate template,
    required String appName,
    required int port,
    required String tz,
    required String mountPath,
    String? secretOverride,
  }) {
    final adminPass = secretOverride ?? _generateStrongSecret();
    String render(String passVal) => '''
# managed-by: pooldeck (audited template: filebrowser)
services:
  filebrowser:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:80"
    environment:
      - TZ=$tz
      - FB_DATABASE=/database/filebrowser.db
      - FB_CONFIG=/config/settings.json
      - FB_ROOT=/srv
      - FB_ADDRESS=0.0.0.0
      - FB_PORT=80
    entrypoint: ["/bin/sh", "-c"]
    command:
      - |
        FB_BIN="\$\$(command -v filebrowser || echo /filebrowser)"
        mkdir -p /database /config
        if [ ! -f /config/settings.json ]; then
          printf '{"port":80,"address":"0.0.0.0","database":"/database/filebrowser.db","root":"/srv"}\\n' > /config/settings.json
        fi
        if [ ! -f /database/filebrowser.db ]; then
          _INIT_PW='$passVal'
          "\$\$FB_BIN" config init -d /database/filebrowser.db -a 0.0.0.0 -p 80 -r /srv &&
          "\$\$FB_BIN" users add admin "\$\$_INIT_PW" -d /database/filebrowser.db --perm.admin
          unset _INIT_PW
        fi
        exec "\$\$FB_BIN" -c /config/settings.json -d /database/filebrowser.db
    volumes:
      - "$mountPath:/srv"
      - filebrowser-db:/database
      - filebrowser-config:/config
volumes:
  filebrowser-db:
  filebrowser-config:
''';
    return CuratedAppBuildResult(
      isValid: true,
      sanitizedAppName: appName,
      composeYaml: render(adminPass),
      redactedPreviewYaml: render('***AUTO_GENERATED_SECRET***'),
      generatedCredentials: {'Username': 'admin', 'Password': adminPass},
    );
  }

  CuratedAppBuildResult _buildJellyfinCompose({
    required CuratedAppDeployRequest req,
    required CuratedAppTemplate template,
    required String appName,
    required int port,
    required String tz,
    required String mountPath,
  }) {
    final hwSection = req.enableHardwareTranscoding
        ? '    devices:\n      - /dev/dri:/dev/dri\n'
        : '';
    return _buildSimpleMediaCompose(
      appName: appName,
      yaml: '''
# managed-by: pooldeck (audited template: jellyfin)
services:
  jellyfin:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:8096"
    environment:
      - TZ=$tz
$hwSection    volumes:
      - "$mountPath:/media:ro"
      - jellyfin-config:/config
      - jellyfin-cache:/cache
volumes:
  jellyfin-config:
  jellyfin-cache:
''',
    );
  }

  CuratedAppBuildResult _buildSyncthingCompose({
    required CuratedAppDeployRequest req,
    required CuratedAppTemplate template,
    required String appName,
    required int port,
    required String tz,
    required String mountPath,
    String? secretOverride,
  }) {
    final apiKey = (req.syncthingApiKey != null &&
            req.syncthingApiKey!.trim().isNotEmpty)
        ? _sanitizeScalar(req.syncthingApiKey!)
        : (secretOverride ?? _generateStrongSecret());
    String render(String keyVal) => '''
# managed-by: pooldeck (audited template: syncthing)
services:
  syncthing:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:8384"
      - "22000:22000/tcp"
      - "22000:22000/udp"
    environment:
      - PUID=568
      - PGID=568
      - TZ=$tz
      - STGUIADDRESS=0.0.0.0:8384
      - STGUIAPIKEY=$keyVal
      - STNOUPGRADE=1
    healthcheck:
      test: ["CMD-SHELL", "curl -fkLsS -m 2 http://127.0.0.1:8384/rest/noauth/health | grep -q OK || exit 1"]
      interval: 5s
      timeout: 3s
      retries: 6
    volumes:
      # Mount named volume at /var/syncthing (Syncthing's official HOME & VOLUME)
      # BEFORE the data subpath so official entrypoint's chown PUID:PGID HOME
      # grants non-root UID 568 (apps) write ownership over /var/syncthing/config
      # and avoids leaking an anonymous Docker volume.
      - syncthing-config:/var/syncthing
      - "$mountPath:/var/syncthing/data"
volumes:
  syncthing-config:
''';
    return CuratedAppBuildResult(
      isValid: true,
      sanitizedAppName: appName,
      composeYaml: render(apiKey),
      redactedPreviewYaml: render('***REDACTED_API_KEY***'),
      generatedApiKey: apiKey,
      generatedCredentials: {'REST API Key': apiKey},
    );
  }

  CuratedAppBuildResult _buildImmichCompose({
    required CuratedAppDeployRequest req,
    required CuratedAppTemplate template,
    required String appName,
    required int port,
    required String tz,
    required String mountPath,
    String? secretOverride,
  }) {
    final dbPass = secretOverride ?? _generateStrongSecret();
    final mlImage = req.enableHardwareTranscoding
        ? 'ghcr.io/immich-app/immich-machine-learning:v1.132.3-openvino'
        : 'ghcr.io/immich-app/immich-machine-learning:v1.132.3';
    final driSection = req.enableHardwareTranscoding
        ? '    devices:\n      - /dev/dri:/dev/dri\n'
        : '';
    String render(String passVal) => '''
# managed-by: pooldeck (audited template: immich)
services:
  immich-server:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:2283"
    environment:
      - TZ=$tz
      - DB_HOSTNAME=database
      - DB_USERNAME=postgres
      - DB_PASSWORD=$passVal
      - DB_DATABASE_NAME=immich
      - REDIS_HOSTNAME=redis
$driSection    volumes:
      - "$mountPath:/usr/src/app/upload"
    depends_on:
      - redis
      - database
  immich-machine-learning:
    image: $mlImage
    restart: unless-stopped
$driSection    volumes:
      - immich-model-cache:/cache
  redis:
    image: docker.io/valkey/valkey:8-alpine
    restart: unless-stopped
  database:
    image: ghcr.io/immich-app/postgres:16-vectorchord0.3.0-pgvectors0.3.0
    restart: unless-stopped
    environment:
      - POSTGRES_PASSWORD=$passVal
      - POSTGRES_USER=postgres
      - POSTGRES_DB=immich
    volumes:
      - immich-pgdata:/var/lib/postgresql/data
volumes:
  immich-model-cache:
  immich-pgdata:
''';
    return CuratedAppBuildResult(
      isValid: true,
      sanitizedAppName: appName,
      composeYaml: render(dbPass),
      redactedPreviewYaml: render('***AUTO_GENERATED_SECRET***'),
    );
  }
}
