import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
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
        _statusBanner = isZh
            ? '已同步「${synced.name}」：共缓存 ${synced.appCount} 款社区应用（本地离线秒搜）。'
            : 'Synced "${synced.name}": ${synced.appCount} apps cached locally for 0ms offline search.';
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
          ExternalAppStoreService.kMaxDownloadBytes ~/ (1024 * 1024);
      return isZh
          ? '商店 ZIP 体积超过安全上限（$limitMb MB）。GitHub 源码分支打包常包含大量高清截图，请改用该仓库 Releases 中的轻量版 .zip 链接。'
          : 'Store ZIP exceeds the $limitMb MB safety limit. Raw GitHub branch archives often bundle large screenshots — use the repository\'s lightweight Release .zip instead.';
    }
    if (msg.contains('HTTP 404')) {
      return isZh
          ? '商店下载地址返回 404（上游仓库或分支可能已移动、重命名或停止维护），请检查链接是否最新或改用其他社区源。'
          : 'Store download returned HTTP 404 (the upstream repository or branch may have moved, been renamed, or been taken offline). Please verify the URL or choose another store.';
    }
    return msg;
  }

  Future<void> _addCustom() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final name = _nameCtrl.text.trim();
    final url = _urlCtrl.text.trim();
    if (name.isEmpty || url.isEmpty) {
      setState(() {
        _error = isZh
            ? '请填写商店名称与 ZIP 下载链接。'
            : 'Please enter both store name and ZIP URL.';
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DashboardViewModel>();
    final subscribed = vm.externalStoreSources;
    final subscribedIds = {for (final s in subscribed) s.id: s};

    return PoolDeckSheetScaffold(
      title: isZh ? '商店源管理（x-casaos 社区生态）' : 'Manage External App Stores',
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
              isZh
                  ? '100% 本地优先：默认不启用任何第三方商店源、绝不静默联网。按需订阅后仅下载单个 ZIP 包并缓存在本机，后续搜索 0ms 离线响应。'
                  : '100% Local-First: Zero third-party stores enabled by default and zero silent background network calls. Subscribing fetches one ZIP archive cached locally for 0ms offline browsing.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('ext_store_mirror_input'),
            controller: _mirrorCtrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: isZh ? '可选：国内镜像加速前缀（对下方订阅生效）' : 'Optional Mirror Prefix (applied to ZIP URL)',
              hintText: 'https://gh-proxy.com/',
              helperText: isZh
                  ? '示例格式：https://gh-proxy.com/ 或自建加速前缀（必须以 https:// 开头并以 / 结尾，会自动拼接在 GitHub ZIP 地址前）。'
                  : 'Example: https://gh-proxy.com/ (must start with https:// and end with /; prepended to GitHub ZIP URLs).',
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
              isZh
                  ? '提示：上述前缀仅加速拉取商店 ZIP 清单；若安装应用时 Docker 镜像拉取缓慢或超时，请在 TrueNAS 主机或路由器网络环境配置 Docker 镜像加速/代理。'
                  : 'Tip: The mirror prefix speeds up store ZIP downloads only. If Docker image pulls time out during install, configure a proxy or registry mirror on your TrueNAS host/router.',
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
            isZh ? '一键推荐社区源（按需启用）' : 'Community Presets (Opt-In)',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final preset in ExternalAppStoreService.builtInPresets)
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
                          ? (isZh
                              ? '已订阅 · 缓存 ${existing.appCount} 款应用'
                              : 'Subscribed · ${existing.appCount} cached apps')
                          : (isZh ? preset.descriptionZh : preset.descriptionEn),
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
                                    tooltip: isZh ? '刷新同步' : 'Refresh',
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
                                    tooltip: isZh ? '移除商店源' : 'Remove store',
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
                                child: Text(isZh ? '订阅' : 'Add'),
                              ),
                  ),
                );
              },
            ),
          if (subscribed.any((s) =>
              !ExternalAppStoreService.builtInPresets.any((p) => p.id == s.id))) ...[
            const SizedBox(height: 10),
            Text(
              isZh ? '已添加的自定义商店源' : 'Subscribed Custom Stores',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            for (final s in subscribed.where((s) =>
                !ExternalAppStoreService.builtInPresets.any((p) => p.id == s.id)))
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
            isZh ? '添加自定义 x-casaos ZIP 商店源' : 'Add Custom x-casaos ZIP Store',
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
              labelText: isZh ? '商店源名称' : 'Store Name',
              hintText: isZh ? '例如：我的社区源' : 'e.g. My Community Store',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('ext_store_url_input'),
            controller: _urlCtrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: isZh ? '商店 ZIP 链接 (HTTPS)' : 'Store ZIP URL (HTTPS)',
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
              label: Text(isZh ? '添加并同步' : 'Add & Sync'),
            ),
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '完成' : 'Done'),
        ),
      ],
    );
  }
}
