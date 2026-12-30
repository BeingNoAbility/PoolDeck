import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/external_store_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Opt-in manager for `x-casaos` single-ZIP external community app stores.
///
/// Cold start has 0 enabled sources (zero silent network). Users explicitly
/// subscribe to presets (CasaOS / LinuxServer.io / AppStore Play / Coolstore)
/// or enter a custom ZIP URL with an optional mirror acceleration prefix.
class ExternalStoreManagerSheet extends StatefulWidget {
  const ExternalStoreManagerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 620,
      builder: (_) => const ExternalStoreManagerSheet(),
    );
  }

  @override
  State<ExternalStoreManagerSheet> createState() =>
      _ExternalStoreManagerSheetState();
}

class _ExternalStoreManagerSheetState extends State<ExternalStoreManagerSheet> {
  final _nameCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  final _mirrorCtrl = TextEditingController();

  String? _busySourceId;
  String? _error;
  String? _statusBanner;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<DashboardViewModel>().loadExternalStoresCache();
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _mirrorCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncSource({
    required String id,
    required String name,
    required String zipUrl,
    required String mirrorPrefix,
  }) async {
    final vm = context.read<DashboardViewModel>();
    setState(() {
      _busySourceId = id;
      _error = null;
      _statusBanner = null;
    });
    try {
      final synced = await vm.addOrSyncExternalStore(
        id: id,
        name: name,
        zipUrl: zipUrl,
        mirrorPrefix: mirrorPrefix,
      );
      if (!mounted) return;
      setState(() {
        _statusBanner = AppLocalizations.of(context).extStSyncedAppsCachedLocallyFor((synced.name).toString(), (synced.appCount).toString());
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _formatSyncError(e));
    } finally {
      if (mounted) setState(() => _busySourceId = null);
    }
  }

  String _formatSyncError(Object error) {
    final l10n = AppLocalizations.of(context);
    if (error is UnsafeExternalStoreArchiveException) {
      final lower = error.message.toLowerCase();
      if (lower.contains('download limit')) {
        final limitMb = kExternalStoreMaxDownloadBytes ~/ (1024 * 1024);
        return l10n.extStStoreZipExceedsTheMb(limitMb.toString());
      }
      if (lower.contains('symbolic link') ||
          lower.contains('symlink') ||
          lower.contains('archive_symlink_rejected')) {
        return l10n.extStUnsafeSymlinkRejected;
      }
      return l10n.extStArchiveSecurityRejected;
    }
    final msg = error.toString();
    if (msg.contains('HTTP 404')) {
      return l10n.extStStoreDownloadReturnedHttp404;
    }
    return l10n.formatUserError(error);
  }

  Future<void> _addCustom() async {
    final name = _nameCtrl.text.trim();
    final url = _urlCtrl.text.trim();
    if (name.isEmpty || url.isEmpty) {
      setState(() {
        _error = AppLocalizations.of(context).extStPleaseEnterBothStoreName;
      });
      return;
    }
    await _syncSource(
      id: name,
      name: name,
      zipUrl: url,
      mirrorPrefix: _mirrorCtrl.text.trim(),
    );
    if (_error == null && mounted) {
      _nameCtrl.clear();
      _urlCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DashboardViewModel>();
    final subscribed = vm.externalStoreSources;
    final subscribedIds = {for (final s in subscribed) s.id: s};
    final customSources = subscribed
        .where((s) => !kBuiltInExternalStorePresets.any((p) => p.id == s.id))
        .toList();

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).extStManageExternalAppStores,
      accessScope: SheetAccessScope.localClientOnly,
      icon: Icons.storefront_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ..._buildIntroAndMirrorSection(context),
          const SizedBox(height: 14),
          Text(
            AppLocalizations.of(context).extStCommunityPresetsOptIn,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final preset in kBuiltInExternalStorePresets)
            _buildPresetCard(
              context,
              vm: vm,
              preset: preset,
              existing: subscribedIds[preset.id],
            ),
          if (customSources.isNotEmpty)
            ..._buildCustomStoresSection(
              context,
              vm: vm,
              customSources: customSources,
            ),
          const Divider(height: 24),
          ..._buildAddCustomStoreForm(context),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).extStDone),
        ),
      ],
    );
  }

  List<Widget> _buildIntroAndMirrorSection(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .primaryContainer
              .withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          l10n.extStNoThirdPartyStoresAre,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('ext_store_mirror_input'),
        controller: _mirrorCtrl,
        decoration: InputDecoration(
          isDense: true,
          labelText: l10n.extStOptionalMirrorPrefixAppliedTo,
          hintText: 'https://gh-proxy.com/',
          helperText: l10n.extStExampleHttpsGhProxyCom,
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          l10n.extStTipTheMirrorPrefixSpeeds,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 11.5,
              ),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(
          _error!,
          style: TextStyle(
            color: context.semanticColors.critical,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ],
      if (_statusBanner != null) ...[
        const SizedBox(height: 8),
        Text(
          _statusBanner!,
          style: TextStyle(
            color: context.semanticColors.healthy,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ],
    ];
  }

  Widget _buildPresetCard(
    BuildContext context, {
    required DashboardViewModel vm,
    required ExternalStorePreset preset,
    required ExternalAppStoreSource? existing,
  }) {
    final l10n = AppLocalizations.of(context);
    final busy = _busySourceId == preset.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(
          preset.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          existing != null
              ? l10n.extStSubscribedCachedApps(existing.appCount.toString())
              : l10n.resolveMessage(preset.descriptionMessage),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        trailing: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : existing != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.extStRefresh,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        onPressed: _busySourceId != null
                            ? null
                            : () => _syncSource(
                                  id: preset.id,
                                  name: preset.name,
                                  zipUrl: preset.zipUrl,
                                  mirrorPrefix: _mirrorCtrl.text.trim().isNotEmpty
                                      ? _mirrorCtrl.text.trim()
                                      : existing.mirrorPrefix,
                                ),
                      ),
                      IconButton(
                        color: context.semanticColors.critical,
                        tooltip: l10n.extStRemoveStore,
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        onPressed: _busySourceId != null
                            ? null
                            : () => _confirmRemoveStore(vm, existing),
                      ),
                    ],
                  )
                : FilledButton.tonal(
                    key: Key('ext_preset_add_${preset.id}'),
                    onPressed: _busySourceId != null
                        ? null
                        : () => _syncSource(
                              id: preset.id,
                              name: preset.name,
                              zipUrl: preset.zipUrl,
                              mirrorPrefix: _mirrorCtrl.text.trim(),
                            ),
                    child: Text(l10n.extStAdd),
                  ),
      ),
    );
  }

  Future<void> _confirmRemoveStore(
    DashboardViewModel vm,
    ExternalAppStoreSource source,
  ) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showPoolDeckConfirmDialog(
      context: context,
      title: l10n.extStoreRemoveConfirmTitle,
      message: l10n.extStoreRemoveConfirmBody(source.name),
      confirmLabel: l10n.extStRemoveStore,
      isDestructive: true,
    );
    if (ok && mounted) {
      await vm.removeExternalStore(source.id);
    }
  }

  List<Widget> _buildCustomStoresSection(
    BuildContext context, {
    required DashboardViewModel vm,
    required List<ExternalAppStoreSource> customSources,
  }) {
    final l10n = AppLocalizations.of(context);
    return [
      const SizedBox(height: 10),
      Text(
        l10n.extStSubscribedCustomStores,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      for (final s in customSources)
        Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: ListTile(
            dense: true,
            title: Text(
              s.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              l10n.extStoreAppsCount(s.appCount.toString(), s.zipUrl),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              color: context.semanticColors.critical,
              tooltip: l10n.extStRemoveStore,
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              onPressed: _busySourceId != null
                  ? null
                  : () => _confirmRemoveStore(vm, s),
            ),
          ),
        ),
    ];
  }

  List<Widget> _buildAddCustomStoreForm(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return [
      Text(
        l10n.extStAddCustomXCasaosZip,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('ext_store_name_input'),
        controller: _nameCtrl,
        decoration: InputDecoration(
          isDense: true,
          labelText: l10n.extStStoreName,
          hintText: l10n.extStEGMyCommunityStore,
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('ext_store_url_input'),
        controller: _urlCtrl,
        decoration: InputDecoration(
          isDense: true,
          labelText: l10n.extStStoreZipUrlHttps,
          hintText:
              'https://github.com/org/repo/releases/latest/download/main.zip',
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          key: const Key('ext_store_add_btn'),
          onPressed: _busySourceId != null ? null : _addCustom,
          icon: const Icon(Icons.add_rounded, size: 16),
          label: Text(l10n.extStAddSync),
        ),
      ),
    ];
  }
}
