import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/connection/connection_form_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Shared Dry-Run -> non-blocking background dispatch flow to start an online
/// ZFS pool scrub (matching `boot.scrub` `isBackgroundJob: true` semantics).
Future<void> runPoolScrubFlow(
  BuildContext context,
  DashboardViewModel vm,
  PoolDto pool,
  bool showTech,
) async {
  final l10n = AppLocalizations.of(context);
  final runner = PoolDeckActionRunner.of(context);
  final rootNav = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final screenWidth = MediaQuery.maybeSizeOf(context)?.width;
  final op = vm.scrubPoolOp(pool);
  final ok = await runner.runOperationAction<void>(
    context,
    operation: op,
    execute: vm.runStorageOperation,
    initiallyExpanded: showTech,
  );
  if (ok) {
    runner.showBackgroundJobSnackBar(
      messenger: messenger,
      rootNav: rootNav,
      l10n: l10n,
      screenWidth: screenWidth,
      message: l10n.jobScrubDispatchedToast(pool.name),
    );
    if (context.mounted) {
      await vm.refresh(forceRefresh: true);
    }
  }
}

/// Shared Dry-Run -> JobProgress flow to wipe an unused (or exported_zpool)
/// physical disk on both Desktop and Mobile overview/storage screens.
Future<void> runWipeUnusedDiskFlow(
  BuildContext context,
  DashboardViewModel vm,
  DiskDto disk,
  bool showTech,
) async {
  final plan = vm.poolWizard.buildWipeDiskPlan(disk);
  final ok = await PoolDeckActionRunner.of(context).runJob(
    context,
    plan: plan,
    initiallyExpanded: showTech,
    confirmationTextTarget: disk.name,
    startJob: () => vm.wipeDisk(disk.name),
  );
  if (ok && context.mounted) {
    await vm.refresh(forceRefresh: true);
  }
}

/// Lightweight confirmation dialog on Disconnect offering optional revocation
/// of this device's provisioned API key on TrueNAS so users don't accumulate
/// stale admin keys.
Future<void> runDisconnectFlow(
  BuildContext context,
  ConnectionViewModel conn,
  DashboardViewModel dash,
) async {
  final profile = conn.activeProfile;
  final canRevokeKey = profile != null &&
      !profile.isDemo &&
      profile.apiKeyId != null &&
      SessionAccessPolicy.of(context, listen: false)
          .canWrite(const ['api_key.delete']);

  final result = await showDialog<_DisconnectDecision>(
    context: context,
    builder: (_) => _DisconnectConfirmDialog(
      serverName: profile?.name ?? 'TrueNAS',
      canRevokeKey: canRevokeKey,
    ),
  );
  if (result == null || !context.mounted) return;
  await conn.disconnect(revokeApiKey: result.revokeApiKey);
  dash.clear();
  if (context.mounted) {
    context.go('/onboarding');
  }
}

class _DisconnectDecision {
  const _DisconnectDecision({required this.revokeApiKey});
  final bool revokeApiKey;
}

class _DisconnectConfirmDialog extends StatefulWidget {
  const _DisconnectConfirmDialog({
    required this.serverName,
    required this.canRevokeKey,
  });

  final String serverName;
  final bool canRevokeKey;

  @override
  State<_DisconnectConfirmDialog> createState() =>
      _DisconnectConfirmDialogState();
}

class _DisconnectConfirmDialogState extends State<_DisconnectConfirmDialog> {
  bool _revokeKey = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    return AlertDialog(
      title: Text(AppLocalizations.of(context).devOpsDisconnectFromNas),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context).devOpsDisconnectFrom((widget.serverName).toString()),
            ),
            if (widget.canRevokeKey) ...[
              const SizedBox(height: 12),
              CheckboxListTile(
                key: const Key('disconnect_revoke_api_key_checkbox'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _revokeKey,
                onChanged: (v) => setState(() => _revokeKey = v ?? false),
                title: Text(
                  AppLocalizations.of(context).devOpsAlsoRevokeThisDeviceApi,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                subtitle: Text(
                  AppLocalizations.of(context).devOpsYouWillNeedToRe,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('disconnect_confirm_btn'),
          style: _revokeKey
              ? FilledButton.styleFrom(
                  backgroundColor: colors.criticalFill,
                  foregroundColor: colors.onCriticalFill,
                )
              : null,
          onPressed: () => Navigator.of(context).pop(
            _DisconnectDecision(revokeApiKey: _revokeKey),
          ),
          child: Text(AppLocalizations.of(context).devOpsDisconnect),
        ),
      ],
    );
  }
}

/// Shared red destructive Dry-Run + hostname typed confirmation flow for
/// safely rebooting or shutting down the TrueNAS host.
Future<void> runSystemPowerFlow(
  BuildContext context,
  DashboardViewModel vm, {
  required bool isShutdown,
  required bool showTech,
}) async {
  final hostname = vm.snapshot?.systemInfo.hostname ?? 'truenas';
  final plan = isShutdown
      ? vm.buildShutdownSystemPlan(hostname)
      : vm.buildRebootSystemPlan(hostname);
  final l10n = AppLocalizations.of(context);
  await PoolDeckActionRunner.of(context).runAction(
    context,
    plan: plan,
    initiallyExpanded: showTech,
    confirmationTextTarget: hostname,
    beforeExecute: () async {
      final vault = vm.sessionRepository.vaultService;
      if (await vault.isBiometricLockEnabled()) {
        if (!context.mounted) return false;
        final authL10n = AppLocalizations.of(context);
        final result = await vault.authenticateBiometricDetailed(
          isShutdown
              ? authL10n.devOpsAuthenticateToShutDownTruenas
              : authL10n.devOpsAuthenticateToRebootTruenas,
        );
        if (!result.authenticated) {
          if (context.mounted) {
            final msgL10n = AppLocalizations.of(context);
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(
                content: Text(
                  localizeBiometricFailure(
                    msgL10n,
                    result,
                    fallback: msgL10n.bioErrUnavailable,
                  ),
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return false;
        }
      }
      return true;
    },
    action: () async {
      if (isShutdown) {
        await vm.shutdownSystem();
      } else {
        await vm.rebootSystem();
      }
    },
    successMessage: isShutdown
        ? l10n.devOpsGracefulShutdownCommandSentTo(hostname)
        : l10n.devOpsGracefulRebootCommandSentTo(hostname),
    onError: (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).formatUserError(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    },
  );
}

/// Opens Saved Servers & TOFU Fingerprint Manager with optional biometric check
/// when Biometric Lock is enabled.
Future<void> openSavedServersAndTofuSheet(
  BuildContext context, {
  double desktopWidth = 580,
}) async {
  final l10n = AppLocalizations.of(context);
  final conn = context.read<ConnectionViewModel>();
  if (await conn.vaultService.isBiometricLockEnabled()) {
    final result = await conn.vaultService.authenticateBiometricDetailed(
      l10n.devOpsAuthenticateToManageSavedServers,
    );
    if (!result.authenticated) {
      if (context.mounted) {
        final msgL10n = AppLocalizations.of(context);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              localizeBiometricFailure(
                msgL10n,
                result,
                fallback: msgL10n.bioErrUnavailable,
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
  }
  if (!context.mounted) return;
  await showPoolDeckActionSheet<void>(
    context: context,
    desktopWidth: desktopWidth,
    builder: (_) => const SavedServersAndTofuSheet(),
  );
}

/// Adaptive sheet managing Saved NAS Server Profiles and Pinned TOFU TLS
/// Certificate Fingerprints (view, copy, delete/revoke).
class SavedServersAndTofuSheet extends StatefulWidget {
  const SavedServersAndTofuSheet({super.key});

  @override
  State<SavedServersAndTofuSheet> createState() =>
      _SavedServersAndTofuSheetState();
}

class _SavedServersAndTofuSheetState extends State<SavedServersAndTofuSheet> {
  Map<String, String> _pins = const {};
  bool _loadingPins = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    final conn = context.read<ConnectionViewModel>();
    await conn.refreshSavedProfiles();
    final pins = await conn.vaultService.listPinnedFingerprints();
    if (mounted) {
      setState(() {
        _pins = pins;
        _loadingPins = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final conn = context.watch<ConnectionViewModel>();
    bool showTech = false;
    try {
      showTech = context.watch<AppPreferencesViewModel>().isProMode;
    } catch (_) {}
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final profiles = conn.savedProfiles;

    return PoolDeckSheetScaffold(
      title: showTech
          ? (AppLocalizations.of(context).devOpsSavedServersTrustedTlsCertificates)
          : (AppLocalizations.of(context).devOpsSavedServersTrustedCertificates),
      accessScope: SheetAccessScope.localClientOnly,
      subtitle: AppLocalizations.of(context).devOpsManageLocallySavedNasProfiles,
      icon: Icons.verified_user_outlined,
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).uiClose),
        ),
      ],
      body: Column(
        key: const Key('saved_servers_tofu_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).devOpsSavedNasServerProfiles((profiles.length).toString()),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (profiles.isEmpty)
            Text(
              AppLocalizations.of(context).devOpsNoSavedServerProfilesYet,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final p in profiles)
              _buildProfileCard(context, conn, p, theme, colors),
          const SizedBox(height: 16),
          Text(
            showTech
                ? (AppLocalizations.of(context).devOpsPinnedTlsCertificateFingerprintsTofu((_pins.length).toString()))
                : (AppLocalizations.of(context).devOpsTrustedServerCertificateFingerprints((_pins.length).toString())),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (_loadingPins)
            const Center(child: CircularProgressIndicator())
          else if (_pins.isEmpty)
            Text(
              AppLocalizations.of(context).devOpsNoTrustedServerCertificateFingerprints,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final entry in _pins.entries)
              _buildPinCard(context, conn, entry, colors),
        ],
      ),
    );
  }

  Widget _buildProfileCard(
    BuildContext context,
    ConnectionViewModel conn,
    NasServerProfile p,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: Icon(
            Icons.dns_rounded,
            color: conn.activeProfile?.id == p.id
                ? colors.healthy
                : theme.colorScheme.primary,
          ),
          title: Text(
            p.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            [
              p.lanDisplayAddress,
              if (p.remoteDisplayAddress != null)
                '${AppLocalizations.of(context).devOpsRemote}: ${p.remoteDisplayAddress}',
              if (p.apiKeyId != null) 'API Key #${p.apiKeyId}',
            ].join(' • '),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: Key('manage_edit_profile_${p.id}'),
                tooltip: AppLocalizations.of(context).devOpsEditServerProfile,
                icon: const Icon(Icons.edit_outlined, size: 19),
                onPressed: () async {
                  final updated = await EditServerProfileSheet.show(
                    context,
                    profile: p,
                  );
                  if (updated != null) await _reload();
                },
              ),
              IconButton(
                key: Key('manage_delete_profile_${p.id}'),
                color: colors.critical,
                tooltip: AppLocalizations.of(context).devOpsDeleteProfileKeys,
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: _busy ? null : () => _deleteProfile(context, conn, p),
              ),
            ],
          ),
        ),
      );

  Future<void> _deleteProfile(
    BuildContext context,
    ConnectionViewModel conn,
    NasServerProfile p,
  ) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showPoolDeckConfirmDialog(
      context: context,
      title: l10n.manageDeleteProfileConfirmTitle,
      message: l10n.manageDeleteProfileConfirmBody(p.name),
      confirmLabel: l10n.vaultDelete,
      isDestructive: true,
      confirmButtonKey: Key('confirm_manage_delete_profile_${p.id}'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await conn.deleteSavedProfile(p.id);
      await _reload();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).localizeConnectionError(
                AppLocalizations.of(context).formatUserError(e),
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildPinCard(
    BuildContext context,
    ConnectionViewModel conn,
    MapEntry<String, String> entry,
    PoolDeckSemanticColors colors,
  ) =>
      Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: Icon(Icons.fingerprint_rounded, color: colors.guardrail),
          title: Text(
            entry.key,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            entry.value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: kPoolDeckMonoFontFallback,
              fontSize: 11,
            ),
          ),
          trailing: Wrap(
            spacing: 2,
            children: [
              IconButton(
                tooltip: AppLocalizations.of(context).devOpsCopyFingerprint,
                icon: const Icon(Icons.copy_rounded, size: 18),
                onPressed: () =>
                    copyToClipboardWithFeedback(context, entry.value),
              ),
              IconButton(
                key: Key('tofu_forget_pin_${entry.key}'),
                color: colors.critical,
                tooltip: AppLocalizations.of(context).devOpsForgetCertificatePin,
                icon: const Icon(Icons.link_off_rounded, size: 18),
                onPressed: _busy ? null : () => _forgetPin(context, conn, entry.key),
              ),
            ],
          ),
        ),
      );

  Future<void> _forgetPin(
    BuildContext context,
    ConnectionViewModel conn,
    String hostKey,
  ) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showPoolDeckConfirmDialog(
      context: context,
      title: l10n.tofuForgetPinConfirmTitle,
      message: l10n.tofuForgetPinConfirmBody(hostKey),
      confirmLabel: l10n.devOpsForgetCertificatePin,
      isDestructive: true,
      confirmButtonKey: Key('confirm_tofu_forget_pin_$hostKey'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await conn.vaultService.removePinnedFingerprint(hostKey);
      await _reload();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).localizeConnectionError(
                AppLocalizations.of(context).formatUserError(e),
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
