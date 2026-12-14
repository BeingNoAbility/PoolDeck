import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Compact access-mode card rendered on Onboarding so TrueNAS veterans can
/// choose Read-Only Inspection (zero writes) before connecting.
class AccessModeSelectorCard extends StatelessWidget {
  const AccessModeSelectorCard({
    super.key,
    required this.readOnlyMode,
    required this.onChanged,
  });

  final bool readOnlyMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final guardrailColor = context.semanticColors.guardrail;

    return Card(
      color: readOnlyMode
          ? context.semanticColors.guardrailContainer.withValues(alpha: 0.55)
          : theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  readOnlyMode
                      ? Icons.verified_user_outlined
                      : Icons.admin_panel_settings_outlined,
                  size: 18,
                  color: readOnlyMode
                      ? guardrailColor
                      : theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.loginAccessModeTitle,
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                key: const Key('onboarding_access_mode_segment'),
                segments: [
                  ButtonSegment<bool>(
                    value: false,
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(
                      l10n.loginModeFullAdminTitle,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    icon: const Icon(Icons.shield_outlined, size: 16),
                    label: Text(
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? '只读巡检'
                          : 'Read-Only',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: {readOnlyMode},
                onSelectionChanged: (s) => onChanged(s.first),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              readOnlyMode
                  ? l10n.loginModeReadOnlyDesc
                  : l10n.loginModeFullAdminDesc,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Topbar/AppBar badge reflecting the active [SessionAccessMode] and allowing
/// client-enforced Read-Only sessions to unlock or re-lock cleanly.
class ReadOnlyModePill extends StatelessWidget {
  const ReadOnlyModePill({
    super.key,
    this.compact = false,
    this.subtleWhenAdmin = false,
  });

  final bool compact;
  final bool subtleWhenAdmin;

  Future<void> _confirmToggle(
    BuildContext context,
    ConnectionViewModel conn,
  ) async {
    final l10n = AppLocalizations.of(context);
    if (!conn.isReadOnlySession) {
      await conn.setClientReadOnly(true);
      return;
    }
    if (!conn.canUnlockFullAdmin) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.readOnlyUnlockDialogTitle),
        content: Text(l10n.readOnlyUnlockDialogBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.dryRunCancel),
          ),
          FilledButton(
            key: const Key('confirm_unlock_admin_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.readOnlyUnlockAction),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      // Security gate: when Biometric Lock is enabled, require real
      // biometric / OS-credential authentication before elevating from
      // Read-Only Inspection Mode to Full Management.
      if (await conn.vaultService.isBiometricLockEnabled()) {
        if (!context.mounted) return;
        final isZh = Localizations.localeOf(context).languageCode == 'zh';
        final authed = await conn.vaultService.authenticateBiometric(
          isZh
              ? '请验证身份以解锁 TrueNAS 完整管理权限'
              : 'Authenticate to unlock Full Management for TrueNAS',
        );
        if (!authed) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  isZh
                      ? '生物识别验证未通过，保持只读模式。'
                      : 'Biometric authentication failed. Staying in Read-Only Mode.',
                ),
              ),
            );
          }
          return;
        }
      }
      final unlocked = await conn.setClientReadOnly(false);
      if (!unlocked && context.mounted) {
        final isZh = Localizations.localeOf(context).languageCode == 'zh';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isZh
                  ? '服务端只读隔离会话需要重新输入凭据以解锁完整管理权限。'
                  : 'Server-enforced Read-Only session requires re-authenticating to unlock Full Management.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final conn = context.watch<ConnectionViewModel>();
    final mode = conn.accessMode;
    final colors = context.semanticColors;
    final guardrailColor = colors.guardrail;
    final theme = Theme.of(context);

    if (mode == SessionAccessMode.fullAdmin) {
      if (compact) return const SizedBox.shrink();
      if (subtleWhenAdmin) {
        return Tooltip(
          message: l10n.readOnlyLockAction,
          child: SizedBox(
            height: 34,
            child: OutlinedButton(
              key: const Key('lock_readonly_btn'),
              onPressed: () => _confirmToggle(context, conn),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(34, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(color: colors.cardBorder),
                foregroundColor: theme.colorScheme.onSurfaceVariant,
              ),
              child: const Icon(Icons.lock_open_rounded, size: 16),
            ),
          ),
        );
      }
      return SizedBox(
        height: 34,
        child: OutlinedButton.icon(
          key: const Key('lock_readonly_btn'),
          onPressed: () => _confirmToggle(context, conn),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(color: colors.cardBorder),
          ),
          icon: const Icon(Icons.shield_outlined, size: 15),
          label: Text(
            l10n.readOnlyLockAction,
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
      );
    }

    final isServerRo = mode == SessionAccessMode.serverReadOnly;
    final isServerDowngraded = conn.isServerDowngradedReadOnly;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final badgeText = compact
        ? (isZh
            ? (isServerRo
                ? '只读账号'
                : (isServerDowngraded ? '服务端只读' : '只读'))
            : 'Read-Only')
        : (isServerRo
            ? l10n.readOnlyBadgeServer
            : (isServerDowngraded
                ? (isZh ? '服务端只读隔离' : 'Server Read-Only')
                : l10n.readOnlyBadgeClient));

    return SizedBox(
      height: compact ? 28 : 34,
      child: OutlinedButton.icon(
        key: const Key('readonly_status_pill'),
        onPressed: isServerRo ? null : () => _confirmToggle(context, conn),
        style: OutlinedButton.styleFrom(
          minimumSize: Size.zero,
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 11),
          visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: colors.guardrailContainer,
          disabledBackgroundColor: colors.guardrailContainer,
          foregroundColor: guardrailColor,
          disabledForegroundColor: guardrailColor,
          side: BorderSide(color: guardrailColor.withValues(alpha: 0.38)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        icon: Icon(
          Icons.lock_outline_rounded,
          size: compact ? 13 : 15,
          color: guardrailColor,
        ),
        label: Text(
          badgeText,
          style: TextStyle(
            color: guardrailColor,
            fontWeight: FontWeight.w700,
            fontSize: compact ? 11.5 : 12,
          ),
        ),
      ),
    );
  }
}

/// P0-B Configuration Backup & Audit Vault:
/// 1) 100% official `core.download(config.save)` archive downloads
/// 2) Declarative API JSON Audit Snapshots with Timeline Diff & Safety Baseline
/// 3) Local plain-language Notes (never touching TrueNAS SQLite)
class ConfigVaultPage extends StatefulWidget {
  const ConfigVaultPage({super.key});

  @override
  State<ConfigVaultPage> createState() => _ConfigVaultPageState();
}

class _ConfigVaultPageState extends State<ConfigVaultPage> {
  final ScrollController _scrollController = ScrollController();
  bool _includeSecrets = true;
  bool _downloading = false;
  bool _capturing = false;
  int _diffTabIndex = 1; // 1 = Safety Baseline (default), 0 = Timeline Diff
  bool _onlyWarnings = false;
  bool _showIgnored = false;
  final Map<String, bool> _domainExpandedOverrides = {};
  String? _statusBanner;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = context.read<DashboardViewModel>();
      vm.loadDeepAuditContext();
      vm.reloadConfigVault();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBannerIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.offset > 0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _downloadOfficialBackup(DashboardViewModel vm) async {
    setState(() {
      _downloading = true;
      _error = null;
      _statusBanner = null;
    });
    try {
      final rec = await vm.downloadOfficialConfigBackup(
        includeSecretSeed: _includeSecrets,
        includePoolKeys: _includeSecrets,
      );
      if (mounted) {
        final isZh = Localizations.localeOf(context).languageCode == 'zh';
        setState(() {
          final encLabel = rec.isEncrypted ? ' • AES-256-GCM' : '';
          _statusBanner = isZh
              ? '已保存官方配置备份「${rec.filename}」（${PoolDeckFormatters.formatBytes(rec.sizeBytes)}$encLabel，SHA-256: ${rec.sha256Hex.substring(0, 12)}…）'
              : 'Saved official backup "${rec.filename}" (${PoolDeckFormatters.formatBytes(rec.sizeBytes)}$encLabel, SHA-256: ${rec.sha256Hex.substring(0, 12)}…)';
        });
        _scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
        _scrollToBannerIfNeeded();
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _editBackupNoteDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final l10n = AppLocalizations.of(context);
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _EditConfigNoteDialog(
        title: '${l10n.configVaultAddNoteAction}: ${record.filename}',
        hintText: l10n.configVaultNoteHint,
        initialNote: record.note,
      ),
    );
    if (saved != null && mounted) {
      await vm.updateBackupNote(record.id, saved);
    }
  }

  Future<void> _exportBackupDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    // Biometric gate when exporting secret-containing archives if biometric lock is on.
    Future<bool> checkBiometricIfNeeded() async {
      if (!(record.includesSecretSeed || record.includesPoolKeys)) return true;
      final vault = vm.repository.vaultService;
      if (await vault.isBiometricLockEnabled()) {
        final ok = await vault.authenticateBiometric(
          isZh
              ? '请验证身份以导出包含密钥的 TrueNAS 配置备份'
              : 'Authenticate to export a TrueNAS config backup containing keys',
        );
        if (!ok) {
          if (mounted) {
            setState(() {
              _error = isZh
                  ? '生物识别验证未通过，已取消导出。'
                  : 'Biometric authentication failed. Export cancelled.';
            });
          }
          return false;
        }
      }
      return true;
    }

    // Android: prefer zero-dependency native Storage Access Framework
    // (Intent.ACTION_CREATE_DOCUMENT) so users save straight into Downloads,
    // USB, or cloud storage instead of hidden app-private Scoped Storage.
    if (Platform.isAndroid) {
      if (!await checkBiometricIfNeeded() || !mounted) return;
      try {
        final bytes = await vm.readOfficialConfigBackupBytes(record.id);
        final mimeType = record.filename.endsWith('.tar')
            ? 'application/x-tar'
            : 'application/octet-stream';
        final safUri = await AndroidPlatformSecurityBridge.exportBytesWithSaf(
          filename: record.filename,
          mimeType: mimeType,
          bytes: Uint8List.fromList(bytes),
        );
        if (!mounted) return;
        if (safUri != null && safUri.isNotEmpty) {
          setState(() {
            _error = null;
            _statusBanner = isZh
                ? '已通过系统文件保存器导出「${record.filename}」'
                : 'Exported "${record.filename}" via system file picker.';
          });
          _scrollToBannerIfNeeded();
        }
        return;
      } on MissingPluginException {
        // Fallback to path dialog in headless/widget test harnesses.
      } on PlatformException catch (e) {
        if (e.code != 'SAF_UNAVAILABLE') {
          if (mounted) {
            setState(() => _error = e.message ?? e.toString());
            _scrollToBannerIfNeeded();
          }
          return;
        }
      } catch (e) {
        if (mounted) {
          setState(() => _error = e.toString());
          _scrollToBannerIfNeeded();
        }
        return;
      }
    }

    final defaultBase =
        await LocalFileConfigVaultService.resolveDefaultExportDirectory();
    if (!mounted) return;
    final defaultPath = defaultBase.isNotEmpty
        ? '$defaultBase${Platform.pathSeparator}${record.filename}'
        : record.filename;

    String? confirmedPath;
    var usedNativeSavePicker = !Platform.environment.containsKey('FLUTTER_TEST') &&
        !WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (usedNativeSavePicker) {
      try {
        final location = await getSaveLocation(
          suggestedName: record.filename,
          initialDirectory: defaultBase.isNotEmpty ? defaultBase : null,
          confirmButtonText: isZh ? '导出备份' : 'Export Backup',
        );
        confirmedPath = location?.path;
      } on MissingPluginException {
        usedNativeSavePicker = false;
      } on UnimplementedError {
        usedNativeSavePicker = false;
      } catch (_) {
        usedNativeSavePicker = false;
      }
    }

    if (!usedNativeSavePicker) {
      if (!mounted) return;
      confirmedPath = await showDialog<String>(
        context: context,
        builder: (_) => _ExportBackupPathDialog(
          defaultPath: defaultPath,
          isEncrypted: record.isEncrypted,
        ),
      );
    }
    if (confirmedPath == null || confirmedPath.isEmpty || !mounted) return;
    if (!await checkBiometricIfNeeded() || !mounted) return;

    try {
      final out = await vm.exportOfficialConfigBackup(
        backupId: record.id,
        destinationPath: confirmedPath,
      );
      if (mounted) {
        setState(() {
          _error = null;
          _statusBanner = isZh
              ? '已导出官方备份到：${out.path}'
              : 'Exported official backup to: ${out.path}';
        });
        _scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
        _scrollToBannerIfNeeded();
      }
    }
  }

  Future<void> _restoreFromSavedBackup(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final profile = vm.repository.activeProfile;
    final hostname = vm.snapshot?.systemInfo.hostname ?? 'truenas';
    if (profile == null) return;
    try {
      final rawBytes = await vm.repository.configVaultService
          .readOfficialBackupBytes(
        serverId: profile.id,
        backupId: record.id,
      );
      if (!mounted) return;
      final uploadName = record.filename.endsWith('.pdenc')
          ? record.filename.substring(0, record.filename.length - 6)
          : record.filename;
      final bytes = Uint8List.fromList(rawBytes);
      final plan = vm.repository.planUploadOfficialConfigBackup(
        filename: uploadName,
        byteLength: bytes.length,
        hostname: hostname,
        isZh: isZh,
      );
      final ok = await confirmAndRunOpsAction(
        context,
        plan: plan,
        confirmationTextTarget: hostname,
        action: () => vm.repository.uploadOfficialConfigBackup(
          bytes: bytes,
          filename: uploadName,
        ),
        successMessage: isZh
            ? '配置归档「$uploadName」已上传至 TrueNAS，系统将按官方流程重启生效'
            : 'Uploaded "$uploadName" to TrueNAS; system will reboot to apply config',
      );
      if (ok && mounted) {
        setState(() {
          _error = null;
          _statusBanner = isZh
              ? '已通过官方 config.upload 提交恢复「$uploadName」，TrueNAS 正在重启应用配置。'
              : 'Submitted official config.upload restore for "$uploadName"; TrueNAS is rebooting.';
        });
        _scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
        _scrollToBannerIfNeeded();
      }
    }
  }

  Future<void> _restoreFromLocalFile(DashboardViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final hostname = vm.snapshot?.systemInfo.hostname ?? 'truenas';
    const maxBytes = 50 * 1024 * 1024;
    String? uploadName;
    Uint8List? uploadBytes;

    if (Platform.isAndroid) {
      try {
        final picked = await AndroidPlatformSecurityBridge.pickFileToCacheWithSaf(
          maxBytes: maxBytes,
        );
        if (picked == null || !mounted) return;
        final cachedFile = File(picked.path);
        try {
          uploadName = picked.name;
          uploadBytes = await cachedFile.readAsBytes();
        } finally {
          try {
            if (await cachedFile.exists()) {
              await cachedFile.delete();
            }
          } catch (_) {}
        }
      } catch (e) {
        if (mounted) {
          setState(() => _error = e.toString());
          _scrollToBannerIfNeeded();
        }
        return;
      }
    } else {
      String? localPath;
      var usedNativeOpenPicker = !Platform.environment.containsKey('FLUTTER_TEST') &&
          !WidgetsBinding.instance.runtimeType.toString().contains('Test');
      if (usedNativeOpenPicker) {
        try {
          final pickedFile = await openFile(
            acceptedTypeGroups: const [
              XTypeGroup(
                label: 'TrueNAS Config (.tar, .db)',
                extensions: ['tar', 'db'],
              ),
            ],
            confirmButtonText: isZh ? '选择配置归档' : 'Select Config Archive',
          );
          if (pickedFile == null) return;
          final len = await pickedFile.length();
          if (len > maxBytes) {
            if (mounted) {
              setState(() {
                _error = isZh
                    ? '配置文件超过 50 MB 上限。'
                    : 'Config archive exceeds 50 MB limit.';
              });
              _scrollToBannerIfNeeded();
            }
            return;
          }
          uploadBytes = await pickedFile.readAsBytes();
          uploadName = pickedFile.name.isNotEmpty
              ? pickedFile.name
              : pickedFile.path.split(RegExp(r'[\\/]')).last;
        } on MissingPluginException {
          usedNativeOpenPicker = false;
        } on UnimplementedError {
          usedNativeOpenPicker = false;
        } catch (_) {
          usedNativeOpenPicker = false;
        }
      }

      if (!usedNativeOpenPicker) {
        if (!mounted) return;
        final pathCtrl = TextEditingController();
        localPath = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              isZh
                  ? '从本地文件恢复 TrueNAS 配置 (.tar / .db)'
                  : 'Restore TrueNAS Config from File (.tar / .db)',
            ),
            content: TextField(
              key: const Key('config_restore_local_path_input'),
              controller: pathCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '本地配置备份路径' : 'Local Config Archive Path',
                hintText: '/path/to/freenas-v1.db or truenas-config.tar',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(isZh ? '取消' : 'Cancel'),
              ),
              FilledButton(
                key: const Key('config_restore_local_next_btn'),
                onPressed: () => Navigator.of(ctx).pop(pathCtrl.text.trim()),
                child: Text(isZh ? '下一步' : 'Continue'),
              ),
            ],
          ),
        );
        pathCtrl.dispose();
        if (localPath == null || localPath.isEmpty || !mounted) return;
        final file = File(localPath);
        if (!await file.exists()) {
          if (mounted) {
            setState(() {
              _error = isZh
                  ? '找不到指定的本地配置备份文件：$localPath'
                  : 'Config backup file not found: $localPath';
            });
            _scrollToBannerIfNeeded();
          }
          return;
        }
        final len = await file.length();
        if (len > maxBytes) {
          if (mounted) {
            setState(() {
              _error = isZh
                  ? '配置文件超过 50 MB 上限。'
                  : 'Config archive exceeds 50 MB limit.';
            });
            _scrollToBannerIfNeeded();
          }
          return;
        }
        uploadBytes = await file.readAsBytes();
        uploadName = file.uri.pathSegments.where((s) => s.isNotEmpty).last;
      }
    }

    if (!mounted || uploadName == null || uploadBytes == null) return;
    final resolvedName = uploadName;
    final resolvedBytes = uploadBytes;
    final plan = vm.repository.planUploadOfficialConfigBackup(
      filename: resolvedName,
      byteLength: resolvedBytes.length,
      hostname: hostname,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      confirmationTextTarget: hostname,
      action: () => vm.repository.uploadOfficialConfigBackup(
        bytes: resolvedBytes,
        filename: resolvedName,
      ),
      successMessage: isZh
          ? '配置归档「$resolvedName」已上传至 TrueNAS，系统将自动重启生效'
          : 'Uploaded "$resolvedName" to TrueNAS; system will reboot to apply',
    );
    if (ok && mounted) {
      setState(() {
        _error = null;
        _statusBanner = isZh
            ? '已通过官方 config.upload 提交恢复「$resolvedName」，TrueNAS 正在重启应用配置。'
            : 'Submitted official config.upload restore for "$resolvedName"; TrueNAS is rebooting.';
      });
      _scrollToBannerIfNeeded();
    }
  }

  Future<void> _deleteBackupDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isZh ? '删除本地配置备份？' : 'Delete Local Backup?'),
        content: Text(
          isZh
              ? '确定从本机保险箱永久删除 "${record.filename}" 吗？这不会影响 TrueNAS 服务器上的运行配置。'
              : 'Permanently delete "${record.filename}" from your local vault? Your running TrueNAS configuration is unaffected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppLocalizations.of(ctx).dryRunCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.semanticColors.critical,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isZh ? '确认删除' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await vm.deleteOfficialConfigBackup(record.id);
      if (mounted) {
        setState(() {
          _statusBanner = isZh
              ? '已删除本地备份 "${record.filename}"。'
              : 'Deleted local backup "${record.filename}".';
        });
      }
    }
  }

  Future<void> _addTargetNoteDialog(DashboardViewModel vm) async {
    final snap = vm.snapshot;
    if (snap == null) return;
    final l10n = AppLocalizations.of(context);
    final targets = <(String key, String label)>[
      for (final p in snap.pools) ('pool:${p.dto.name}', 'Pool ${p.dto.name}'),
      for (final s in snap.datasets) ('space:${s.dataset.id}', 'Space ${s.dataset.id}'),
      for (final a in snap.installedApps) ('app:${a.name}', 'App ${a.name}'),
      ('system:${snap.systemInfo.hostname}', 'System ${snap.systemInfo.hostname}'),
    ];
    if (targets.isEmpty) return;

    final result = await showDialog<({String targetKey, String label, String note})>(
      context: context,
      builder: (_) => _EditConfigNoteWithTargetDialog(
        title: l10n.configVaultAddNoteAction,
        hintText: l10n.configVaultNoteHint,
        targets: targets,
        existingNotes: vm.configNotes,
      ),
    );
    if (result != null && mounted) {
      await vm.saveConfigNote(
        targetKey: result.targetKey,
        label: result.label,
        note: result.note,
      );
    }
  }

  Future<void> _captureAudit(DashboardViewModel vm) async {
    setState(() {
      _capturing = true;
      _error = null;
      _statusBanner = null;
    });
    try {
      final snap = await vm.captureAuditSnapshot();
      if (mounted) {
        final isZh = Localizations.localeOf(context).languageCode == 'zh';
        setState(() {
          _statusBanner = isZh
              ? '已记录配置审计快照（${snap.poolSummaries.length} 个存储池、${snap.spaceSummaries.length} 个共享空间、${snap.appSummaries.length} 个应用）。'
              : 'Captured declarative audit snapshot (${snap.poolSummaries.length} pools, ${snap.spaceSummaries.length} spaces, ${snap.appSummaries.length} apps).';
        });
        _scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
        _scrollToBannerIfNeeded();
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _editNoteDialog({
    required DashboardViewModel vm,
    required String targetKey,
    required String label,
    String initialNote = '',
  }) async {
    final l10n = AppLocalizations.of(context);
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _EditConfigNoteDialog(
        title: '${l10n.configVaultAddNoteAction}: $label',
        hintText: l10n.configVaultNoteHint,
        initialNote: initialNote,
      ),
    );
    if (saved != null && mounted) {
      await vm.saveConfigNote(
        targetKey: targetKey,
        label: label,
        note: saved,
      );
    }
  }

  String _fmtDate(DateTime dt) {
    final l = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  Widget _buildBackupRecordItem(
    BuildContext context,
    DashboardViewModel vm,
    OfficialConfigBackupRecord b, {
    required bool isZh,
    required bool isCompact,
  }) {
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final badgeColor = b.isEncrypted ? colors.healthy : colors.attention;
    final badgeLabel = b.isEncrypted
        ? (isZh ? 'AES-256-GCM 已加密' : 'AES-256-GCM')
        : (isZh ? '未加密数据库' : 'Unencrypted DB');
    final shaShort = b.sha256Hex.length >= 10
        ? '${b.sha256Hex.substring(0, 10)}…'
        : b.sha256Hex;
    final subtitleText =
        '${_fmtDate(b.createdAt)} • ${PoolDeckFormatters.formatBytes(b.sizeBytes)} • SHA256:$shaShort'
        '${b.note.isNotEmpty ? '\n${isZh ? '备注' : 'Note'}: ${b.note}' : ''}';

    final badge = Container(
      key: Key('config_backup_enc_badge_${b.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        badgeLabel,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: badgeColor,
        ),
      ),
    );

    final filenameText = Text(
      b.filename,
      key: Key('config_backup_filename_${b.id}'),
      maxLines: isCompact ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontWeight: FontWeight.w600,
        fontFamily: 'monospace',
        fontFamilyFallback: [
          'Roboto',
          'DejaVu Sans Mono',
          'sans-serif',
        ],
        fontSize: 13,
      ),
    );

    final actionButtons = Wrap(
      spacing: 2,
      children: [
        IconButton(
          tooltip: isZh ? '编辑备注' : 'Edit note',
          icon: const Icon(Icons.edit_note_rounded, size: 18),
          onPressed: () => _editBackupNoteDialog(vm, b),
        ),
        IconButton(
          key: Key('config_restore_backup_${b.id}'),
          tooltip: isZh
              ? '恢复到此备份 (config.upload)'
              : 'Restore this backup (config.upload)',
          icon: Icon(
            Icons.settings_backup_restore_rounded,
            size: 18,
            color: vm.canDownloadOfficialConfigBackup
                ? colors.attention
                : null,
          ),
          onPressed: vm.canDownloadOfficialConfigBackup
              ? () => _restoreFromSavedBackup(vm, b)
              : null,
        ),
        IconButton(
          key: Key('config_export_backup_${b.id}'),
          tooltip: isZh ? '导出到本地文件' : 'Export to file',
          icon: const Icon(Icons.save_alt_rounded, size: 18),
          onPressed: () => _exportBackupDialog(vm, b),
        ),
        IconButton(
          key: Key('config_delete_backup_${b.id}'),
          tooltip: isZh ? '删除本地备份' : 'Delete backup',
          icon: Icon(
            Icons.delete_outline_rounded,
            size: 18,
            color: colors.critical,
          ),
          onPressed: () => _deleteBackupDialog(vm, b),
        ),
      ],
    );

    if (isCompact) {
      // Two-row compact layout for <560dp portrait phones so filenames always
      // retain full horizontal width instead of collapsing to 0px beside trailing icons.
      return Container(
        key: Key('config_backup_compact_item_${b.id}'),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.cardBorder)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    b.isEncrypted
                        ? Icons.enhanced_encryption_outlined
                        : Icons.storage_outlined,
                    size: 18,
                    color: badgeColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: filenameText),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                badge,
                Text(
                  subtitleText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: actionButtons,
            ),
          ],
        ),
      );
    }

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        b.isEncrypted
            ? Icons.enhanced_encryption_outlined
            : Icons.storage_outlined,
        color: badgeColor,
      ),
      title: Row(
        children: [
          Expanded(child: filenameText),
          const SizedBox(width: 6),
          badge,
        ],
      ),
      subtitle: Text(subtitleText),
      trailing: actionButtons,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final showTech = context.watch<AppPreferencesViewModel>().isProMode;
    final snap = vm.snapshot;
    final backups = vm.configBackups;
    final audits = vm.auditSnapshots;
    final notes = vm.configNotes;

    final liveAudit = snap != null
        ? vm.configAuditUseCase.captureSnapshot(
            snap,
            snapshotTasks: snap.snapshotTasks,
            services: snap.services,
            deepAudit: vm.deepAuditContext,
          )
        : null;

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final timelineDiffs = (liveAudit != null && audits.isNotEmpty)
        ? vm.configAuditUseCase.diffSnapshots(
            previous: audits.first,
            current: liveAudit,
            isChinese: isZh,
          )
        : const <ConfigDiffItem>[];

    final baselineItems = liveAudit != null
        ? vm.configAuditUseCase.evaluateBaselineChecklist(
            liveAudit,
            isChinese: isZh,
            updateCheckPending:
                vm.isCheckingUpdate && snap?.officialUpdate == null,
          )
        : const <ConfigDiffItem>[];

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.all(20),
      children: [
        if (_error != null) ...[
          Card(
            key: const Key('config_vault_error_banner'),
            color: context.semanticColors.critical.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: TextStyle(color: context.semanticColors.critical),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_statusBanner != null) ...[
          Card(
            key: const Key('config_vault_status_banner'),
            color: context.semanticColors.healthy.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _statusBanner!,
                style: TextStyle(
                  color: context.semanticColors.healthy,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Plain-language scope clarification so newcomers never confuse OS
        // config backup (a few MB) with photo/document data backup.
        Container(
          key: const Key('config_vault_scope_callout'),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.semanticColors.cardBorder),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isZh
                      ? '说明：此处备份的是 TrueNAS 系统设置与账号配置（仅数 MB），不含您的照片与文档；如需备份文件请前往「存储与备份」。'
                      : 'Note: This backs up TrueNAS OS settings & accounts (a few MB), not your photos/files. Use "Storage & Backup" for file backups.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        ),

        // 1. Official TrueNAS Config Backup Card
        PoolDeckHoverCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SquircleIconBadge(
                    icon: Icons.archive_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.configVaultBackupCardTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
                const SizedBox(height: 6),
                Text(
                  showTech
                      ? l10n.configVaultBackupCardBody
                      : (isZh
                          ? '一键保存你的存储池、共享文件夹、家庭成员和系统设置。万一将来重装 TrueNAS，把这份备份导入官方后台即可完整还原，全程不修改官方系统。'
                          : 'Back up your pools, Shared Spaces, family accounts, and settings in one click using the official TrueNAS backup format. Restore cleanly on any fresh TrueNAS install.'),
                  key: const Key('config_vault_backup_body_text'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  key: const Key('config_include_secrets_switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    showTech
                        ? l10n.configVaultIncludeSecrets
                        : (isZh
                            ? '同时备份登录凭证与加密硬盘密钥（强烈推荐，重装后免重设）'
                            : 'Also back up saved credentials & encrypted pool keys (recommended)'),
                  ),
                  value: _includeSecrets,
                  onChanged: (_downloading || !vm.canDownloadOfficialConfigBackup)
                      ? null
                      : (v) => setState(() => _includeSecrets = v),
                ),
                if (_includeSecrets) ...[
                  if (vm.repository.vaultService.isUsingVolatileFallback) ...[
                    Container(
                      key: const Key('config_vault_volatile_block_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.semanticColors.critical
                            .withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: context.semanticColors.critical
                              .withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        isZh
                            ? '系统密钥链当前不可用（临时内存会话）：已禁止使用临时内存密钥加密落盘，防止重启后备份永久无法解密。请先恢复系统钥匙串，或关闭“同时备份密钥”仅下载基础配置。'
                            : 'OS Keychain is unavailable (volatile session): encrypted secret backups are blocked so you never create an archive that cannot be decrypted after restart. Restore your OS Keychain or toggle off secrets to save a plain database backup.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.semanticColors.critical,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    Container(
                      key: const Key('config_secrets_warning_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.semanticColors.attention
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: context.semanticColors.attention
                              .withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        showTech
                            ? (isZh
                                ? '包含密码种子（secretseed）与 ZFS 加密密钥：PoolDeck 将自动以本机钥匙串托管的 AES-256-GCM (PDV2) 主密钥加密并以 0600 权限落盘（.tar.pdenc）。如需跨机恢复，点击下方「导出到本地文件」即可解密生成官方原生 .tar 归档。'
                                : 'Contains password secretseed & ZFS pool keys: automatically encrypted at rest with Keychain-backed AES-256-GCM (PDV2, 0600 .tar.pdenc). Use "Export to file" below to decrypt into a native TrueNAS .tar archive for cross-device recovery.')
                            : (isZh
                                ? '这份备份含敏感密钥，下载后会自动在本机加密保管（不怕误泄露）。重要提醒：若担心将来更换电脑，请随时点击列表中的「导出到本地文件」解密存到 U 盘或安全离线处，即可在任意新电脑/新 TrueNAS 上恢复！'
                                : 'This backup includes sensitive keys and is automatically encrypted on this device. Tip: to recover even if this computer is replaced, click "Export to file" below to save a decrypted archive onto an offline USB drive.'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.semanticColors.attention,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
                if (!vm.canDownloadOfficialConfigBackup) ...[
                  Container(
                    key: const Key('config_server_ro_notice'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.semanticColors.guardrailContainer
                          .withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      vm.accessMode == SessionAccessMode.clientReadOnly
                          ? (Localizations.localeOf(context).languageCode == 'zh'
                              ? '当前处于客户端只读巡检模式：为防意外导出敏感配置文件，请先点击顶部“只读模式”徽章解锁完整管理权限后再下载官方配置归档。'
                              : 'Client Read-Only Inspection Mode is active: unlock Full Management from the top bar before downloading official config archives.')
                          : l10n.configVaultServerRoDisabledHint,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.semanticColors.guardrail,
                          ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('config_download_backup_btn'),
                      onPressed: (_downloading ||
                              snap == null ||
                              !vm.canDownloadOfficialConfigBackup ||
                              (_includeSecrets &&
                                  vm.repository.vaultService
                                      .isUsingVolatileFallback))
                          ? null
                          : () => _downloadOfficialBackup(vm),
                      icon: _downloading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_rounded, size: 18),
                      label: Text(l10n.configVaultDownloadAction),
                    ),
                    OutlinedButton.icon(
                      key: const Key('config_restore_from_file_btn'),
                      onPressed: (_downloading ||
                              snap == null ||
                              !vm.canDownloadOfficialConfigBackup)
                          ? null
                          : () => _restoreFromLocalFile(vm),
                      icon: const Icon(
                        Icons.settings_backup_restore_rounded,
                        size: 18,
                      ),
                      label: Text(
                        Localizations.localeOf(context).languageCode == 'zh'
                            ? '从本地文件恢复配置 (.db / .tar)'
                            : 'Restore from Local File (.db / .tar)',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  l10n.configVaultBackupsListTitle(backups.length),
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (backups.isEmpty)
                  Text(
                    l10n.configVaultNoBackups,
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 560;
                      return Column(
                        children: [
                          for (final b in backups)
                            _buildBackupRecordItem(
                              context,
                              vm,
                              b,
                              isZh: isZh,
                              isCompact: isCompact,
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
        ),
        const SizedBox(height: 16),

        // 2. Declarative Audit Snapshot & Diff Engine
        PoolDeckHoverCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SquircleIconBadge(
                        icon: Icons.fact_check_outlined,
                        color: context.semanticColors.healthy,
                        backgroundColor: context.semanticColors.healthyContainer,
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        showTech
                            ? l10n.configVaultAuditTitle
                            : (isZh ? '家用安全体检与配置变动记录' : 'Home Safety Check & Config History'),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                    FilledButton.tonalIcon(
                      key: const Key('config_capture_audit_btn'),
                      onPressed: (_capturing || snap == null)
                          ? null
                          : () => _captureAudit(vm),
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: Text(
                        showTech
                            ? l10n.configVaultCaptureAction
                            : (isZh ? '记录当前配置快照' : 'Save Config Checkpoint'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<int>(
                  key: const Key('config_vault_audit_tabs'),
                  segments: [
                    ButtonSegment(
                      value: 1,
                      label: Text(
                        '${l10n.configVaultTabBaseline} (${baselineItems.length})',
                      ),
                    ),
                    ButtonSegment(
                      value: 0,
                      label: Text(
                        showTech
                            ? '${l10n.configVaultTabTimeline} (${timelineDiffs.length})'
                            : '${isZh ? '配置变动记录' : 'Change History'} (${timelineDiffs.length})',
                      ),
                    ),
                  ],
                  selected: {_diffTabIndex},
                  onSelectionChanged: (s) =>
                      setState(() => _diffTabIndex = s.first),
                ),
                const SizedBox(height: 12),
                if (_diffTabIndex == 0) ...[
                  if (liveAudit != null) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _MiniAuditScopeChip(
                          label: isZh
                              ? '应用 ${liveAudit.appSummaries.length}'
                              : 'Apps ${liveAudit.appSummaries.length}',
                        ),
                        _MiniAuditScopeChip(
                          label: isZh
                              ? '虚拟机 ${liveAudit.vmSummaries.length}'
                              : 'VMs ${liveAudit.vmSummaries.length}',
                        ),
                        _MiniAuditScopeChip(
                          label: isZh
                              ? '网卡 ${liveAudit.interfaceSummaries.length}'
                              : 'NICs ${liveAudit.interfaceSummaries.length}',
                        ),
                        _MiniAuditScopeChip(
                          label: isZh
                              ? '定时任务 ${liveAudit.cronJobSummaries.length}'
                              : 'Cron ${liveAudit.cronJobSummaries.length}',
                        ),
                        _MiniAuditScopeChip(
                          label: isZh
                              ? '启停脚本 ${liveAudit.initScriptSummaries.length}'
                              : 'Scripts ${liveAudit.initScriptSummaries.length}',
                        ),
                        if (liveAudit.nfsShareSummaries.isNotEmpty)
                          _MiniAuditScopeChip(
                            label: 'NFS ${liveAudit.nfsShareSummaries.length}',
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (audits.isEmpty)
                    Text(
                      showTech
                          ? l10n.configVaultNeedSnapshotHint
                          : (isZh
                              ? '先点击右上角「记录当前配置快照」，之后每次修改存储池、共享、虚拟机、网卡、定时任务或自定义应用都能一目了然对比变化。'
                              : 'Save a config checkpoint first to compare changes across pools, spaces, VMs, NICs, cron jobs, scripts, and custom apps over time.'),
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else if (timelineDiffs.isEmpty)
                    Text(
                      l10n.configVaultNoChanges,
                      style: TextStyle(color: context.semanticColors.healthy),
                    )
                  else
                    for (final item in timelineDiffs)
                      _DiffRowCard(
                        item: item,
                        existingNote: notes[item.targetKey]?.note,
                        onEditNote: () => _editNoteDialog(
                          vm: vm,
                          targetKey: item.targetKey,
                          label: item.title,
                          initialNote: notes[item.targetKey]?.note ?? '',
                        ),
                        onNavigate: item.recommendedRoute != null
                            ? () => context.go(item.recommendedRoute!)
                            : null,
                        onOpenNative: (item.nativeWebUiPath != null &&
                                snap != null)
                            ? () => vm.openNativeWebUi(
                                  snap.endpoint.nativeWebUiUri
                                      .replace(path: item.nativeWebUiPath),
                                )
                            : null,
                      ),
                ] else ...[
                  Builder(
                    builder: (context) {
                      final ignoredKeys = vm.ignoredAuditKeys;
                      final activeChecks = baselineItems
                          .where((c) => !ignoredKeys.contains(c.targetKey))
                          .toList(growable: false);
                      final ignoredCount =
                          baselineItems.length - activeChecks.length;
                      final okCount = activeChecks
                          .where((c) => c.changeType == ConfigDiffType.baselineOk)
                          .length;
                      final warnCount = activeChecks.length - okCount;

                      final filteredItems = baselineItems.where((c) {
                        final isIgnored = ignoredKeys.contains(c.targetKey);
                        if (isIgnored && !_showIgnored) return false;
                        if (_onlyWarnings &&
                            c.changeType == ConfigDiffType.baselineOk) {
                          return false;
                        }
                        return true;
                      }).toList(growable: false);

                      const domainSpecs = [
                        (
                          id: 'storage',
                          zh: '存储与硬件健康',
                          en: 'Storage & Hardware',
                          icon: Icons.storage_rounded,
                        ),
                        (
                          id: 'protection',
                          zh: '数据保护与灾备',
                          en: 'Data Protection & Backup',
                          icon: Icons.history_rounded,
                        ),
                        (
                          id: 'security',
                          zh: '账号与网络安全',
                          en: 'Identity & Network Security',
                          icon: Icons.verified_user_outlined,
                        ),
                        (
                          id: 'runtime',
                          zh: '应用与虚拟化运行时',
                          en: 'Apps, VMs & Runtime',
                          icon: Icons.memory_rounded,
                        ),
                      ];

                      final anyDomainOpen = domainSpecs.any((spec) {
                        final items = filteredItems
                            .where((i) => i.domain == spec.id)
                            .toList();
                        if (items.isEmpty) return false;
                        final hasWarn = items.any(
                          (i) =>
                              !ignoredKeys.contains(i.targetKey) &&
                              i.changeType != ConfigDiffType.baselineOk,
                        );
                        return _domainExpandedOverrides[spec.id] ?? hasWarn;
                      });

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Chip(
                                    key: const Key('audit_score_summary_chip'),
                                    visualDensity: VisualDensity.compact,
                                    avatar: Icon(
                                      warnCount == 0
                                          ? Icons.verified_rounded
                                          : Icons.shield_outlined,
                                      size: 16,
                                      color: warnCount == 0
                                          ? context.semanticColors.healthy
                                          : context.semanticColors.attention,
                                    ),
                                    label: Text(
                                      isZh
                                          ? '$okCount/${activeChecks.length} 项达标${warnCount > 0 ? ' • $warnCount 项待处理' : ''}'
                                          : '$okCount/${activeChecks.length} passed${warnCount > 0 ? ' • $warnCount review' : ''}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  FilterChip(
                                    key: const Key('audit_only_warnings_chip'),
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      isZh ? '仅看待处理' : 'Review Only',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    selected: _onlyWarnings,
                                    onSelected: (v) =>
                                        setState(() => _onlyWarnings = v),
                                  ),
                                  if (ignoredCount > 0)
                                    FilterChip(
                                      key: const Key('audit_show_ignored_chip'),
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        isZh
                                            ? '已忽略 ($ignoredCount)'
                                            : 'Ignored ($ignoredCount)',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      selected: _showIgnored,
                                      onSelected: (v) =>
                                          setState(() => _showIgnored = v),
                                    ),
                                  if (vm.isLoadingDeepAudit)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: const Icon(
                                        Icons.sync_rounded,
                                        size: 14,
                                      ),
                                      label: Text(
                                        isZh ? '深度扫描中…' : 'Deep scan…',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                ],
                              ),
                              Wrap(
                                spacing: 4,
                                children: [
                                  TextButton.icon(
                                    key: const Key('audit_expand_all_btn'),
                                    onPressed: () {
                                      setState(() {
                                        for (final spec in domainSpecs) {
                                          _domainExpandedOverrides[spec.id] =
                                              !anyDomainOpen;
                                        }
                                      });
                                    },
                                    icon: Icon(
                                      anyDomainOpen
                                          ? Icons.unfold_less_rounded
                                          : Icons.unfold_more_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      anyDomainOpen
                                          ? (isZh ? '全部折叠' : 'Collapse All')
                                          : (isZh ? '展开全部' : 'Expand All'),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: isZh
                                        ? '重新扫描深度体检项'
                                        : 'Rescan deep audit checks',
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 18,
                                    ),
                                    onPressed: vm.isLoadingDeepAudit
                                        ? null
                                        : () => vm.loadDeepAuditContext(
                                              forceRefresh: true,
                                            ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (filteredItems.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: context.semanticColors.healthyContainer
                                    .withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                isZh
                                    ? '当前筛选条件下没有待处理项，系统基线健康！'
                                    : 'No items requiring attention under the current filter!',
                                style: TextStyle(
                                  color: context.semanticColors.healthy,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            )
                          else
                            for (final spec in domainSpecs) ...[
                              Builder(
                                builder: (context) {
                                  final domainItems = filteredItems
                                      .where((i) => i.domain == spec.id)
                                      .toList(growable: false);
                                  if (domainItems.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  final activeInDomain = domainItems
                                      .where(
                                        (i) => !ignoredKeys.contains(i.targetKey),
                                      )
                                      .toList(growable: false);
                                  final domainWarns = activeInDomain
                                      .where(
                                        (i) =>
                                            i.changeType !=
                                            ConfigDiffType.baselineOk,
                                      )
                                      .length;
                                  final domainOks =
                                      activeInDomain.length - domainWarns;
                                  // L2 rule: auto-expand domain ONLY when warnings exist;
                                  // all-healthy domains stay neatly collapsed with summary badge.
                                  final expanded =
                                      _domainExpandedOverrides[spec.id] ??
                                          (domainWarns > 0);
                                  final accent = domainWarns > 0
                                      ? context.semanticColors.attention
                                      : context.semanticColors.healthy;

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: PoolDeckCollapsibleCard(
                                      headerKey: Key('audit_domain_${spec.id}'),
                                      embedded: true,
                                      title: isZh ? spec.zh : spec.en,
                                      summaryText: domainWarns > 0
                                          ? (isZh
                                              ? '$domainOks/${activeInDomain.length} 达标 • $domainWarns 项建议关注'
                                              : '$domainOks/${activeInDomain.length} passed • $domainWarns to review')
                                          : (isZh
                                              ? '${activeInDomain.length}/${activeInDomain.length} 项全部达标'
                                              : 'All ${activeInDomain.length} checks passed'),
                                      leadingIcon: spec.icon,
                                      accentColor: accent,
                                      expanded: expanded,
                                      onExpansionChanged: (v) => setState(
                                        () => _domainExpandedOverrides[spec.id] =
                                            v,
                                      ),
                                      child: Column(
                                        children: [
                                          for (final item in domainItems)
                                            _DiffRowCard(
                                              item: item,
                                              isIgnored: ignoredKeys
                                                  .contains(item.targetKey),
                                              existingNote:
                                                  notes[item.targetKey]?.note,
                                              onToggleIgnore: () =>
                                                  vm.toggleIgnoreAuditKey(
                                                item.targetKey,
                                              ),
                                              onEditNote: () => _editNoteDialog(
                                                vm: vm,
                                                targetKey: item.targetKey,
                                                label: item.title,
                                                initialNote:
                                                    notes[item.targetKey]?.note ??
                                                        '',
                                              ),
                                              onNavigate:
                                                  item.recommendedRoute != null
                                                      ? () => context.go(
                                                            item.recommendedRoute!,
                                                          )
                                                      : null,
                                              onOpenNative:
                                                  (item.nativeWebUiPath !=
                                                              null &&
                                                          snap != null)
                                                      ? () => vm.openNativeWebUi(
                                                            snap.endpoint
                                                                .nativeWebUiUri
                                                                .replace(
                                                              path: item
                                                                  .nativeWebUiPath,
                                                            ),
                                                          )
                                                      : null,
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
        ),
        const SizedBox(height: 16),

        // 3. Local Plain-Language Config Notes
        PoolDeckHoverCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SquircleIconBadge(
                    icon: Icons.edit_note_rounded,
                    color: context.semanticColors.neutralBadge,
                    backgroundColor: context.semanticColors.neutralBadgeContainer,
                    size: 36,
                  ),
                  Text(
                    l10n.configVaultNotesTitle(notes.length),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                    if (snap != null)
                      OutlinedButton.icon(
                        key: const Key('config_add_pool_note_btn'),
                        onPressed: () => _addTargetNoteDialog(vm),
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: Text(l10n.configVaultAddNoteAction),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (notes.isEmpty)
                  Text(
                    l10n.configVaultNoteHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  for (final entry in notes.values)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.sticky_note_2_outlined),
                      title: Text(
                        entry.label,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(entry.note),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _editNoteDialog(
                          vm: vm,
                          targetKey: entry.targetKey,
                          label: entry.label,
                          initialNote: entry.note,
                        ),
                      ),
                    ),
              ],
            ),
        ),
      ],
    );
  }
}

class _MiniAuditScopeChip extends StatelessWidget {
  const _MiniAuditScopeChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _DiffRowCard extends StatelessWidget {
  const _DiffRowCard({
    required this.item,
    this.existingNote,
    this.isIgnored = false,
    this.onToggleIgnore,
    required this.onEditNote,
    this.onNavigate,
    this.onOpenNative,
  });

  final ConfigDiffItem item;
  final String? existingNote;
  final bool isIgnored;
  final VoidCallback? onToggleIgnore;
  final VoidCallback onEditNote;
  final VoidCallback? onNavigate;
  final VoidCallback? onOpenNative;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final sectionLabel = isZh
        ? switch (item.section.toLowerCase()) {
            'pools' => '存储池',
            'spaces' => '共享空间',
            'users' => '家庭成员',
            'snapshots' => '时光机快照',
            'apps' => '云应用',
            'services' => '系统服务',
            'security' => '安全防护',
            'vms' => '虚拟机',
            'network' => '网络接口',
            'cron' => '定时任务',
            'scripts' => '启停脚本',
            'nfs' => 'NFS 共享',
            'system' => '系统',
            _ => item.section.toUpperCase(),
          }
        : item.section.toUpperCase();
    final (icon, color, badge) = switch (item.changeType) {
      ConfigDiffType.added => (
          Icons.add_circle_outline_rounded,
          context.semanticColors.healthy,
          isZh ? '新增' : 'ADDED',
        ),
      ConfigDiffType.removed => (
          Icons.remove_circle_outline_rounded,
          context.semanticColors.critical,
          isZh ? '移除' : 'REMOVED',
        ),
      ConfigDiffType.changed => (
          Icons.change_circle_outlined,
          context.semanticColors.attention,
          isZh ? '变更' : 'CHANGED',
        ),
      ConfigDiffType.baselineWarning => (
          Icons.warning_amber_rounded,
          context.semanticColors.attention,
          isIgnored ? (isZh ? '已忽略' : 'IGNORED') : (isZh ? '待处理' : 'REVIEW'),
        ),
      ConfigDiffType.baselineOk => (
          Icons.check_circle_outline_rounded,
          context.semanticColors.healthy,
          isIgnored ? (isZh ? '已忽略' : 'IGNORED') : (isZh ? '已达标' : 'OK'),
        ),
    };

    final isDiffItem = item.changeType == ConfigDiffType.added ||
        item.changeType == ConfigDiffType.removed ||
        item.changeType == ConfigDiffType.changed;

    return PoolDeckCollapsibleRow(
      rowKey: Key('audit_row_${item.targetKey}'),
      title: isDiffItem ? '$sectionLabel • ${item.title}' : item.title,
      icon: isIgnored ? Icons.visibility_off_outlined : icon,
      accentColor: color,
      summaryHint: item.summaryValue,
      statusLabel: badge,
      dimmed: isIgnored,
      initiallyExpanded: false,
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.afterValue != null)
            Text(
              isZh
                  ? '当前状态：${item.afterValue}'
                  : 'Current: ${item.afterValue}',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          if (item.details.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final d in item.details.take(8))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        '• $d',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontFamilyFallback: const [
                                'Roboto',
                                'DejaVu Sans Mono',
                                'sans-serif',
                              ],
                            ),
                      ),
                    ),
                  if (item.details.length > 8)
                    Text(
                      isZh
                          ? '…等共 ${item.details.length} 项'
                          : '…and ${item.details.length - 8} more',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
            ),
          ],
          if (item.beforeValue != null) ...[
            const SizedBox(height: 6),
            Text(
              isZh
                  ? '基线建议 / 原值：${item.beforeValue}'
                  : 'Before / Target: ${item.beforeValue}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          if (existingNote != null && existingNote!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              isZh ? '本地备注：$existingNote' : 'Note: $existingNote',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              TextButton.icon(
                onPressed: onEditNote,
                icon: const Icon(Icons.edit_note_rounded, size: 16),
                label: Text(l10n.configVaultAddNoteAction),
              ),
              if (onToggleIgnore != null)
                TextButton.icon(
                  key: Key('audit_ignore_btn_${item.targetKey}'),
                  onPressed: onToggleIgnore,
                  icon: Icon(
                    isIgnored
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 16,
                  ),
                  label: Text(
                    isIgnored
                        ? (isZh ? '恢复检查' : 'Unignore')
                        : (isZh ? '已知悉/忽略' : 'Ignore'),
                  ),
                ),
              if (onNavigate != null &&
                  item.changeType != ConfigDiffType.baselineOk)
                OutlinedButton.icon(
                  onPressed: onNavigate,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: Text(l10n.configVaultFixSafelyAction),
                ),
              if (onOpenNative != null)
                OutlinedButton.icon(
                  onPressed: onOpenNative,
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: Text(
                    isZh ? '打开 TrueNAS 对应页' : 'Open TrueNAS Page',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExportBackupPathDialog extends StatefulWidget {
  const _ExportBackupPathDialog({
    required this.defaultPath,
    required this.isEncrypted,
  });

  final String defaultPath;
  final bool isEncrypted;

  @override
  State<_ExportBackupPathDialog> createState() =>
      _ExportBackupPathDialogState();
}

class _ExportBackupPathDialogState extends State<_ExportBackupPathDialog> {
  late final TextEditingController _pathCtrl;

  @override
  void initState() {
    super.initState();
    _pathCtrl = TextEditingController(text: widget.defaultPath);
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return AlertDialog(
      title: Text(isZh ? '导出官方配置备份' : 'Export Official Config Backup'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.isEncrypted) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color:
                      context.semanticColors.attention.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isZh
                      ? '安全提醒：导出后的 .tar 文件将解密为 TrueNAS 原生明文归档（内含密钥种子与加密池密钥），请妥善保管并及时转存至离线 U 盘或密码管理器。'
                      : 'Security notice: The exported .tar file will be decrypted to the native TrueNAS archive format (containing secretseed & pool keys). Store it offline safely.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.semanticColors.attention,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('config_export_path_input'),
              controller: _pathCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '导出路径' : 'Destination Path',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).dryRunCancel),
        ),
        FilledButton(
          key: const Key('config_export_confirm_btn'),
          onPressed: () => Navigator.of(context).pop(_pathCtrl.text.trim()),
          child: Text(
            widget.isEncrypted
                ? (isZh ? '解密并导出' : 'Decrypt & Export')
                : (isZh ? '导出备份文件' : 'Export Backup'),
          ),
        ),
      ],
    );
  }
}

class _EditConfigNoteDialog extends StatefulWidget {
  const _EditConfigNoteDialog({
    required this.title,
    required this.hintText,
    required this.initialNote,
  });

  final String title;
  final String hintText;
  final String initialNote;

  @override
  State<_EditConfigNoteDialog> createState() => _EditConfigNoteDialogState();
}

class _EditConfigNoteDialogState extends State<_EditConfigNoteDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: TextField(
          key: const Key('config_note_input'),
          controller: _ctrl,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: widget.hintText,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('config_note_save_btn'),
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}

class _EditConfigNoteWithTargetDialog extends StatefulWidget {
  const _EditConfigNoteWithTargetDialog({
    required this.title,
    required this.hintText,
    required this.targets,
    required this.existingNotes,
  });

  final String title;
  final String hintText;
  final List<(String key, String label)> targets;
  final Map<String, ConfigNoteEntry> existingNotes;

  @override
  State<_EditConfigNoteWithTargetDialog> createState() =>
      _EditConfigNoteWithTargetDialogState();
}

class _EditConfigNoteWithTargetDialogState
    extends State<_EditConfigNoteWithTargetDialog> {
  late String _selectedKey;
  late String _selectedLabel;
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _selectedKey = widget.targets.first.$1;
    _selectedLabel = widget.targets.first.$2;
    _ctrl = TextEditingController(
      text: widget.existingNotes[_selectedKey]?.note ?? '',
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              key: const Key('config_note_target_dropdown'),
              initialValue: _selectedKey,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isZh ? '关联对象（存储池 / 共享 / 应用 / 系统）' : 'Target Item',
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final t in widget.targets)
                  DropdownMenuItem(value: t.$1, child: Text(t.$2)),
              ],
              onChanged: (val) {
                if (val == null) return;
                final match = widget.targets.firstWhere((e) => e.$1 == val);
                setState(() {
                  _selectedKey = match.$1;
                  _selectedLabel = match.$2;
                  _ctrl.text = widget.existingNotes[_selectedKey]?.note ?? '';
                });
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('config_note_input'),
              controller: _ctrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: widget.hintText,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('config_note_save_btn'),
          onPressed: () => Navigator.of(context).pop((
            targetKey: _selectedKey,
            label: _selectedLabel,
            note: _ctrl.text,
          )),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
