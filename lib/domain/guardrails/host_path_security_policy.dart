/// Single Source of Truth for canonical POSIX host-path normalization and
/// container bind-mount safety checks across TrueNAS datasets & Docker Compose.
///
/// Architectural invariants:
/// - EVERY path check MUST run on [normalizePosixPath] so traversal payloads
///   such as `/mnt/../../`, `/mnt/../etc`, `//etc/shadow`, or `/run/../dev`
///   can NEVER bypass prefix or denylist matching.
/// - Only exact read-only clock files (`/etc/localtime`, `/etc/timezone`) are
///   silently whitelisted as host bind mounts; `/dev`, `/proc`, `/sys`, `/run`,
///   `/var/run`, `/`, `/etc`, `/boot`, and `/root` are NEVER silently whitelisted.
class HostPathSecurityPolicy {
  const HostPathSecurityPolicy._();

  /// Resolves repeated slashes (`//`), `.`, and `..` segments in a POSIX path
  /// and strips any trailing slash (preserving root `/`).
  static String normalizePosixPath(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final isAbsolute = trimmed.startsWith('/');
    final parts = trimmed.split('/');
    final stack = <String>[];
    for (final part in parts) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (stack.isNotEmpty && stack.last != '..') {
          stack.removeLast();
        } else if (!isAbsolute) {
          stack.add('..');
        }
        continue;
      }
      stack.add(part);
    }
    if (isAbsolute) {
      return stack.isEmpty ? '/' : '/${stack.join('/')}';
    }
    return stack.isEmpty ? '.' : stack.join('/');
  }

  /// True strictly when [raw] has no raw `..` segments AND normalizes cleanly
  /// under `/mnt/<pool>...` (never `/mnt` itself and never escaping `/mnt/`).
  static bool isSafeMntPath(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    // Reject explicit parent-traversal attempts outright even if they land back
    // inside `/mnt/` (defense in depth against symlink confusion).
    final rawSegments = trimmed.split('/');
    if (rawSegments.contains('..')) return false;
    final norm = normalizePosixPath(trimmed);
    if (!norm.startsWith('/mnt/')) return false;
    final rest = norm.substring('/mnt/'.length);
    return rest.isNotEmpty;
  }

  static bool isDockerSocketPath(String raw) {
    final norm = normalizePosixPath(raw);
    return norm == '/var/run/docker.sock' ||
        norm == '/run/docker.sock' ||
        norm.endsWith('/docker.sock');
  }

  static bool isReadOnlyTimeFile(String raw) {
    final norm = normalizePosixPath(raw);
    return norm == '/etc/localtime' || norm == '/etc/timezone';
  }

  /// Narrowly scoped GPU/VPN character devices commonly needed by audited
  /// home media (Jellyfin/Immich) or mesh VPN (Tailscale/WireGuard) containers.
  static bool isSafeScopedVirtualDevice(String raw) {
    final norm = normalizePosixPath(raw);
    return norm == '/dev/dri' ||
        norm.startsWith('/dev/dri/') ||
        norm == '/dev/net/tun';
  }

  /// True when [raw] targets `/dev` or any raw host device outside
  /// [isSafeScopedVirtualDevice] (e.g. `/dev`, `/dev/sda`, `/dev/nvme0`, `/dev/mem`).
  static bool isDangerousHostDevicePath(String raw) {
    final norm = normalizePosixPath(raw);
    if (norm == '/dev') return true;
    if (norm.startsWith('/dev/')) {
      return !isSafeScopedVirtualDevice(norm);
    }
    return false;
  }

  /// True when [raw] targets sensitive host OS, kernel, runtime socket, TrueNAS
  /// database/state, or root directories (`/`, `/data`, `/etc`, `/boot`,
  /// `/root`, `/proc`, `/sys`, `/run`, `/var/run`, `/var/db`,
  /// `/var/lib/docker`, `/var/lib/ix-applications`, `/var/backups`,
  /// `/var/spool`, `/usr`, `/bin`, `/sbin`, `/lib`, `/lib64`).
  static bool isSensitiveHostSystemPath(String raw) {
    final norm = normalizePosixPath(raw);
    if (norm.isEmpty || !norm.startsWith('/')) return false;
    if (isReadOnlyTimeFile(norm)) return false;
    if (norm == '/') return true;
    const blockedRoots = <String>[
      '/data',
      '/etc',
      '/boot',
      '/root',
      '/proc',
      '/sys',
      '/run',
      '/var/run',
      '/var/db',
      '/var/lib/docker',
      '/var/lib/ix-applications',
      '/var/backups',
      '/var/spool',
      '/usr',
      '/bin',
      '/sbin',
      '/lib',
      '/lib64',
    ];
    for (final root in blockedRoots) {
      if (norm == root || norm.startsWith('$root/')) {
        return true;
      }
    }
    return false;
  }

  /// True when [raw] normalizes to `/var/log` or any subpath under `/var/log/`.
  static bool isVarLogPath(String raw) {
    final norm = normalizePosixPath(raw);
    return norm == '/var/log' || norm.startsWith('/var/log/');
  }

  /// True when [raw] targets `/var/log` (or a subpath) without read-only
  /// protection (`:ro` / `read_only: true`).
  static bool isWritableVarLogPath(
    String raw, {
    required bool isReadOnly,
  }) =>
      !isReadOnly && isVarLogPath(raw);
}
