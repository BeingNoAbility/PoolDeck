import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

part 'space_file_browser_operations.dart';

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
  State<SpaceFileBrowserSheet> createState() => _SpaceFileBrowserSheetState();
}

class _SpaceFileBrowserSheetState extends State<SpaceFileBrowserSheet> {
  void _rebuild(VoidCallback fn) => setState(fn);

  static const int _maxImagePreviewBytes = 15 * 1024 * 1024; // 15 MB
  static const int _maxTextPreviewBytes = 2 * 1024 * 1024; // 2 MB
  static const int _maxUploadBytes = 50 * 1024 * 1024; // 50 MB

  late String _rootPath;
  late String _currentPath;
  List<FileEntryDto> _entries = const [];
  bool _loading = true;
  bool _busyTransfer = false;
  String? _busyMessage;
  String? _error;
  final _filterCtrl = TextEditingController();
  bool _useTrueSearch = false;
  bool _searchingIndex = false;
  List<TrueSearchHitDto> _trueSearchHits = const [];
  String? _trueSearchError;
  Timer? _trueSearchDebounce;

  @override
  void initState() {
    super.initState();
    _rootPath = SharedSpaceViewItem.normalizePath(
      widget.initialRootPath ?? widget.space.dataset.mountpoint,
    );
    _currentPath = _rootPath;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadDir(_currentPath));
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
        path: _currentPath,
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
        _trueSearchError = e.toString();
        _searchingIndex = false;
      });
    }
  }

  Future<void> _loadDir(String targetPath) async {
    // Enforce strict directory boundary with trailing slash so `/mnt/tank/photo2`
    // can never bypass a root guard for `/mnt/tank/photo`.
    if (targetPath != _rootPath && !targetPath.startsWith('$_rootPath/')) {
      return;
    }
    setState(() {
      _currentPath = targetPath;
      _loading = true;
      _error = null;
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
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  static bool _isPreviewableImage(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  static bool _isPreviewableText(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.txt') ||
        lower.endsWith('.md') ||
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
      (label: rootLabel, path: _rootPath),
    ];
    if (_currentPath.length > _rootPath.length &&
        _currentPath.startsWith('$_rootPath/')) {
      final rel = _currentPath.substring(_rootPath.length + 1);
      var acc = _rootPath;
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
    if (_isPreviewableImage(lower) ||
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
    if (_isPreviewableText(lower) ||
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

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final sharingVm = Provider.of<SharingAndPoolViewModel?>(context);
    final supportsTrueSearch = sharingVm?.supportsTrueSearch ?? false;
    final tsStatus = sharingVm?.trueSearchStatus;
    final dsIndexStatus = tsStatus?.statusForPath(_currentPath);
    final canWrite = vm.canWriteToSpaceFiles(widget.space);
    final rootLabel = widget.titleOverride ??
        widget.smbShareNameOverride ??
        widget.space.smbShare?.name ??
        widget.space.dataset.name.split('/').last;
    final crumbs = _buildBreadcrumbs(rootLabel);
    final query = _filterCtrl.text.trim().toLowerCase();
    final activeTrueSearch = supportsTrueSearch && _useTrueSearch;
    final filtered = activeTrueSearch
        ? _trueSearchHits
            .map((h) => h.toFileEntry())
            .toList(growable: false)
        : (query.isEmpty
            ? _entries
            : _entries
                .where((e) => e.name.toLowerCase().contains(query))
                .toList(growable: false));
    final canGoUp = _currentPath != _rootPath;
    final installedFb = (vm.snapshot?.installedApps ?? const <InstalledAppDto>[])
        .where((a) => a.name.toLowerCase().contains('filebrowser'))
        .firstOrNull;
    final fbUrl = installedFb != null
        ? vm.effectivePortalUrlFor(installedFb)
        : null;
    final smbShareName = widget.smbShareNameOverride ?? widget.space.smbShare?.name;

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).fbrBrowseFiles((rootLabel).toString()),
      subtitle: _currentPath,
      icon: Icons.folder_open_rounded,
      actions: [
        if (canWrite) ...[
          OutlinedButton.icon(
            key: const Key('file_browser_mkdir_btn'),
            onPressed: (_loading || _busyTransfer) ? null : _createSubfolder,
            icon: const Icon(Icons.create_new_folder_outlined, size: 16),
            label: Text(AppLocalizations.of(context).fbrNewFolder),
          ),
          FilledButton.tonalIcon(
            key: const Key('file_browser_upload_btn'),
            onPressed: (_loading || _busyTransfer) ? null : _uploadFile,
            icon: const Icon(Icons.upload_file_rounded, size: 16),
            label: Text(AppLocalizations.of(context).fbrUpload8bdf),
          ),
        ],
        OutlinedButton.icon(
          onPressed: (_loading || _busyTransfer) ? null : () => _loadDir(_currentPath),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(AppLocalizations.of(context).actRefresh),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).uiClose),
        ),
      ],
      bodySlivers: [
        SliverToBoxAdapter(
          child: Column(
            key: const Key('space_file_browser_sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Container(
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
                      canWrite
                          ? Icons.folder_copy_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                      color: colors.guardrail,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        canWrite
                            ? (AppLocalizations.of(context).fbrQuickViewerUploaderPreviewDownload)
                            : (AppLocalizations.of(context).fbrReadOnlySafeModeBrowse),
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
                          label: Text(
                            AppLocalizations.of(context).fbrOpenFilebrowser,
                            style: const TextStyle(fontSize: 11.5),
                          ),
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
                          label: Text(
                            AppLocalizations.of(context).fbrSmbMountGuide,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onPressed: () {
                            final card = vm.buildFamilyConnectionCard(
                              shareName: smbShareName,
                              isChinese: isZh,
                            );
                            if (card != null) {
                              FamilyConnectionCardDialog.show(
                                context,
                                card: card,
                              );
                            }
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (_busyTransfer) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(borderRadius: BorderRadius.circular(4)),
            if (_busyMessage != null) ...[
              const SizedBox(height: 4),
              Text(
                _busyMessage!,
                style: theme.textTheme.labelSmall,
              ),
            ],
          ],
          const SizedBox(height: 12),

          // Breadcrumbs bar
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (canGoUp) ...[
                  IconButton(
                    key: const Key('file_browser_up_btn'),
                    visualDensity: VisualDensity.compact,
                    tooltip: AppLocalizations.of(context).fbrUpOneLevel,
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    onPressed: () {
                      final parentIdx = _currentPath.lastIndexOf('/');
                      if (parentIdx > 0) {
                        final parent = _currentPath.substring(0, parentIdx);
                        if (parent == _rootPath ||
                            parent.startsWith('$_rootPath/')) {
                          _loadDir(parent);
                        }
                      }
                    },
                  ),
                  const SizedBox(width: 4),
                ],
                for (var i = 0; i < crumbs.length; i++) ...[
                  if (i > 0)
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ActionChip(
                    key: Key('file_browser_crumb_$i'),
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      crumbs[i].label,
                      style: TextStyle(
                        fontWeight: i == crumbs.length - 1
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    onPressed: i == crumbs.length - 1
                        ? null
                        : () => _loadDir(crumbs[i].path),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          if (supportsTrueSearch) ...[
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<bool>(
                    key: const Key('truesearch_mode_toggle'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(
                          AppLocalizations.of(context).fbrFolderFilter,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(
                          AppLocalizations.of(context).fbrTruesearchIndex,
                          overflow: TextOverflow.ellipsis,
                        ),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (dsIndexStatus.isReady
                              ? colors.healthy
                              : colors.attention)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      dsIndexStatus.isReady
                          ? (AppLocalizations.of(context).fbrIndexed((dsIndexStatus.entries ?? 0).toString()))
                          : dsIndexStatus.state,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: dsIndexStatus.isReady
                            ? colors.healthy
                            : colors.attention,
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
                activeTrueSearch
                    ? Icons.manage_search_rounded
                    : Icons.search_rounded,
                size: 18,
              ),
              suffixIcon: activeTrueSearch
                  ? IconButton(
                      key: const Key('truesearch_run_btn'),
                      tooltip: AppLocalizations.of(context).fbrSearchIndex,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      onPressed: () => _runTrueSearch(_filterCtrl.text),
                    )
                  : null,
              hintText: activeTrueSearch
                  ? (AppLocalizations.of(context).fbrSearchRecursivelyAcrossSubdirectoriesVia)
                  : (AppLocalizations.of(context).fbrFilterFilesInThisFolder),
            ),
          ),
          const SizedBox(height: 12),

          if (_loading || (activeTrueSearch && _searchingIndex))
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if ((activeTrueSearch ? _trueSearchError : _error) != null)
            Card(
              color: colors.criticalContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  (activeTrueSearch ? _trueSearchError : _error)!,
                  style: TextStyle(color: colors.critical),
                ),
              ),
            )
          else if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  activeTrueSearch && query.isEmpty
                      ? (AppLocalizations.of(context).fbrEnterAFilenameKeywordTo)
                      : query.isNotEmpty
                          ? (AppLocalizations.of(context).fbrNoMatchingFiles)
                          : (AppLocalizations.of(context).fbrThisFolderIsEmpty),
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
            (activeTrueSearch ? _trueSearchError : _error) == null &&
            filtered.isNotEmpty)
          SliverList.builder(
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final entry = filtered[index];
              return ListTile(
                key: Key('file_browser_entry_${entry.name}'),
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: SquircleIconBadge(
                  icon: _iconForEntry(entry),
                  color: entry.isDirectory
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                  size: 34,
                  iconSize: 18,
                ),
                title: Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: entry.isDirectory
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  [
                    if (activeTrueSearch &&
                        entry.path.startsWith('$_rootPath/'))
                      entry.path.substring(_rootPath.length + 1),
                    if (!entry.isDirectory)
                      PoolDeckFormatters.formatBytes(entry.sizeBytes)
                    else
                      (AppLocalizations.of(context).fbrFolder),
                    if (!entry.isDirectory &&
                        (_isPreviewableImage(entry.name) ||
                            _isPreviewableText(entry.name)))
                      (AppLocalizations.of(context).fbrTapToPreview),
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
                        tooltip: AppLocalizations.of(context).fbrDownloadFile,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        onPressed: _busyTransfer
                            ? null
                            : () => _downloadFile(entry),
                      ),
                onTap: entry.isDirectory
                    ? () {
                        _filterCtrl.clear();
                        _loadDir(entry.path);
                      }
                    : (_busyTransfer ? null : () => _previewFile(entry)),
              );
            },
          ),
      ],
    );
  }
}

