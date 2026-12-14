import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';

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

  Future<void> _previewFile(FileEntryDto entry) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final isImage = _isPreviewableImage(entry.name);
    final isText = _isPreviewableText(entry.name);
    if (!isImage && !isText) {
      await _downloadFile(entry);
      return;
    }
    final maxCap = isImage ? _maxImagePreviewBytes : _maxTextPreviewBytes;
    if (entry.sizeBytes > maxCap) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh
                ? '文件超过在线预览上限（${isImage ? '15 MB' : '2 MB'}），请直接点击下载按钮保存到本机查看。'
                : 'File exceeds inline preview limit (${isImage ? '15 MB' : '2 MB'}). Use Download instead.',
          ),
        ),
      );
      return;
    }

    final vm = context.read<DashboardViewModel>();
    setState(() {
      _busyTransfer = true;
      _busyMessage = isZh ? '正在安全加载预览：${entry.name}…' : 'Loading preview: ${entry.name}…';
    });
    try {
      final bytes = await vm.downloadSpaceFileBytes(
        remotePath: entry.path,
        filename: entry.name,
        rootBoundary: _rootPath,
        maxBytes: maxCap,
      );
      if (!mounted) return;
      setState(() {
        _busyTransfer = false;
        _busyMessage = null;
      });
      if (isImage) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            key: const Key('file_preview_image_dialog'),
            title: Text(entry.name, overflow: TextOverflow.ellipsis),
            content: SizedBox(
              width: 560,
              height: 420,
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 5.0,
                child: Center(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Text(
                      isZh ? '图片格式无法解码，请下载查看。' : 'Unable to decode image; download to view.',
                    ),
                  ),
                ),
              ),
            ),
            actions: [
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _saveBytesToLocal(entry.name, bytes);
                },
                icon: const Icon(Icons.download_rounded, size: 16),
                label: Text(isZh ? '保存到本机' : 'Save Locally'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(isZh ? '关闭' : 'Close'),
              ),
            ],
          ),
        );
      } else {
        final text = utf8.decode(bytes, allowMalformed: true);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            key: const Key('file_preview_text_dialog'),
            title: Text(entry.name, overflow: TextOverflow.ellipsis),
            content: SizedBox(
              width: 580,
              height: 400,
              child: SingleChildScrollView(
                child: SelectableText(
                  text,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: kPoolDeckMonoFontFallback,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text(isZh ? '已复制文本内容' : 'Copied text to clipboard'),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(isZh ? '复制' : 'Copy'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _saveBytesToLocal(entry.name, bytes);
                },
                icon: const Icon(Icons.download_rounded, size: 16),
                label: Text(isZh ? '保存到本机' : 'Save Locally'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(isZh ? '关闭' : 'Close'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyTransfer = false;
        _busyMessage = null;
        _error = e.toString();
      });
    }
  }

  Future<void> _downloadFile(FileEntryDto entry) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DashboardViewModel>();
    setState(() {
      _busyTransfer = true;
      _busyMessage = isZh ? '正在下载：${entry.name}…' : 'Downloading ${entry.name}…';
    });
    try {
      final bytes = await vm.downloadSpaceFileBytes(
        remotePath: entry.path,
        filename: entry.name,
        rootBoundary: _rootPath,
        maxBytes: _maxUploadBytes,
      );
      if (!mounted) return;
      setState(() {
        _busyTransfer = false;
        _busyMessage = null;
      });
      await _saveBytesToLocal(entry.name, bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyTransfer = false;
        _busyMessage = null;
        _error = e.toString();
      });
    }
  }

  Future<void> _saveBytesToLocal(String filename, Uint8List bytes) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    if (Platform.isAndroid) {
      try {
        final uri = await AndroidPlatformSecurityBridge.exportBytesWithSaf(
          filename: filename,
          mimeType: 'application/octet-stream',
          bytes: bytes,
        );
        if (!mounted) return;
        if (uri != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isZh ? '已保存「$filename」到你选择的目录' : 'Saved "$filename" cleanly.',
              ),
            ),
          );
        }
        return;
      } catch (e) {
        if (!mounted) return;
        setState(() => _error = e.toString());
        return;
      }
    }

    String? chosenPath;
    var usedNativePicker = !Platform.environment.containsKey('FLUTTER_TEST') &&
        !WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (usedNativePicker) {
      try {
        final location = await getSaveLocation(suggestedName: filename);
        if (location == null) return; // User cancelled native save dialog.
        chosenPath = location.path;
      } on MissingPluginException {
        usedNativePicker = false;
      } on UnimplementedError {
        usedNativePicker = false;
      }
    }
    if (!usedNativePicker) {
      if (!mounted) return;
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          Directory.systemTemp.path;
      final defaultPath = '$home/Downloads/$filename';
      chosenPath = await showDialog<String>(
        context: context,
        builder: (_) => _DesktopPathInputDialog(
          title: isZh ? '保存文件到本机' : 'Save File Locally',
          label: isZh ? '目标保存路径' : 'Destination Path',
          initialPath: defaultPath,
          confirmLabel: isZh ? '保存' : 'Save',
        ),
      );
    }
    if (chosenPath == null || chosenPath.trim().isEmpty || !mounted) return;
    try {
      final file = File(chosenPath.trim());
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh ? '已保存到 ${file.path}' : 'Saved to ${file.path}',
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _createSubfolder() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DashboardViewModel>();
    if (!vm.canWriteToSpaceFiles(widget.space)) return;

    final folderName = await showDialog<String>(
      context: context,
      builder: (_) => _MkdirDialog(isZh: isZh),
    );
    if (folderName == null || folderName.trim().isEmpty || !mounted) return;

    setState(() {
      _busyTransfer = true;
      _busyMessage = isZh ? '正在创建文件夹…' : 'Creating folder…';
      _error = null;
    });
    try {
      await vm.mkdirInSpace(
        parentPath: _currentPath,
        folderName: folderName.trim(),
        rootBoundary: _rootPath,
      );
      if (!mounted) return;
      setState(() {
        _busyTransfer = false;
        _busyMessage = null;
      });
      await _loadDir(_currentPath);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyTransfer = false;
        _busyMessage = null;
        _error = e.toString();
      });
    }
  }

  Future<void> _uploadFile() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DashboardViewModel>();
    if (!vm.canWriteToSpaceFiles(widget.space)) return;

    String? uploadName;
    Uint8List? uploadBytes;
    File? uploadFile;
    File? tempFileToCleanup;

    if (Platform.isAndroid) {
      try {
        final streamed = await AndroidPlatformSecurityBridge.pickFileToCacheWithSaf(
          maxBytes: _maxUploadBytes,
        );
        if (streamed == null || !mounted) return;
        uploadName = streamed.name;
        uploadFile = File(streamed.path);
        tempFileToCleanup = uploadFile;
      } on MissingPluginException {
        try {
          final picked = await AndroidPlatformSecurityBridge.pickFileBytesWithSaf(
            maxBytes: _maxUploadBytes,
          );
          if (picked == null || !mounted) return;
          uploadName = picked.name;
          uploadBytes = picked.bytes;
        } catch (e) {
          if (mounted) setState(() => _error = e.toString());
          return;
        }
      } catch (e) {
        if (mounted) setState(() => _error = e.toString());
        return;
      }
    } else {
      XFile? pickedXFile;
      var usedNativePicker = !Platform.environment.containsKey('FLUTTER_TEST') &&
          !WidgetsBinding.instance.runtimeType.toString().contains('Test');
      if (usedNativePicker) {
        try {
          pickedXFile = await openFile();
        } on MissingPluginException {
          usedNativePicker = false;
        } on UnimplementedError {
          usedNativePicker = false;
        }
      }

      if (usedNativePicker) {
        if (pickedXFile == null || !mounted) return;
        final len = await pickedXFile.length();
        if (!mounted) return;
        if (len > _maxUploadBytes) {
          setState(() {
            _error = isZh
                ? '所选文件超过 50 MB 轻量上传上限，大文件建议直接使用电脑 SMB 共享或 FileBrowser。'
                : 'File exceeds the 50 MB quick-upload limit. Use SMB share or FileBrowser for large files.';
          });
          return;
        }
        uploadName = pickedXFile.name.trim().isNotEmpty
            ? pickedXFile.name.trim()
            : 'upload.bin';
        if (pickedXFile.path.isNotEmpty && File(pickedXFile.path).existsSync()) {
          uploadFile = File(pickedXFile.path);
        } else {
          uploadBytes = await pickedXFile.readAsBytes();
        }
      } else {
        if (!mounted) return;
        final localPath = await showDialog<String>(
          context: context,
          builder: (_) => _DesktopPathInputDialog(
            title: isZh ? '上传文件到当前目录（≤ 50 MB）' : 'Upload File (<= 50 MB)',
            label: isZh ? '本机文件路径' : 'Local File Path',
            initialPath: '',
            hintText: isZh ? '例如：/home/user/photo.jpg' : '/path/to/file.txt',
            confirmLabel: isZh ? '开始上传' : 'Upload',
            inputKey: const Key('upload_local_path_input'),
            confirmKey: const Key('upload_confirm_btn'),
          ),
        );
        if (localPath == null || localPath.trim().isEmpty || !mounted) return;
        final file = File(localPath.trim());
        if (!await file.exists()) {
          setState(() {
            _error = isZh ? '找不到指定的本机文件。' : 'Local file not found.';
          });
          return;
        }
        final len = await file.length();
        if (len > _maxUploadBytes) {
          setState(() {
            _error = isZh
                ? '所选文件超过 50 MB 轻量上传上限，大文件建议直接使用电脑 SMB 共享或 FileBrowser。'
                : 'File exceeds the 50 MB quick-upload limit. Use SMB share or FileBrowser for large files.';
          });
          return;
        }
        uploadFile = file;
        uploadName = file.uri.pathSegments.where((s) => s.isNotEmpty).last;
      }
    }

    if (!mounted) {
      if (tempFileToCleanup != null) {
        try {
          if (tempFileToCleanup.existsSync()) tempFileToCleanup.deleteSync();
        } catch (_) {}
      }
      return;
    }
    setState(() {
      _busyTransfer = true;
      _busyMessage = isZh ? '正在上传：$uploadName…' : 'Uploading $uploadName…';
      _error = null;
    });
    try {
      if (uploadFile != null) {
        await vm.uploadFileStreamToSpace(
          parentPath: _currentPath,
          filename: uploadName,
          file: uploadFile,
          rootBoundary: _rootPath,
        );
      } else {
        await vm.uploadFileToSpace(
          parentPath: _currentPath,
          filename: uploadName,
          bytes: uploadBytes!,
          rootBoundary: _rootPath,
        );
      }
      if (!mounted) return;
      setState(() {
        _busyTransfer = false;
        _busyMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh ? '已上传「$uploadName」' : 'Uploaded "$uploadName"',
          ),
        ),
      );
      await _loadDir(_currentPath);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyTransfer = false;
        _busyMessage = null;
        _error = e.toString();
      });
    } finally {
      if (tempFileToCleanup != null) {
        try {
          if (tempFileToCleanup.existsSync()) tempFileToCleanup.deleteSync();
        } catch (_) {}
      }
    }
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
      title: isZh ? '浏览文件：$rootLabel' : 'Browse Files: $rootLabel',
      subtitle: _currentPath,
      icon: Icons.folder_open_rounded,
      actions: [
        if (canWrite) ...[
          OutlinedButton.icon(
            key: const Key('file_browser_mkdir_btn'),
            onPressed: (_loading || _busyTransfer) ? null : _createSubfolder,
            icon: const Icon(Icons.create_new_folder_outlined, size: 16),
            label: Text(isZh ? '新建文件夹' : 'New Folder'),
          ),
          FilledButton.tonalIcon(
            key: const Key('file_browser_upload_btn'),
            onPressed: (_loading || _busyTransfer) ? null : _uploadFile,
            icon: const Icon(Icons.upload_file_rounded, size: 16),
            label: Text(isZh ? '上传文件' : 'Upload'),
          ),
        ],
        OutlinedButton.icon(
          onPressed: (_loading || _busyTransfer) ? null : () => _loadDir(_currentPath),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(isZh ? '刷新' : 'Refresh'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '关闭' : 'Close'),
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
              color: colors.protectedContainer.withValues(alpha: 0.55),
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
                      color: colors.protected,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        canWrite
                            ? (isZh
                                ? '轻量文件速览与上传（看图/看文本/下载/新建目录/≤50MB 上传，不改原生 ACL）。说明：TrueNAS 官方接口刻意未提供远程改名与删除，批量删改或传大视频请使用下方一键 FileBrowser 或电脑 SMB 挂载。'
                                : 'Quick viewer & uploader (preview, download, new folder, <=50 MB upload without altering ACLs). Note: TrueNAS official API intentionally omits remote rename/delete — use FileBrowser or SMB mount below for bulk file management.')
                            : (isZh
                                ? '只读安全模式：支持浏览、在线看图/文本预览与下载保存，不修改任何文件或原生 ACL（TrueNAS 官方接口同样不暴露远程删除）。'
                                : 'Read-only safe mode: browse, preview images/text, and download without altering files or ACLs (TrueNAS official API also omits remote delete).'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.protected,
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
                            isZh ? '打开 FileBrowser（完整删改/大文件）' : 'Open FileBrowser',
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
                            isZh ? '查看 SMB 挂载卡片（传大视频/删改）' : 'SMB Mount Guide',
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
                    tooltip: isZh ? '返回上一级' : 'Up one level',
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
                          isZh ? '当前目录筛选' : 'Folder Filter',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(
                          isZh ? 'TrueSearch 全盘索引' : 'TrueSearch Index',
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
                          ? (isZh
                              ? '索引就绪 (${dsIndexStatus.entries ?? 0})'
                              : 'Indexed (${dsIndexStatus.entries ?? 0})')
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
                      tooltip: isZh ? '立即检索' : 'Search Index',
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      onPressed: () => _runTrueSearch(_filterCtrl.text),
                    )
                  : null,
              hintText: activeTrueSearch
                  ? (isZh
                      ? '输入关键词递归搜索此共享下所有子目录（TrueSearch）…'
                      : 'Search recursively across subdirectories via TrueSearch…')
                  : (isZh
                      ? '筛选当前目录下的文件或文件夹…'
                      : 'Filter files in this folder…'),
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
                      ? (isZh
                          ? '输入文件名关键词即可跨子目录秒级搜索'
                          : 'Enter a filename keyword to search across subdirectories')
                      : query.isNotEmpty
                          ? (isZh ? '没有匹配的文件' : 'No matching files')
                          : (isZh ? '此文件夹当前为空' : 'This folder is empty'),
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
                      (isZh ? '文件夹' : 'Folder'),
                    if (!entry.isDirectory &&
                        (_isPreviewableImage(entry.name) ||
                            _isPreviewableText(entry.name)))
                      (isZh ? '点击在线预览' : 'Tap to preview'),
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
                        tooltip: isZh ? '下载到本机' : 'Download file',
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

class _MkdirDialog extends StatefulWidget {
  const _MkdirDialog({required this.isZh});
  final bool isZh;

  @override
  State<_MkdirDialog> createState() => _MkdirDialogState();
}

class _MkdirDialogState extends State<_MkdirDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _ctrl.text.trim();
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains(r'\')) {
      setState(() {
        _error = widget.isZh
            ? '请输入合法的文件夹名称（不能包含 / 或 ..）'
            : 'Enter a valid folder name (no / or ..).';
      });
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isZh ? '新建文件夹' : 'New Folder'),
      content: SizedBox(
        width: 360,
        child: TextField(
          key: const Key('mkdir_name_input'),
          controller: _ctrl,
          autofocus: true,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: widget.isZh ? '文件夹名称' : 'Folder Name',
            errorText: _error,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('mkdir_confirm_btn'),
          onPressed: _submit,
          child: Text(widget.isZh ? '创建' : 'Create'),
        ),
      ],
    );
  }
}

class _DesktopPathInputDialog extends StatefulWidget {
  const _DesktopPathInputDialog({
    required this.title,
    required this.label,
    required this.initialPath,
    required this.confirmLabel,
    this.hintText,
    this.inputKey,
    this.confirmKey,
  });

  final String title;
  final String label;
  final String initialPath;
  final String confirmLabel;
  final String? hintText;
  final Key? inputKey;
  final Key? confirmKey;

  @override
  State<_DesktopPathInputDialog> createState() =>
      _DesktopPathInputDialogState();
}

class _DesktopPathInputDialogState extends State<_DesktopPathInputDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialPath);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: TextField(
          key: widget.inputKey,
          controller: _ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hintText,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: widget.confirmKey,
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
