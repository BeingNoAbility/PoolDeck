part of 'native_s3_section.dart';

/// Sheet to create or update a TrueNAS 27.0+ native S3 bucket.
class S3BucketEditorSheet extends StatefulWidget {
  const S3BucketEditorSheet({super.key, this.existing});
  final S3BucketDto? existing;

  static Future<void> show(
    BuildContext context, {
    S3BucketDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => S3BucketEditorSheet(existing: existing),
    );
  }

  @override
  State<S3BucketEditorSheet> createState() => _S3BucketEditorSheetState();
}

class _S3BucketEditorSheetState extends State<S3BucketEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _datasetCtrl;
  late final TextEditingController _ownerCtrl;
  late String _layout;
  late bool _enabled;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _datasetCtrl = TextEditingController(text: widget.existing?.dataset ?? '');
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    final defaultOwner = widget.existing?.owner ??
        dash?.repository.activeSession?.currentUser.username ??
        'truenas_admin';
    _ownerCtrl = TextEditingController(text: defaultOwner);
    _layout = widget.existing?.layout ?? 'BUCKET';
    _enabled = widget.existing?.enabled ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _datasetCtrl.dispose();
    _ownerCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final name = _nameCtrl.text.trim();
    final owner = _ownerCtrl.text.trim();
    final dataset = _datasetCtrl.text.trim();
    if (!S3BucketDto.isValidBucketName(name)) {
      setState(
        () => _error = AppLocalizations.of(context).shrBucketNameMustBe3,
      );
      return;
    }
    if (owner.isEmpty) {
      setState(() => _error = AppLocalizations.of(context).shrOwnerUsernameIsRequired);
      return;
    }
    if (widget.existing == null && _layout == 'DATASET' && dataset.isEmpty) {
      setState(
        () => _error = AppLocalizations.of(context).shrDatasetLayoutRequiresAnExisting,
      );
      return;
    }

    final isEdit = widget.existing != null;
    final payload = <String, dynamic>{
      'name': name,
      'enabled': _enabled,
      'owner': owner,
      if (!isEdit) 'layout': _layout,
      if (!isEdit && dataset.isNotEmpty) 'dataset': dataset,
    };

    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planSaveS3Bucket(
      existingId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveS3Bucket(
          existingId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save S3 bucket failed');
        }
      },
      successMessage:
          AppLocalizations.of(context).shrSavedS3Bucket((name).toString()),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return PoolDeckSheetScaffold(
      key: const Key('s3_bucket_editor_sheet'),
      title: isEdit
          ? (AppLocalizations.of(context).shrEditS3Bucket)
          : (AppLocalizations.of(context).shrCreateS3Bucket),
      icon: Icons.cloud_queue_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('s3_bucket_save_btn'),
          onPressed: _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('s3_bucket_name_field'),
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).shrBucketNameLowercaseDns,
              hintText: 'my-backup-bucket',
            ),
          ),
          const SizedBox(height: 10),
          if (!isEdit) ...[
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const Key('s3_bucket_layout_dropdown'),
              initialValue: _layout,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shrBucketLayout,
              ),
              items: [
                DropdownMenuItem(
                  value: 'BUCKET',
                  child: Text(
                    AppLocalizations.of(context).shrBucketStandardReadWrite,
                  ),
                ),
                DropdownMenuItem(
                  value: 'DATASET',
                  child: Text(
                    AppLocalizations.of(context).shrDatasetReadOnlyOverlayOn,
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _layout = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('s3_bucket_dataset_field'),
              controller: _datasetCtrl,
              decoration: InputDecoration(
                labelText: _layout == 'DATASET'
                    ? (AppLocalizations.of(context).shrExistingZfsDatasetRequired)
                    : (AppLocalizations.of(context).shrNewZfsDatasetPathMust),
                hintText: _layout == 'DATASET' ? 'tank/photos' : 'tank/s3/my-bucket',
              ),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            key: const Key('s3_bucket_owner_field'),
            controller: _ownerCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).shrBucketOwnerUsername,
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(AppLocalizations.of(context).shrEnabled),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dialog to issue a new SigV4 S3 Access Key and reveal its one-time secret.
class S3AccessKeyCreateDialog extends StatefulWidget {
  const S3AccessKeyCreateDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const S3AccessKeyCreateDialog(),
    );
  }

  @override
  State<S3AccessKeyCreateDialog> createState() =>
      _S3AccessKeyCreateDialogState();
}

class _S3AccessKeyCreateDialogState extends State<S3AccessKeyCreateDialog> {
  final _nameCtrl = TextEditingController();
  late final TextEditingController _userCtrl;
  bool _manageBuckets = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    _userCtrl = TextEditingController(
      text: dash?.repository.activeSession?.currentUser.username ??
          'truenas_admin',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _userCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final name = _nameCtrl.text.trim();
    final username = _userCtrl.text.trim();
    if (name.isEmpty || username.isEmpty) {
      setState(
        () => _error = AppLocalizations.of(context).shrNameAndUsernameAreRequired,
      );
      return;
    }
    final payload = <String, dynamic>{
      'name': name,
      'username': username,
      'enabled': true,
      'manage_buckets': _manageBuckets,
    };
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planCreateS3AccessKey(payload: payload, isZh: isZh);
    S3CreatedAccessKeyDto? created;
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        created = await vm.createS3AccessKey(payload);
        if (created == null) {
          throw Exception(vm.lastActionError ?? 'Create S3 access key failed');
        }
      },
      successMessage: AppLocalizations.of(context).shrIssuedS3Key((name).toString()),
    );
    if (!ok || !mounted || created == null) return;
    Navigator.of(context).pop();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _OneTimeS3SecretDialog(created: created!),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('s3_create_key_dialog'),
      title: Text(AppLocalizations.of(context).shrIssueS3Sigv4AccessKey),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('s3_key_name_field'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shrKeyName,
                hintText: 'Restic-Backup',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('s3_key_user_field'),
              controller: _userCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shrBoundUsername,
              ),
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _manageBuckets,
                onChanged: (v) => setState(() => _manageBuckets = v ?? false),
                title: Text(
                  AppLocalizations.of(context).shrAllowManagingBucketsViaS3,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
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
          key: const Key('s3_key_create_submit_btn'),
          onPressed: _submit,
          child: Text(AppLocalizations.of(context).opsPreviewIssue),
        ),
      ],
    );
  }
}

class _OneTimeS3SecretDialog extends StatelessWidget {
  const _OneTimeS3SecretDialog({required this.created});
  final S3CreatedAccessKeyDto created;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const Key('s3_accesskey_secret_reveal_dialog'),
      title: Text(
        AppLocalizations.of(context).shrSaveYourS3SecretShown,
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context).shrOnceClosedThisSecretCannot,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Text('Access Key ID', style: theme.textTheme.labelMedium),
            SelectableText(
              created.key.accessKey,
              key: const Key('s3_revealed_access_key'),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            const SizedBox(height: 10),
            Text('Secret Access Key', style: theme.textTheme.labelMedium),
            SelectableText(
              created.secret,
              key: const Key('s3_revealed_secret_key'),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(
              ClipboardData(
                text:
                    'Access Key: ${created.key.accessKey}\nSecret: ${created.secret}',
              ),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: Text(AppLocalizations.of(context).shrCopyPair),
        ),
        FilledButton(
          key: const Key('s3_secret_reveal_done_btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).shrIHaveSavedIt),
        ),
      ],
    );
  }
}

/// Global S3 service configuration sheet (`s3.config` / `s3.update`).
class S3GlobalConfigSheet extends StatefulWidget {
  const S3GlobalConfigSheet({super.key, required this.initial});
  final S3GlobalConfigDto initial;

  static Future<void> show(
    BuildContext context, {
    required S3GlobalConfigDto initial,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => S3GlobalConfigSheet(initial: initial),
    );
  }

  @override
  State<S3GlobalConfigSheet> createState() => _S3GlobalConfigSheetState();
}

class _S3GlobalConfigSheetState extends State<S3GlobalConfigSheet> {
  late final TextEditingController _regionCtrl;
  late final TextEditingController _managedRootCtrl;
  late final TextEditingController _serversCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _regionCtrl = TextEditingController(text: widget.initial.region);
    _managedRootCtrl =
        TextEditingController(text: widget.initial.managedRootDataset);
    _serversCtrl = TextEditingController(text: widget.initial.servers.toString());
  }

  @override
  void dispose() {
    _regionCtrl.dispose();
    _managedRootCtrl.dispose();
    _serversCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final servers = int.tryParse(_serversCtrl.text.trim());
    if (servers == null || servers < 1 || servers > 12) {
      setState(
        () => _error = AppLocalizations.of(context).shrReactorThreadsServersMustBe,
      );
      return;
    }
    final payload = <String, dynamic>{
      'region': _regionCtrl.text.trim(),
      'managed_root_dataset': _managedRootCtrl.text.trim(),
      'servers': servers,
    };
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planUpdateS3Config(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.updateS3Config(payload);
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Update S3 config failed');
        }
      },
      successMessage: AppLocalizations.of(context).shrSavedS3ServiceSettings,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PoolDeckSheetScaffold(
      key: const Key('s3_global_config_sheet'),
      title: AppLocalizations.of(context).shrNativeS3ServiceSettings,
      icon: Icons.tune_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('s3_config_save_btn'),
          onPressed: _save,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('s3_region_field'),
            controller: _regionCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).shrS3Region,
              hintText: 'us-east-1',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('s3_managed_root_field'),
            controller: _managedRootCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).shrManagedRootDatasetEG,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('s3_servers_field'),
            controller: _serversCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).shrReactorThreads112,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
