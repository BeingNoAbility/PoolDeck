import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/external_store_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
      setState(() => _error = _formatSyncError(e, isZh: isZh));
    } finally {
      if (mounted) setState(() => _busySourceId = null);
    }
  }

  String _formatSyncError(Object error, {required bool isZh}) {
    final msg = error.toString();
    if (error is UnsafeExternalStoreArchiveException &&
        msg.toLowerCase().contains('download limit')) {
      final limitMb =
          kExternalStoreMaxDownloadBytes ~/ (1024 * 1024);
      return AppLocalizations.of(context).extStStoreZipExceedsTheMb((limitMb).toString());
    }
    if (msg.contains('HTTP 404')) {
      return AppLocalizations.of(context).extStStoreDownloadReturnedHttp404;
    }
    return msg;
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

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).extStManageExternalAppStores,
      icon: Icons.storefront_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
              AppLocalizations.of(context).extStNoThirdPartyStoresAre,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('ext_store_mirror_input'),
            controller: _mirrorCtrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: AppLocalizations.of(context).extStOptionalMirrorPrefixAppliedTo,
              hintText: 'https://gh-proxy.com/',
              helperText: AppLocalizations.of(context).extStExampleHttpsGhProxyCom,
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
              AppLocalizations.of(context).extStTipTheMirrorPrefixSpeeds,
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
            Builder(
              builder: (_) {
                final existing = subscribedIds[preset.id];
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
                          ? (AppLocalizations.of(context).extStSubscribedCachedApps((existing.appCount).toString()))
                          : AppLocalizations.of(context)
                              .resolveMessage(preset.descriptionMessage),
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
                                    tooltip: AppLocalizations.of(context).extStRefresh,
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
                                    tooltip: AppLocalizations.of(context).extStRemoveStore,
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: context.semanticColors.critical,
                                    ),
                                    onPressed: _busySourceId != null
                                        ? null
                                        : () => vm.removeExternalStore(existing.id),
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
                                child: Text(AppLocalizations.of(context).extStAdd),
                              ),
                  ),
                );
              },
            ),
          if (subscribed.any((s) =>
              !kBuiltInExternalStorePresets.any((p) => p.id == s.id))) ...[
            const SizedBox(height: 10),
            Text(
              AppLocalizations.of(context).extStSubscribedCustomStores,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            for (final s in subscribed.where((s) =>
                !kBuiltInExternalStorePresets.any((p) => p.id == s.id)))
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${s.appCount} apps · ${s.zipUrl}',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: context.semanticColors.critical,
                    ),
                    onPressed: () => vm.removeExternalStore(s.id),
                  ),
                ),
              ),
          ],
          const Divider(height: 24),
          Text(
            AppLocalizations.of(context).extStAddCustomXCasaosZip,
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
              labelText: AppLocalizations.of(context).extStStoreName,
              hintText: AppLocalizations.of(context).extStEGMyCommunityStore,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('ext_store_url_input'),
            controller: _urlCtrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: AppLocalizations.of(context).extStStoreZipUrlHttps,
              hintText: 'https://github.com/org/repo/releases/latest/download/main.zip',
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
              label: Text(AppLocalizations.of(context).extStAddSync),
            ),
          ),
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
}
