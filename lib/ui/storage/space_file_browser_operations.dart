import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_markdown_view.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';

extension SpaceFileBrowserOperationsExtension on SpaceFileBrowserSheetState {
  Future<void> previewFile(FileEntryDto entry) async {
    final isImage = SpaceFileBrowserSheetState.isPreviewableImage(entry.name);
    final isText = SpaceFileBrowserSheetState.isPreviewableText(entry.name);
    if (!isImage && !isText) {
      await downloadFile(entry);
      return;
    }
    final maxCap = isImage
        ? SpaceFileBrowserSheetState.maxImagePreviewBytes
        : SpaceFileBrowserSheetState.maxTextPreviewBytes;
    if (entry.sizeBytes > maxCap) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).fbrFileExceedsInlinePreviewLimit(
              isImage ? '15 MB' : '2 MB',
            ),
          ),
        ),
      );
      return;
    }

    final vm = context.read<DashboardViewModel>();
    rebuild(() {
      busyTransfer = true;
      busyMessage = AppLocalizations.of(context).fbrLoadingPreview(entry.name);
    });
    try {
      final bytes = await vm.downloadSpaceFileBytes(
        remotePath: entry.path,
        filename: entry.name,
        rootBoundary: rootPath,
        maxBytes: maxCap,
      );
      if (!mounted) return;
      rebuild(() {
        busyTransfer = false;
        busyMessage = null;
      });
      FocusManager.instance.primaryFocus?.unfocus();
      if (isImage) {
        await _showImagePreviewDialog(entry, bytes);
      } else {
        await _showTextPreviewDialog(
          entry,
          bytes,
          onOpenUrl: vm.openExternalUrl,
        );
      }
      clearFocusAfterDialog();
    } catch (e) {
      if (!mounted) return;
      rebuild(() {
        busyTransfer = false;
        busyMessage = null;
        error = AppLocalizations.of(context).formatUserError(e);
      });
    }
  }

  Future<void> _showImagePreviewDialog(FileEntryDto entry, Uint8List bytes) {
    return showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final l10n = AppLocalizations.of(dialogCtx);
        final size = MediaQuery.sizeOf(dialogCtx);
        return AlertDialog(
          key: const Key('file_preview_image_dialog'),
          title: Text(entry.name, overflow: TextOverflow.ellipsis),
          content: SizedBox(
            width: (size.width - 72).clamp(240.0, 560.0),
            height: (size.height * 0.55).clamp(200.0, 420.0),
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 5.0,
              child: Center(
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Text(l10n.fbrUnableToDecodeImageDownload),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(l10n.uiClose),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                _saveBytesToLocal(entry.name, bytes);
              },
              icon: const Icon(Icons.download_rounded, size: 16),
              label: Text(l10n.fbrSaveLocally),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showTextPreviewDialog(
    FileEntryDto entry,
    Uint8List bytes, {
    required Future<bool> Function(Uri uri) onOpenUrl,
  }) {
    final text = utf8.decode(bytes, allowMalformed: true);
    return showDialog<void>(
      context: context,
      builder: (_) => _TextFilePreviewDialog(
        entry: entry,
        text: text,
        onSaveLocally: () => _saveBytesToLocal(entry.name, bytes),
        onOpenUrl: onOpenUrl,
      ),
    );
  }

  Future<void> downloadFile(FileEntryDto entry) async {
    final vm = context.read<DashboardViewModel>();
    rebuild(() {
      busyTransfer = true;
      busyMessage = AppLocalizations.of(context).fbrDownloading((entry.name).toString());
    });
    try {
      final bytes = await vm.downloadSpaceFileBytes(
        remotePath: entry.path,
        filename: entry.name,
        rootBoundary: rootPath,
        maxBytes: SpaceFileBrowserSheetState.maxUploadBytes,
      );
      if (!mounted) return;
      rebuild(() {
        busyTransfer = false;
        busyMessage = null;
      });
      await _saveBytesToLocal(entry.name, bytes);
    } catch (e) {
      if (!mounted) return;
      rebuild(() {
        busyTransfer = false;
        busyMessage = null;
        error = AppLocalizations.of(context).formatUserError(e);
      });
    }
  }

  Future<void> _saveBytesToLocal(String filename, Uint8List bytes) async {
    if (Platform.isAndroid) {
      try {
        final uri = await context
            .read<DashboardViewModel>()
            .exportBytesWithAndroidSaf(
          filename: filename,
          mimeType: 'application/octet-stream',
          bytes: bytes,
        );
        if (!mounted) return;
        if (uri != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppLocalizations.of(context).fbrSavedCleanly((filename).toString()),
              ),
            ),
          );
        }
        return;
      } catch (e) {
        if (!mounted) return;
        rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
        return;
      }
    }

    final savePick = await context
        .read<DashboardViewModel>()
        .pickSaveFileLocation(suggestedName: filename);
    String? chosenPath = savePick.path;
    if (savePick.usedNative) {
      if (chosenPath == null) return; // User cancelled native save dialog.
    } else {
      if (!mounted) return;
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          Directory.systemTemp.path;
      final defaultPath = '$home/Downloads/$filename';
      FocusManager.instance.primaryFocus?.unfocus();
      chosenPath = await showDialog<String>(
        context: context,
        builder: (dialogCtx) {
          final l10n = AppLocalizations.of(dialogCtx);
          return _DesktopPathInputDialog(
            title: l10n.fbrSaveFileLocally,
            label: l10n.fbrDestinationPath,
            initialPath: defaultPath,
            confirmLabel: l10n.fbrSave,
          );
        },
      );
      clearFocusAfterDialog();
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
            AppLocalizations.of(context).fbrSavedTo((file.path).toString()),
          ),
        ),
      );
    } catch (e) {
      if (mounted) rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
    }
  }

  Future<void> createSubfolder() async {
    final vm = context.read<DashboardViewModel>();
    if (widget.space.guardrail.isReadOnly ||
        !SessionAccessPolicy.of(context, listen: false)
            .canWrite(const ['filesystem.mkdir'])) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    final folderName = await showDialog<String>(
      context: context,
      builder: (_) => _MkdirDialog(),
    );
    clearFocusAfterDialog();
    if (folderName == null || folderName.trim().isEmpty || !mounted) return;

    rebuild(() {
      busyTransfer = true;
      busyMessage = AppLocalizations.of(context).fbrCreatingFolder;
      error = null;
    });
    try {
      await vm.mkdirInSpace(
        parentPath: currentPath,
        folderName: folderName.trim(),
        rootBoundary: rootPath,
      );
      if (!mounted) return;
      rebuild(() {
        busyTransfer = false;
        busyMessage = null;
      });
      await loadDir(currentPath);
    } catch (e) {
      if (!mounted) return;
      rebuild(() {
        busyTransfer = false;
        busyMessage = null;
        error = AppLocalizations.of(context).formatUserError(e);
      });
    }
  }

  Future<({String name, Uint8List? bytes, File? file, File? tempToCleanup})?>
      _pickUploadSource(DashboardViewModel vm) async {
    if (Platform.isAndroid) {
      try {
        final streamed = await vm.pickFileToCacheWithAndroidSaf(
          maxBytes: SpaceFileBrowserSheetState.maxUploadBytes,
        );
        if (streamed == null || !mounted) return null;
        final cached = File(streamed.path);
        return (name: streamed.name, bytes: null, file: cached, tempToCleanup: cached);
      } on MissingPluginException {
        try {
          final picked = await vm.pickFileBytesWithAndroidSaf(
            maxBytes: SpaceFileBrowserSheetState.maxUploadBytes,
          );
          if (picked == null || !mounted) return null;
          return (name: picked.name, bytes: picked.bytes, file: null, tempToCleanup: null);
        } catch (e) {
          if (mounted) rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
          return null;
        }
      } catch (e) {
        if (mounted) rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
        return null;
      }
    }

    final openPick = await vm.pickOpenLocalFile();
    if (openPick.usedNative) {
      final pickedFile = openPick.file;
      if (pickedFile == null || !mounted) return null;
      if (pickedFile.length > SpaceFileBrowserSheetState.maxUploadBytes) {
        rebuild(() => error = AppLocalizations.of(context).fbrFileExceedsThe50Mb);
        return null;
      }
      final name = pickedFile.name.trim().isNotEmpty ? pickedFile.name.trim() : 'upload.bin';
      if (pickedFile.path.isNotEmpty && File(pickedFile.path).existsSync()) {
        return (name: name, bytes: null, file: File(pickedFile.path), tempToCleanup: null);
      }
      return (name: name, bytes: await pickedFile.readAsBytes(), file: null, tempToCleanup: null);
    }

    if (!mounted) return null;
    FocusManager.instance.primaryFocus?.unfocus();
    final localPath = await showDialog<String>(
      context: context,
      builder: (dialogCtx) {
        final l10n = AppLocalizations.of(dialogCtx);
        return _DesktopPathInputDialog(
          title: l10n.fbrUploadFile50Mb,
          label: l10n.fbrLocalFilePath,
          initialPath: '',
          hintText: l10n.fbrPathToFileTxt,
          confirmLabel: l10n.fbrUpload,
          inputKey: const Key('upload_local_path_input'),
          confirmKey: const Key('upload_confirm_btn'),
        );
      },
    );
    clearFocusAfterDialog();
    if (localPath == null || localPath.trim().isEmpty || !mounted) return null;
    final file = File(localPath.trim());
    if (!await file.exists()) {
      if (mounted) rebuild(() => error = AppLocalizations.of(context).fbrLocalFileNotFound);
      return null;
    }
    if (await file.length() > SpaceFileBrowserSheetState.maxUploadBytes) {
      if (mounted) rebuild(() => error = AppLocalizations.of(context).fbrFileExceedsThe50Mb);
      return null;
    }
    final name = file.uri.pathSegments.where((s) => s.isNotEmpty).last;
    return (name: name, bytes: null, file: file, tempToCleanup: null);
  }

  Future<void> uploadFile() async {
    final vm = context.read<DashboardViewModel>();
    if (widget.space.guardrail.isReadOnly ||
        !SessionAccessPolicy.of(context, listen: false)
            .canWrite(const ['filesystem.put'])) {
      return;
    }

    final picked = await _pickUploadSource(vm);
    if (picked == null) return;
    final tempFileToCleanup = picked.tempToCleanup;

    void cleanupTemp() {
      if (tempFileToCleanup != null) {
        try {
          if (tempFileToCleanup.existsSync()) tempFileToCleanup.deleteSync();
        } catch (_) {}
      }
    }

    if (!mounted) {
      cleanupTemp();
      return;
    }
    rebuild(() {
      busyTransfer = true;
      busyMessage = AppLocalizations.of(context).fbrUploading(picked.name);
      error = null;
    });
    try {
      if (picked.file != null) {
        await vm.uploadFileStreamToSpace(
          parentPath: currentPath,
          filename: picked.name,
          file: picked.file!,
          rootBoundary: rootPath,
        );
      } else {
        await vm.uploadFileToSpace(
          parentPath: currentPath,
          filename: picked.name,
          bytes: picked.bytes!,
          rootBoundary: rootPath,
        );
      }
      if (!mounted) return;
      rebuild(() {
        busyTransfer = false;
        busyMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).fbrUploaded(picked.name))),
      );
      await loadDir(currentPath);
    } catch (e) {
      if (!mounted) return;
      rebuild(() {
        busyTransfer = false;
        busyMessage = null;
        error = AppLocalizations.of(context).formatUserError(e);
      });
    } finally {
      cleanupTemp();
    }
  }

}

class _MkdirDialog extends StatefulWidget {
  const _MkdirDialog();

  @override
  State<_MkdirDialog> createState() => _MkdirDialogState();
}

class _MkdirDialogState extends State<_MkdirDialog> {
  final _ctrl = TextEditingController();
  String? error;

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
        error = AppLocalizations.of(context).fbrEnterAValidFolderName;
      });
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(AppLocalizations.of(context).fbrNewFolder),
      content: SizedBox(
        width: 360,
        child: TextField(
          key: const Key('mkdir_name_input'),
          controller: _ctrl,
          autofocus: true,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).fbrFolderName,
            errorText: error,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('mkdir_confirm_btn'),
          onPressed: _submit,
          child: Text(AppLocalizations.of(context).fbrCreate),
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
          child: Text(AppLocalizations.of(context).tofuCancel),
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

class _TextFilePreviewDialog extends StatefulWidget {
  const _TextFilePreviewDialog({
    required this.entry,
    required this.text,
    required this.onSaveLocally,
    required this.onOpenUrl,
  });

  final FileEntryDto entry;
  final String text;
  final VoidCallback onSaveLocally;
  final Future<bool> Function(Uri uri) onOpenUrl;

  @override
  State<_TextFilePreviewDialog> createState() => _TextFilePreviewDialogState();
}

class _TextFilePreviewDialogState extends State<_TextFilePreviewDialog> {
  final _scrollCtrl = ScrollController();

  bool get _isMarkdown {
    final lower = widget.entry.name.toLowerCase();
    return lower.endsWith('.md') || lower.endsWith('.markdown');
  }

  late bool _renderMarkdown = _isMarkdown;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final size = MediaQuery.sizeOf(context);

    return AlertDialog(
      key: const Key('file_preview_text_dialog'),
      scrollable: true,
      title: Text(widget.entry.name, overflow: TextOverflow.ellipsis),
      content: SizedBox(
        width: (size.width - 72).clamp(240.0, 580.0),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (size.height * 0.55).clamp(160.0, 400.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_isMarkdown) ...[
                SegmentedButton<bool>(
                  key: const Key('file_preview_md_mode_toggle'),
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: [
                    ButtonSegment<bool>(
                      value: true,
                      label: Text(
                        l10n.fbrMarkdownRendered,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment<bool>(
                      value: false,
                      label: Text(
                        l10n.fbrMarkdownSource,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  selected: {_renderMarkdown},
                  onSelectionChanged: (sel) {
                    setState(() => _renderMarkdown = sel.first);
                    if (_scrollCtrl.hasClients) {
                      _scrollCtrl.jumpTo(0);
                    }
                  },
                ),
                const SizedBox(height: 10),
              ],
              Flexible(
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  primary: false,
                  child: _renderMarkdown
                      ? PoolDeckMarkdownView(
                          key: const Key('file_preview_markdown_view'),
                          data: widget.text,
                          onOpenUrl: widget.onOpenUrl,
                        )
                      : SelectableText(
                          widget.text,
                          key: const Key('file_preview_raw_source_text'),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontFamilyFallback: kPoolDeckMonoFontFallback,
                            fontSize: 12.5,
                            height: 1.45,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: widget.text));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.fbrCopiedTextToClipboard)),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: Text(l10n.appWizCopy),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.uiClose),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            widget.onSaveLocally();
          },
          icon: const Icon(Icons.download_rounded, size: 16),
          label: Text(l10n.fbrSaveLocally),
        ),
      ],
    );
  }
}
