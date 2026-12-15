part of 'space_file_browser_sheet.dart';

extension _SpaceFileBrowserOperations on _SpaceFileBrowserSheetState {
  Future<void> _previewFile(FileEntryDto entry) async {
    final isImage = _SpaceFileBrowserSheetState._isPreviewableImage(entry.name);
    final isText = _SpaceFileBrowserSheetState._isPreviewableText(entry.name);
    if (!isImage && !isText) {
      await _downloadFile(entry);
      return;
    }
    final maxCap = isImage
        ? _SpaceFileBrowserSheetState._maxImagePreviewBytes
        : _SpaceFileBrowserSheetState._maxTextPreviewBytes;
    if (entry.sizeBytes > maxCap) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).fbrFileExceedsInlinePreviewLimit((isImage ? '15 MB' : '2 MB').toString()),
          ),
        ),
      );
      return;
    }

    final vm = context.read<DashboardViewModel>();
    _rebuild(() {
      _busyTransfer = true;
      _busyMessage = AppLocalizations.of(context).fbrLoadingPreview((entry.name).toString());
    });
    try {
      final bytes = await vm.downloadSpaceFileBytes(
        remotePath: entry.path,
        filename: entry.name,
        rootBoundary: _rootPath,
        maxBytes: maxCap,
      );
      if (!mounted) return;
      _rebuild(() {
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
                      AppLocalizations.of(context).fbrUnableToDecodeImageDownload,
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
                label: Text(AppLocalizations.of(context).fbrSaveLocally),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(AppLocalizations.of(context).uiClose),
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
                      content: Text(AppLocalizations.of(context).fbrCopiedTextToClipboard),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(AppLocalizations.of(context).appWizCopy),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _saveBytesToLocal(entry.name, bytes);
                },
                icon: const Icon(Icons.download_rounded, size: 16),
                label: Text(AppLocalizations.of(context).fbrSaveLocally),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(AppLocalizations.of(context).uiClose),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _rebuild(() {
        _busyTransfer = false;
        _busyMessage = null;
        _error = e.toString();
      });
    }
  }

  Future<void> _downloadFile(FileEntryDto entry) async {
    final vm = context.read<DashboardViewModel>();
    _rebuild(() {
      _busyTransfer = true;
      _busyMessage = AppLocalizations.of(context).fbrDownloading((entry.name).toString());
    });
    try {
      final bytes = await vm.downloadSpaceFileBytes(
        remotePath: entry.path,
        filename: entry.name,
        rootBoundary: _rootPath,
        maxBytes: _SpaceFileBrowserSheetState._maxUploadBytes,
      );
      if (!mounted) return;
      _rebuild(() {
        _busyTransfer = false;
        _busyMessage = null;
      });
      await _saveBytesToLocal(entry.name, bytes);
    } catch (e) {
      if (!mounted) return;
      _rebuild(() {
        _busyTransfer = false;
        _busyMessage = null;
        _error = e.toString();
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
        _rebuild(() => _error = e.toString());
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
          title: AppLocalizations.of(context).fbrSaveFileLocally,
          label: AppLocalizations.of(context).fbrDestinationPath,
          initialPath: defaultPath,
          confirmLabel: AppLocalizations.of(context).fbrSave,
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
            AppLocalizations.of(context).fbrSavedTo((file.path).toString()),
          ),
        ),
      );
    } catch (e) {
      if (mounted) _rebuild(() => _error = e.toString());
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

    _rebuild(() {
      _busyTransfer = true;
      _busyMessage = AppLocalizations.of(context).fbrCreatingFolder;
      _error = null;
    });
    try {
      await vm.mkdirInSpace(
        parentPath: _currentPath,
        folderName: folderName.trim(),
        rootBoundary: _rootPath,
      );
      if (!mounted) return;
      _rebuild(() {
        _busyTransfer = false;
        _busyMessage = null;
      });
      await _loadDir(_currentPath);
    } catch (e) {
      if (!mounted) return;
      _rebuild(() {
        _busyTransfer = false;
        _busyMessage = null;
        _error = e.toString();
      });
    }
  }

  Future<void> _uploadFile() async {
    final vm = context.read<DashboardViewModel>();
    if (!vm.canWriteToSpaceFiles(widget.space)) return;

    String? uploadName;
    Uint8List? uploadBytes;
    File? uploadFile;
    File? tempFileToCleanup;

    if (Platform.isAndroid) {
      try {
        final streamed = await context
            .read<DashboardViewModel>()
            .pickFileToCacheWithAndroidSaf(
          maxBytes: _SpaceFileBrowserSheetState._maxUploadBytes,
        );
        if (streamed == null || !mounted) return;
        uploadName = streamed.name;
        uploadFile = File(streamed.path);
        tempFileToCleanup = uploadFile;
      } on MissingPluginException {
        try {
          final picked = await context
              .read<DashboardViewModel>()
              .pickFileBytesWithAndroidSaf(
            maxBytes: _SpaceFileBrowserSheetState._maxUploadBytes,
          );
          if (picked == null || !mounted) return;
          uploadName = picked.name;
          uploadBytes = picked.bytes;
        } catch (e) {
          if (mounted) _rebuild(() => _error = e.toString());
          return;
        }
      } catch (e) {
        if (mounted) _rebuild(() => _error = e.toString());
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
        if (len > _SpaceFileBrowserSheetState._maxUploadBytes) {
          _rebuild(() {
            _error = AppLocalizations.of(context).fbrFileExceedsThe50Mb;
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
            title: AppLocalizations.of(context).fbrUploadFile50Mb,
            label: AppLocalizations.of(context).fbrLocalFilePath,
            initialPath: '',
            hintText: AppLocalizations.of(context).fbrPathToFileTxt,
            confirmLabel: AppLocalizations.of(context).fbrUpload,
            inputKey: const Key('upload_local_path_input'),
            confirmKey: const Key('upload_confirm_btn'),
          ),
        );
        if (localPath == null || localPath.trim().isEmpty || !mounted) return;
        final file = File(localPath.trim());
        if (!await file.exists()) {
          _rebuild(() {
            _error = AppLocalizations.of(context).fbrLocalFileNotFound;
          });
          return;
        }
        final len = await file.length();
        if (len > _SpaceFileBrowserSheetState._maxUploadBytes) {
          _rebuild(() {
            _error = AppLocalizations.of(context).fbrFileExceedsThe50Mb;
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
    _rebuild(() {
      _busyTransfer = true;
      _busyMessage = AppLocalizations.of(context).fbrUploading((uploadName).toString());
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
      _rebuild(() {
        _busyTransfer = false;
        _busyMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).fbrUploaded((uploadName).toString()),
          ),
        ),
      );
      await _loadDir(_currentPath);
    } catch (e) {
      if (!mounted) return;
      _rebuild(() {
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
        _error = AppLocalizations.of(context).fbrEnterAValidFolderName;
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
            errorText: _error,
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
