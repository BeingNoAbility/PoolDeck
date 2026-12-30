import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_horizontal_scroller.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'space_file_browser_operations.dart';


/// Shared Space File Browser backed 100% by official TrueNAS APIs:
/// - Browse (`filesystem.listdir`)
/// - Online image preview (`InteractiveViewer`, <=15 MB) & UTF-8 text preview (<=2 MB)
/// - Single-file download (`core.download('filesystem.get')` + TOFU HTTPS -> SAF / Desktop path)
/// - Full-Admin non-read-only-dataset upload (`POST /_upload` `filesystem.put`, <=50 MB)
///   and directory creation (`filesystem.mkdir` with `raise_chmod_error: false`)
class SpaceFileBrowserSheet extends StatefulWidget {
  const SpaceFileBrowserSheet({
    super.key,
    required this.space,
    this.initialRootPath,
    this.titleOverride,
    this.smbShareNameOverride,
  });

  final DatasetSpaceSummary space;
  final String? initialRootPath;
  final String? titleOverride;
  final String? smbShareNameOverride;

  static Future<void> show(
    BuildContext context, {
    required DatasetSpaceSummary space,
    String? initialRootPath,
    String? titleOverride,
    String? smbShareNameOverride,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 680,
      builder: (_) => SpaceFileBrowserSheet(
        space: space,
        initialRootPath: initialRootPath,
        titleOverride: titleOverride,
        smbShareNameOverride: smbShareNameOverride,
      ),
    );
  }

  @override
  State<SpaceFileBrowserSheet> createState() => SpaceFileBrowserSheetState();
}

class SpaceFileBrowserSheetState extends State<SpaceFileBrowserSheet> {
  void rebuild(VoidCallback fn) => setState(fn);

  /// Clears focus immediately and on the post-frame route restoration tick
  /// after any child dialog closes so mobile keyboards never crush the file
  /// list and desktop Escape continues dismissing the parent drawer.
  void clearFocusAfterDialog() {
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
    });
  }

  static const int maxImagePreviewBytes = 15 * 1024 * 1024; // 15 MB
  static const int maxTextPreviewBytes = 2 * 1024 * 1024; // 2 MB
  static const int maxUploadBytes = 50 * 1024 * 1024; // 50 MB

  late String rootPath;
  late String currentPath;
  List<FileEntryDto> _entries = const [];
  bool _loading = true;
  bool busyTransfer = false;
  String? busyMessage;
  String? error;
  final _filterCtrl = TextEditingController();
  bool _useTrueSearch = false;
  bool _searchingIndex = false;
  List<TrueSearchHitDto> _trueSearchHits = const [];
  String? _trueSearchError;
  Timer? _trueSearchDebounce;

  @override
  void initState() {
    super.initState();
    rootPath = SharedSpaceViewItem.normalizePath(
      widget.initialRootPath ?? widget.space.dataset.mountpoint,
    );
    currentPath = rootPath;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(loadDir(currentPath));
      final sharingVm =
          Provider.of<SharingAndPoolViewModel?>(context, listen: false);
      if (sharingVm != null && sharingVm.supportsTrueSearch) {
        unawaited(sharingVm.loadTrueSearchStatus());
      }
    });
  }

  @override
  void dispose() {
    _trueSearchDebounce?.cancel();
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _runTrueSearch(String rawQuery) async {
    final sharingVm =
        Provider.of<SharingAndPoolViewModel?>(context, listen: false);
    if (sharingVm == null || !sharingVm.supportsTrueSearch) return;
    final q = rawQuery.trim();
    if (q.isEmpty) {
      if (mounted) {
        setState(() {
          _trueSearchHits = const [];
          _trueSearchError = null;
          _searchingIndex = false;
        });
      }
      return;
    }
    setState(() {
      _searchingIndex = true;
      _trueSearchError = null;
    });
    try {
      final hits = await sharingVm.queryTrueSearch(
        path: currentPath,
        query: q,
        recursive: true,
      );
      if (!mounted) return;
      setState(() {
        _trueSearchHits = hits;
        _searchingIndex = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _trueSearchError = AppLocalizations.of(context).formatUserError(e);
        _searchingIndex = false;
      });
    }
  }

  Future<void> loadDir(String targetPath) async {
    // Enforce strict directory boundary with trailing slash so `/mnt/tank/photo2`
    // can never bypass a root guard for `/mnt/tank/photo`.
    if (targetPath != rootPath && !targetPath.startsWith('$rootPath/')) {
      return;
    }
    setState(() {
      currentPath = targetPath;
      _loading = true;
      error = null;
    });
    try {
      final vm = context.read<DashboardViewModel>();
      final items = await vm.listDirectory(targetPath);
      if (mounted) {
        setState(() {
          _entries = items;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = AppLocalizations.of(context).formatUserError(e);
          _loading = false;
        });
      }
    }
  }

  static bool isPreviewableImage(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  static bool isPreviewableText(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.txt') ||
        lower.endsWith('.md') ||
        lower.endsWith('.markdown') ||
        lower.endsWith('.json') ||
        lower.endsWith('.yml') ||
        lower.endsWith('.yaml') ||
        lower.endsWith('.log') ||
        lower.endsWith('.conf') ||
        lower.endsWith('.ini') ||
        lower.endsWith('.csv');
  }

  List<({String label, String path})> _buildBreadcrumbs(String rootLabel) {
    final crumbs = <({String label, String path})>[
      (label: rootLabel, path: rootPath),
    ];
    if (currentPath.length > rootPath.length &&
        currentPath.startsWith('$rootPath/')) {
      final rel = currentPath.substring(rootPath.length + 1);
      var acc = rootPath;
      for (final seg in rel.split('/').where((s) => s.isNotEmpty)) {
        acc = '$acc/$seg';
        crumbs.add((label: seg, path: acc));
      }
    }
    return crumbs;
  }

  IconData _iconForEntry(FileEntryDto e) {
    if (e.isDirectory) return Icons.folder_rounded;
    final lower = e.name.toLowerCase();
    if (isPreviewableImage(lower) ||
        lower.endsWith('.heic') ||
        lower.endsWith('.raw') ||
        lower.endsWith('.dng')) {
      return Icons.image_outlined;
    }
    if (lower.endsWith('.mp4') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.webm')) {
      return Icons.movie_outlined;
    }
    if (lower.endsWith('.mp3') ||
        lower.endsWith('.flac') ||
        lower.endsWith('.wav') ||
        lower.endsWith('.m4a')) {
      return Icons.audiotrack_outlined;
    }
    if (isPreviewableText(lower) ||
        lower.endsWith('.pdf') ||
        lower.endsWith('.doc') ||
        lower.endsWith('.docx')) {
      return Icons.description_outlined;
    }
    if (lower.endsWith('.zip') ||
        lower.endsWith('.tar') ||
        lower.endsWith('.gz') ||
        lower.endsWith('.7z')) {
      return Icons.folder_zip_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }

  String _fmtTime(DateTime? dt) {
    if (dt == null) return '';
    final l = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  Widget _buildModeBanner(
    BuildContext context,
    DashboardViewModel vm, {
    required bool canWrite,
    required String? fbUrl,
    required String? smbShareName,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.guardrailContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                canWrite ? Icons.folder_copy_outlined : Icons.visibility_outlined,
                size: 16,
                color: colors.guardrail,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  canWrite
                      ? l10n.fbrQuickViewerUploaderPreviewDownload
                      : l10n.fbrReadOnlySafeModeBrowse,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.guardrail,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (fbUrl != null || smbShareName != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (fbUrl != null)
                  ActionChip(
                    key: const Key('file_browser_open_fb_bridge'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.open_in_new_rounded, size: 14),
                    label: Text(l10n.fbrOpenFilebrowser, style: const TextStyle(fontSize: 11.5)),
                    onPressed: () {
                      final uri = Uri.tryParse(fbUrl);
                      if (uri != null) vm.openNativeWebUi(uri);
                    },
                  ),
                if (smbShareName != null)
                  ActionChip(
                    key: const Key('file_browser_smb_card_bridge'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.devices_rounded, size: 14),
                    label: Text(l10n.fbrSmbMountGuide, style: const TextStyle(fontSize: 11.5)),
                    onPressed: () async {
                      final card =
                          vm.buildFamilyConnectionCard(shareName: smbShareName);
                      if (card != null) {
                        FocusManager.instance.primaryFocus?.unfocus();
                        await FamilyConnectionCardDialog.show(
                          context,
                          card: card,
                        );
                        clearFocusAfterDialog();
                      }
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBreadcrumbsBar(
    BuildContext context,
    List<({String label, String path})> crumbs,
    bool canGoUp,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return PoolDeckHorizontalScroller(
      autoScrollToEnd: true,
      autoScrollTrigger: currentPath,
      enableMouseWheelScroll: false,
      child: Row(
        children: [
          if (canGoUp) ...[
            IconButton(
              key: const Key('file_browser_up_btn'),
              visualDensity: VisualDensity.compact,
              tooltip: l10n.fbrUpOneLevel,
              icon: const Icon(Icons.arrow_upward_rounded, size: 18),
              onPressed: () {
                final parentIdx = currentPath.lastIndexOf('/');
                if (parentIdx > 0) {
                  final parent = currentPath.substring(0, parentIdx);
                  if (parent == rootPath || parent.startsWith('$rootPath/')) {
                    loadDir(parent);
                  }
                }
              },
            ),
            const SizedBox(width: 4),
          ],
          for (var i = 0; i < crumbs.length; i++) ...[
            if (i > 0)
              Icon(Icons.chevron_right_rounded, size: 16, color: theme.colorScheme.onSurfaceVariant),
            ActionChip(
              key: Key('file_browser_crumb_$i'),
              visualDensity: VisualDensity.compact,
              label: Text(
                crumbs[i].label,
                style: TextStyle(fontWeight: i == crumbs.length - 1 ? FontWeight.w700 : FontWeight.w500),
              ),
              onPressed: i == crumbs.length - 1 ? null : () => loadDir(crumbs[i].path),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchControls(
    BuildContext context, {
    required SharingAndPoolViewModel? sharingVm,
    required bool supportsTrueSearch,
    required bool activeTrueSearch,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final dsIndexStatus = sharingVm?.trueSearchStatus?.statusForPath(currentPath);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (supportsTrueSearch) ...[
          Row(
            children: [
              Expanded(
                child: SegmentedButton<bool>(
                  key: const Key('truesearch_mode_toggle'),
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(l10n.fbrFolderFilter, overflow: TextOverflow.ellipsis),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(l10n.fbrTruesearchIndex, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                  selected: {_useTrueSearch},
                  onSelectionChanged: (sel) {
                    final next = sel.first;
                    setState(() {
                      _useTrueSearch = next;
                      _trueSearchError = null;
                    });
                    if (next && _filterCtrl.text.trim().isNotEmpty) {
                      unawaited(_runTrueSearch(_filterCtrl.text));
                    }
                  },
                ),
              ),
              if (dsIndexStatus != null) ...[
                const SizedBox(width: 8),
                Container(
                  key: const Key('truesearch_status_pill'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: (dsIndexStatus.isReady ? colors.healthy : colors.attention)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    dsIndexStatus.isReady
                        ? l10n.fbrIndexed('${dsIndexStatus.entries ?? 0}')
                        : dsIndexStatus.state,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: dsIndexStatus.isReady ? colors.healthy : colors.attention,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
        ],
        TextField(
          key: const Key('file_browser_filter_input'),
          controller: _filterCtrl,
          onChanged: (val) {
            setState(() {});
            if (activeTrueSearch) {
              _trueSearchDebounce?.cancel();
              _trueSearchDebounce = Timer(
                const Duration(milliseconds: 220),
                () => unawaited(_runTrueSearch(val)),
              );
            }
          },
          onSubmitted: activeTrueSearch ? _runTrueSearch : null,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: Icon(
              activeTrueSearch ? Icons.manage_search_rounded : Icons.search_rounded,
              size: 18,
            ),
            suffixIcon: activeTrueSearch
                ? IconButton(
                    key: const Key('truesearch_run_btn'),
                    tooltip: l10n.fbrSearchIndex,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    onPressed: () => _runTrueSearch(_filterCtrl.text),
                  )
                : null,
            hintText: activeTrueSearch
                ? l10n.fbrSearchRecursivelyAcrossSubdirectoriesVia
                : l10n.fbrFilterFilesInThisFolder,
          ),
        ),
      ],
    );
  }

  Widget _buildEntryTile(
    BuildContext context,
    FileEntryDto entry, {
    required bool activeTrueSearch,
  }) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return ListTile(
      key: Key('file_browser_entry_${entry.name}'),
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: SquircleIconBadge(
        icon: _iconForEntry(entry),
        color: entry.isDirectory ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
        size: 34,
        iconSize: 18,
      ),
      title: Text(
        entry.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: entry.isDirectory ? FontWeight.w700 : FontWeight.w500),
      ),
      subtitle: Text(
        [
          if (activeTrueSearch && entry.path.startsWith('$rootPath/'))
            entry.path.substring(rootPath.length + 1),
          if (!entry.isDirectory)
            PoolDeckFormatters.formatBytes(entry.sizeBytes)
          else
            l10n.fbrFolder,
          if (!entry.isDirectory &&
              (isPreviewableImage(entry.name) || isPreviewableText(entry.name)))
            l10n.fbrTapToPreview,
          if (entry.mtime != null) _fmtTime(entry.mtime),
        ].join('  •  '),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      trailing: entry.isDirectory
          ? const Icon(Icons.chevron_right_rounded, size: 18)
          : IconButton(
              key: Key('file_download_btn_${entry.name}'),
              tooltip: l10n.fbrDownloadFile,
              icon: const Icon(Icons.download_rounded, size: 18),
              onPressed: busyTransfer ? null : () => downloadFile(entry),
            ),
      onTap: entry.isDirectory
          ? () {
              _filterCtrl.clear();
              loadDir(entry.path);
            }
          : (busyTransfer ? null : () => previewFile(entry)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final sharingVm = Provider.of<SharingAndPoolViewModel?>(context);
    final supportsTrueSearch = sharingVm?.supportsTrueSearch ?? false;
    final policy = SessionAccessPolicy.of(context);
    final notGuardrailRo = !widget.space.guardrail.isReadOnly;
    final canMkdir =
        notGuardrailRo && policy.canWrite(const ['filesystem.mkdir']);
    final canUpload =
        notGuardrailRo && policy.canWrite(const ['filesystem.put']);
    final canWrite = canMkdir || canUpload;
    final rootLabel = widget.titleOverride ??
        widget.smbShareNameOverride ??
        widget.space.smbShare?.name ??
        widget.space.dataset.name.split('/').last;
    final crumbs = _buildBreadcrumbs(rootLabel);
    final query = _filterCtrl.text.trim().toLowerCase();
    final activeTrueSearch = supportsTrueSearch && _useTrueSearch;
    final filtered = activeTrueSearch
        ? _trueSearchHits.map((h) => h.toFileEntry()).toList(growable: false)
        : (query.isEmpty
            ? _entries
            : _entries.where((e) => e.name.toLowerCase().contains(query)).toList(growable: false));
    final installedFb = (vm.snapshot?.installedApps ?? const <InstalledAppDto>[])
        .where((a) => a.name.toLowerCase().contains('filebrowser'))
        .firstOrNull;
    final fbUrl = installedFb != null ? vm.effectivePortalUrlFor(installedFb) : null;
    final smbShareName = widget.smbShareNameOverride ?? widget.space.smbShare?.name;
    final activeError = activeTrueSearch ? _trueSearchError : error;

    return PoolDeckSheetScaffold(
      title: l10n.fbrBrowseFiles(rootLabel),
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods: const ['filesystem.mkdir', 'filesystem.put'],
      subtitle: currentPath,
      icon: Icons.folder_open_rounded,
      actions: [
        if (canMkdir)
          OutlinedButton.icon(
            key: const Key('file_browser_mkdir_btn'),
            onPressed: (_loading || busyTransfer) ? null : createSubfolder,
            icon: const Icon(Icons.create_new_folder_outlined, size: 16),
            label: Text(l10n.fbrNewFolder),
          ),
        if (canUpload)
          FilledButton.tonalIcon(
            key: const Key('file_browser_upload_btn'),
            onPressed: (_loading || busyTransfer) ? null : uploadFile,
            icon: const Icon(Icons.upload_file_rounded, size: 16),
            label: Text(l10n.fbrUploadFileAction),
          ),
        OutlinedButton.icon(
          onPressed: (_loading || busyTransfer) ? null : () => loadDir(currentPath),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(l10n.actRefresh),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.uiClose),
        ),
      ],
      bodySlivers: [
        SliverToBoxAdapter(
          child: Column(
            key: const Key('space_file_browser_sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildModeBanner(
                context,
                vm,
                canWrite: canWrite,
                fbUrl: fbUrl,
                smbShareName: smbShareName,
              ),
              if (busyTransfer) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(borderRadius: BorderRadius.circular(4)),
                if (busyMessage != null) ...[
                  const SizedBox(height: 4),
                  Text(busyMessage!, style: theme.textTheme.labelSmall),
                ],
              ],
              const SizedBox(height: 12),
              _buildBreadcrumbsBar(context, crumbs, currentPath != rootPath),
              const SizedBox(height: 10),
              _buildSearchControls(
                context,
                sharingVm: sharingVm,
                supportsTrueSearch: supportsTrueSearch,
                activeTrueSearch: activeTrueSearch,
              ),
              const SizedBox(height: 12),
              if (_loading || (activeTrueSearch && _searchingIndex))
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (activeError != null)
                Card(
                  color: colors.criticalContainer.withValues(alpha: 0.45),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(activeError, style: TextStyle(color: colors.critical)),
                  ),
                )
              else if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      activeTrueSearch && query.isEmpty
                          ? l10n.fbrEnterAFilenameKeywordTo
                          : query.isNotEmpty
                              ? l10n.fbrNoMatchingFiles
                              : l10n.fbrThisFolderIsEmpty,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (!_loading &&
            !(activeTrueSearch && _searchingIndex) &&
            activeError == null &&
            filtered.isNotEmpty)
          SliverList.builder(
            itemCount: filtered.length,
            itemBuilder: (context, index) => _buildEntryTile(
              context,
              filtered[index],
              activeTrueSearch: activeTrueSearch,
            ),
          ),
      ],
    );
  }
}

