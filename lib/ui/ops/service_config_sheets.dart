import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

export 'service_file_protocol_config_sheets.dart';


/// UPS Battery Power Protection Configuration Sheet (`ups.*`).
class UpsConfigSheet extends StatefulWidget {
  const UpsConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => const UpsConfigSheet(),
    );
  }

  @override
  State<UpsConfigSheet> createState() => _UpsConfigSheetState();
}

class _UpsConfigSheetState extends State<UpsConfigSheet> {
  late String _mode;
  late String _driver;
  late String _port;
  late String _shutdown;
  late bool _powerdown;
  bool _enableAndStart = true;

  late final TextEditingController _identifierCtrl;
  late final TextEditingController _timerCtrl;
  late final TextEditingController _remoteHostCtrl;
  late final TextEditingController _remotePortCtrl;
  late final TextEditingController _monUserCtrl;
  late final TextEditingController _monPwdCtrl;
  late final TextEditingController _descCtrl;
  final _driverFilterCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final vm = context.read<SystemOpsViewModel>();
    final cfg = vm.upsConfig;
    _mode = cfg.mode == 'SLAVE' ? 'SLAVE' : 'MASTER';
    _driver = cfg.driver;
    _port = cfg.port.isNotEmpty ? cfg.port : 'auto';
    _shutdown = cfg.shutdownMode == 'BATT' ? 'BATT' : 'LOWBATT';
    _powerdown = cfg.powerdown;
    _identifierCtrl = TextEditingController(
      text: cfg.identifier.isNotEmpty ? cfg.identifier : 'ups',
    );
    _timerCtrl = TextEditingController(
      text: cfg.shutdownTimerSeconds.toString(),
    );
    _remoteHostCtrl = TextEditingController(text: cfg.remoteHost);
    _remotePortCtrl = TextEditingController(text: cfg.remotePort.toString());
    _monUserCtrl = TextEditingController(
      text: cfg.monUser.isNotEmpty ? cfg.monUser : 'upsmon',
    );
    _monPwdCtrl = TextEditingController();
    _descCtrl = TextEditingController(text: cfg.description);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<SystemOpsViewModel>().ensureUpsChoicesLoaded();
      }
    });
  }

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _timerCtrl.dispose();
    _remoteHostCtrl.dispose();
    _remotePortCtrl.dispose();
    _monUserCtrl.dispose();
    _monPwdCtrl.dispose();
    _descCtrl.dispose();
    _driverFilterCtrl.dispose();
    super.dispose();
  }

  /// Resolves a valid TrueNAS 25.10 composite `driver$model` key from
  /// [drivers] matching [preferred] (exact key, prefix before `$`, or label).
  static String _resolveDriverKey(
    Map<String, String> drivers,
    String preferred, {
    List<String> fallbackHints = const [],
  }) {
    if (drivers.isEmpty) return preferred;
    if (preferred.isNotEmpty && drivers.containsKey(preferred)) {
      return preferred;
    }
    final hints = <String>[
      if (preferred.trim().isNotEmpty) preferred.trim().toLowerCase(),
      ...fallbackHints.map((h) => h.toLowerCase()),
    ];
    for (final hint in hints) {
      for (final entry in drivers.entries) {
        final kLower = entry.key.toLowerCase();
        if (kLower.startsWith('$hint\$') || kLower == hint) {
          return entry.key;
        }
      }
      for (final entry in drivers.entries) {
        if (entry.key.toLowerCase().contains(hint) ||
            entry.value.toLowerCase().contains(hint)) {
          return entry.key;
        }
      }
    }
    return drivers.keys.first;
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final effectiveDriver = _mode == 'MASTER'
        ? _resolveDriverKey(
            vm.upsDrivers,
            _driver,
            fallbackHints: const ['usbhid-ups', 'nutdrv_qx', 'blazer_usb'],
          )
        : _driver;
    if (_mode == 'MASTER' && effectiveDriver.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).opsPleaseChooseAValidUps,
          ),
        ),
      );
      return;
    }
    if (effectiveDriver != _driver && mounted) {
      setState(() => _driver = effectiveDriver);
    }
    final payload = <String, dynamic>{
      'mode': _mode,
      'identifier': _identifierCtrl.text.trim().isEmpty
          ? 'ups'
          : _identifierCtrl.text.trim(),
      'shutdown': _shutdown,
      'shutdowntimer': int.tryParse(_timerCtrl.text.trim()) ?? 30,
      'powerdown': _powerdown,
      'description': _descCtrl.text.trim(),
      'monuser': _monUserCtrl.text.trim().isEmpty
          ? 'upsmon'
          : _monUserCtrl.text.trim(),
      if (_monPwdCtrl.text.isNotEmpty) 'monpwd': _monPwdCtrl.text,
      if (_mode == 'MASTER') ...{
        'driver': effectiveDriver,
        'port': _port,
      } else ...{
        'remotehost': _remoteHostCtrl.text.trim(),
        'remoteport': int.tryParse(_remotePortCtrl.text.trim()) ?? 3493,
      },
    };
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateUpsConfigOp(
        payload: payload,
        enableAndStartService: _enableAndStart,
        upsService: vm.upsService,
      ),
      execute: (op) => vm.executeOperation(
        op,
        reloadServices: true,
        refreshDashboard: true,
      ),
      successMessage:
          AppLocalizations.of(context).opsUpsPowerProtectionSettingsSaved,
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<SystemOpsViewModel>();
    final isPro = context.watch<AppPreferencesViewModel>().isProMode;
    final theme = Theme.of(context);
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['ups.update']);
    final isLocked = writeDecision.isLocked;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.battery_charging_full_rounded,
                  color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.opsUpsPowerProtectionSettings,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: l10n.tooltipCloseSheet,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isLocked) OpsReadOnlyNoticeBanner(decision: writeDecision),
          PoolDeckWriteScope(
            locked: isLocked,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'MASTER',
                      label: Text(l10n.opsLocalUsbMaster),
                    ),
                    ButtonSegment(
                      value: 'SLAVE',
                      label: Text(l10n.opsRemoteNutSlave),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: isLocked
                      ? null
                      : (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: 12),
                if (_mode == 'MASTER')
                  ..._buildMasterModeFields(context, l10n, vm, isLocked: isLocked)
                else
                  ..._buildSlaveModeFields(l10n, isLocked: isLocked),
                const SizedBox(height: 10),
                ..._buildShutdownAndProFields(
                  context,
                  l10n,
                  isPro: isPro,
                  isLocked: isLocked,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('ups_config_save_btn'),
              onPressed: (isLocked || vm.isBusy)
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(l10n.opsPreviewSaveUps),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildMasterModeFields(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required bool isLocked,
  }) {
    final rawDrivers = vm.upsDrivers.isNotEmpty
        ? vm.upsDrivers
        : const {
            'usbhid-ups\$3:APC Back-UPS USB':
                'APC / CyberPower / Eaton USB HID (usbhid-ups)',
            'blazer_usb\$Santak Blazer':
                'Santak / Powercom Blazer USB (blazer_usb)',
            'nutdrv_qx\$Santak MP series':
                'Santak / Voltronic USB (nutdrv_qx)',
            'snmp-ups\$Generic SNMP': 'Network SNMP UPS (snmp-ups)',
          };
    final resolvedDriver = _resolveDriverKey(
      rawDrivers,
      _driver,
      fallbackHints: const ['usbhid-ups', 'nutdrv_qx'],
    );
    final query = _driverFilterCtrl.text.trim().toLowerCase();
    final filteredDrivers = <MapEntry<String, String>>[
      for (final e in rawDrivers.entries)
        if (query.isEmpty ||
            e.key.toLowerCase().contains(query) ||
            e.value.toLowerCase().contains(query))
          e,
    ];
    if (resolvedDriver.isNotEmpty &&
        !filteredDrivers.any((e) => e.key == resolvedDriver)) {
      filteredDrivers.insert(
        0,
        MapEntry(resolvedDriver, rawDrivers[resolvedDriver] ?? resolvedDriver),
      );
    }
    final ports = <String>{'auto', _port, ...vm.upsPorts}.toList();

    return [
      Text(
        l10n.opsCommonBrandQuickFilter,
        style: Theme.of(context)
            .textTheme
            .labelMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          ActionChip(
            label: const Text('APC / CyberPower (USB HID)'),
            onPressed: isLocked
                ? null
                : () => setState(() {
                      _driverFilterCtrl.text = 'usbhid-ups';
                      _driver = _resolveDriverKey(rawDrivers, 'usbhid-ups', fallbackHints: const ['apc', 'cyberpower']);
                      _port = 'auto';
                    }),
          ),
          ActionChip(
            label: Text(l10n.opsSantakNutdrvQx),
            onPressed: isLocked
                ? null
                : () => setState(() {
                      _driverFilterCtrl.text = 'nutdrv_qx';
                      _driver = _resolveDriverKey(rawDrivers, 'nutdrv_qx', fallbackHints: const ['blazer_usb', 'santak']);
                      _port = 'auto';
                    }),
          ),
        ],
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _driverFilterCtrl,
        enabled: !isLocked,
        decoration: InputDecoration(
          labelText: l10n.opsSearchUpsDriver,
          prefixIcon: const Icon(Icons.search_rounded, size: 18),
          isDense: true,
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        key: const Key('ups_driver_dropdown'),
        initialValue: resolvedDriver,
        isExpanded: true,
        decoration: InputDecoration(labelText: l10n.opsUpsDriver),
        items: [
          for (final e in filteredDrivers.take(80))
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: isLocked
            ? null
            : (v) {
                if (v != null) setState(() => _driver = v);
              },
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        isExpanded: true,
        key: const Key('ups_port_dropdown'),
        initialValue: _port,
        decoration: InputDecoration(labelText: l10n.opsPortHostnameAutoForUsb),
        items: [
          for (final p in ports) DropdownMenuItem(value: p, child: Text(p)),
        ],
        onChanged: isLocked
            ? null
            : (v) {
                if (v != null) setState(() => _port = v);
              },
      ),
    ];
  }

  List<Widget> _buildSlaveModeFields(
    AppLocalizations l10n, {
    required bool isLocked,
  }) {
    return [
      TextField(
        key: const Key('ups_remote_host_input'),
        controller: _remoteHostCtrl,
        enabled: !isLocked,
        decoration: InputDecoration(
          labelText: l10n.opsRemoteNutServerHostIp,
          hintText: '192.168.1.10',
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _remotePortCtrl,
        enabled: !isLocked,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: l10n.opsRemotePort),
      ),
    ];
  }

  List<Widget> _buildShutdownAndProFields(
    BuildContext context,
    AppLocalizations l10n, {
    required bool isPro,
    required bool isLocked,
  }) {
    final theme = Theme.of(context);
    return [
      DropdownButtonFormField<String>(
        isExpanded: true,
        key: const Key('ups_shutdown_mode_dropdown'),
        initialValue: _shutdown,
        decoration: InputDecoration(labelText: l10n.opsPowerOutageShutdownMode),
        items: [
          DropdownMenuItem(
            value: 'LOWBATT',
            child: Text(l10n.opsOnLowBatteryLowbatt),
          ),
          DropdownMenuItem(
            value: 'BATT',
            child: Text(l10n.opsAfterNSecondsOnBattery),
          ),
        ],
        onChanged: isLocked
            ? null
            : (v) {
                if (v != null) setState(() => _shutdown = v);
              },
      ),
      if (_shutdown == 'BATT') ...[
        const SizedBox(height: 10),
        TextField(
          key: const Key('ups_shutdown_timer_input'),
          controller: _timerCtrl,
          enabled: !isLocked,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.opsShutdownTimerSeconds,
            suffixText: 's',
          ),
        ),
      ],
      if (isPro) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _identifierCtrl,
                enabled: !isLocked,
                decoration: InputDecoration(labelText: l10n.opsIdentifier),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _monUserCtrl,
                enabled: !isLocked,
                decoration: InputDecoration(labelText: l10n.opsMonitorUser),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _monPwdCtrl,
          enabled: !isLocked,
          obscureText: true,
          decoration:
              InputDecoration(labelText: l10n.opsMonitorPasswordBlankToKeep),
        ),
      ],
      const SizedBox(height: 8),
      Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.opsPowerOffUpsAfterShutdown),
          value: _powerdown,
          onChanged: isLocked
              ? null
              : (v) => setState(() => _powerdown = v),
        ),
      ),
      Material(
        type: MaterialType.transparency,
        child: CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _enableAndStart,
          onChanged: isLocked
              ? null
              : (v) => setState(() => _enableAndStart = v ?? true),
          title: Text(
            l10n.opsEnableAtBootAndStart,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ),
    ];
  }
}

/// SSH Daemon Hardening Sheet with Anti-Lockout SSH Public Key Guard (`ssh.*`).
class SshConfigSheet extends StatefulWidget {
  const SshConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const SshConfigSheet(),
    );
  }

  @override
  State<SshConfigSheet> createState() => _SshConfigSheetState();
}

class _SshConfigSheetState extends State<SshConfigSheet> {
  late final TextEditingController _portCtrl;
  late bool _passwordAuth;
  late bool _tcpFwd;
  bool _ackLockoutRisk = false;

  @override
  void initState() {
    super.initState();
    final cfg = context.read<SystemOpsViewModel>().sshConfig;
    _portCtrl = TextEditingController(text: cfg.tcpPort.toString());
    _passwordAuth = cfg.passwordAuth;
    _tcpFwd = cfg.allowTcpForwarding;
  }

  @override
  void dispose() {
    _portCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final port = (int.tryParse(_portCtrl.text.trim()) ?? 22).clamp(1, 65535);
    final payload = <String, dynamic>{
      'tcpport': port,
      'passwordauth': _passwordAuth,
      'tcpfwd': _tcpFwd,
    };
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateSshConfigOp(
        payload: payload,
        adminHasSshKey: vm.currentAdminUser?.hasSshPubKey ?? false,
      ),
      execute: (op) => vm.executeOperation(
        op,
        reloadServices: true,
        refreshDashboard: true,
      ),
      successMessage:
          AppLocalizations.of(context).opsSshSecuritySettingsUpdated,
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SystemOpsViewModel>();
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final adminHasKey = vm.currentAdminUser?.hasSshPubKey ?? false;
    final lockoutRisk = !_passwordAuth && !adminHasKey;
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['ssh.update']);
    final isLocked = writeDecision.isLocked;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.terminal_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).opsSshServiceHardening,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: AppLocalizations.of(context).tooltipCloseSheet,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isLocked) OpsReadOnlyNoticeBanner(decision: writeDecision),
          PoolDeckWriteScope(
            locked: isLocked,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  key: const Key('ssh_port_input'),
                  controller: _portCtrl,
                  enabled: !isLocked,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).opsSshTcpPort,
                  ),
                ),
                const SizedBox(height: 8),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    key: const Key('ssh_password_auth_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsAllowPasswordAuthentication),
                    subtitle: Text(
                      AppLocalizations.of(context).opsDisableForKeyOnlySsh,
                    ),
                    value: _passwordAuth,
                    onChanged: isLocked
                        ? null
                        : (v) => setState(() {
                              _passwordAuth = v;
                              if (v) _ackLockoutRisk = false;
                            }),
                  ),
                ),
                if (lockoutRisk) ...[
                  _buildLockoutGuardBox(
                    context,
                    theme: theme,
                    colors: colors,
                    username: (vm.currentAdminUser?.username ?? 'admin')
                        .toString(),
                    isLocked: isLocked,
                  ),
                  const SizedBox(height: 8),
                ],
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    AppLocalizations.of(context).opsSshAccessIsGovernedPer,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsAllowTcpPortForwarding),
                    value: _tcpFwd,
                    onChanged: isLocked
                        ? null
                        : (v) => setState(() => _tcpFwd = v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('ssh_config_save_btn'),
              onPressed: (isLocked ||
                      vm.isBusy ||
                      (lockoutRisk && !_ackLockoutRisk))
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(AppLocalizations.of(context).opsPreviewSaveSsh),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLockoutGuardBox(
    BuildContext context, {
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required String username,
    required bool isLocked,
  }) =>
      Material(
        key: const Key('ssh_lockout_guard_box'),
        color: colors.critical.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.critical.withValues(alpha: 0.45)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield_outlined, color: colors.critical, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).opsAntiLockoutGuardNoSsh,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.critical,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                AppLocalizations.of(context).opsAccountHasNoSshPublic(username),
                style: theme.textTheme.bodySmall,
              ),
              CheckboxListTile(
                key: const Key('ssh_lockout_ack_checkbox'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _ackLockoutRisk,
                onChanged: isLocked
                    ? null
                    : (v) => setState(() => _ackLockoutRisk = v ?? false),
                title: Text(
                  AppLocalizations.of(context).opsIUnderstandTheLockoutRisk,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.critical,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

