import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
            isZh
                ? '请先选择列表中的有效 UPS 驱动型号。'
                : 'Please choose a valid UPS driver from the list.',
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
    final plan = vm.planUpdateUpsConfig(
      payload: payload,
      enableAndStartService: _enableAndStart,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateUpsConfig(
        payload: payload,
        enableAndStartService: _enableAndStart,
      ),
      successMessage: isZh
          ? 'UPS 断电保护配置已保存！'
          : 'UPS power protection settings saved!',
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final theme = Theme.of(context);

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

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.battery_charging_full_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isZh ? 'UPS 不间断电源断电保护' : 'UPS Power Protection Settings',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'MASTER',
                label: Text(isZh ? '本地 USB / 串口主控 (Master)' : 'Local USB (Master)'),
              ),
              ButtonSegment(
                value: 'SLAVE',
                label: Text(isZh ? '局域网 NUT 从机 (Slave)' : 'Remote NUT (Slave)'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: vm.isReadOnlySession
                ? null
                : (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 12),
          if (_mode == 'MASTER') ...[
            Text(
              isZh ? '常见品牌快捷筛选（APC / 山特 / CyberPower / 施耐德）' : 'Common Brand Quick Filter',
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('APC / CyberPower (USB HID)'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => setState(() {
                            _driverFilterCtrl.text = 'usbhid-ups';
                            _driver = _resolveDriverKey(
                              rawDrivers,
                              'usbhid-ups',
                              fallbackHints: const ['apc', 'cyberpower'],
                            );
                            _port = 'auto';
                          }),
                ),
                ActionChip(
                  label: Text(isZh ? '山特 Santak (QX/Blazer)' : 'Santak (nutdrv_qx)'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => setState(() {
                            _driverFilterCtrl.text = 'nutdrv_qx';
                            _driver = _resolveDriverKey(
                              rawDrivers,
                              'nutdrv_qx',
                              fallbackHints: const ['blazer_usb', 'santak'],
                            );
                            _port = 'auto';
                          }),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _driverFilterCtrl,
              enabled: !vm.isReadOnlySession,
              decoration: InputDecoration(
                labelText: isZh ? '搜索 UPS 驱动型号' : 'Search UPS Driver',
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
              decoration: InputDecoration(
                labelText: isZh ? 'UPS 驱动 (Driver)' : 'UPS Driver',
              ),
              items: [
                for (final e in filteredDrivers.take(80))
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: vm.isReadOnlySession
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
              decoration: InputDecoration(
                labelText: isZh ? '连接端口 (USB 建议选 auto)' : 'Port / Hostname (auto for USB)',
              ),
              items: [
                for (final p in ports)
                  DropdownMenuItem(value: p, child: Text(p)),
              ],
              onChanged: vm.isReadOnlySession
                  ? null
                  : (v) {
                      if (v != null) setState(() => _port = v);
                    },
            ),
          ] else ...[
            TextField(
              key: const Key('ups_remote_host_input'),
              controller: _remoteHostCtrl,
              enabled: !vm.isReadOnlySession,
              decoration: InputDecoration(
                labelText: isZh ? '主控 NUT 服务器 IP 地址' : 'Remote NUT Server Host / IP',
                hintText: '192.168.1.10',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _remotePortCtrl,
              enabled: !vm.isReadOnlySession,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isZh ? '远程 NUT 端口' : 'Remote Port',
              ),
            ),
          ],
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('ups_shutdown_mode_dropdown'),
            initialValue: _shutdown,
            decoration: InputDecoration(
              labelText: isZh ? '停电关机触发策略' : 'Power Outage Shutdown Mode',
            ),
            items: [
              DropdownMenuItem(
                value: 'LOWBATT',
                child: Text(isZh ? 'UPS 电量低时安全关机 (LOWBATT，推荐)' : 'On Low Battery (LOWBATT)'),
              ),
              DropdownMenuItem(
                value: 'BATT',
                child: Text(isZh ? '切入电池供电 N 秒后关机 (BATT)' : 'After N Seconds on Battery (BATT)'),
              ),
            ],
            onChanged: vm.isReadOnlySession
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
              enabled: !vm.isReadOnlySession,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isZh ? '电池供电后等待关机秒数' : 'Shutdown Timer (seconds)',
                suffixText: 's',
              ),
            ),
          ],
          if (prefs.isProMode) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _identifierCtrl,
                    enabled: !vm.isReadOnlySession,
                    decoration: InputDecoration(
                      labelText: isZh ? 'UPS 标识名 (Identifier)' : 'Identifier',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _monUserCtrl,
                    enabled: !vm.isReadOnlySession,
                    decoration: InputDecoration(
                      labelText: isZh ? '监控账号 (monuser)' : 'Monitor User',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _monPwdCtrl,
              enabled: !vm.isReadOnlySession,
              obscureText: true,
              decoration: InputDecoration(
                labelText: isZh ? '监控密码 (monpwd，留空不改)' : 'Monitor Password (blank to keep)',
              ),
            ),
          ],
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '关机后通知 UPS 断电' : 'Power Off UPS After Shutdown'),
              value: _powerdown,
              onChanged: vm.isReadOnlySession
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
              onChanged: vm.isReadOnlySession
                  ? null
                  : (v) => setState(() => _enableAndStart = v ?? true),
              title: Text(
                isZh ? '保存后自动开启 UPS 开机自启并立即启动服务' : 'Enable at boot and start UPS service after saving',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('ups_config_save_btn'),
              onPressed: (vm.isReadOnlySession || vm.isBusy)
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(isZh ? '预览并保存 UPS 配置' : 'Preview & Save UPS'),
            ),
          ),
        ],
      ),
    );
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final port = (int.tryParse(_portCtrl.text.trim()) ?? 22).clamp(1, 65535);
    final payload = <String, dynamic>{
      'tcpport': port,
      'passwordauth': _passwordAuth,
      'tcpfwd': _tcpFwd,
    };
    final plan = vm.planUpdateSshConfig(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateSshConfig(payload),
      successMessage: isZh ? 'SSH 安全配置已更新。' : 'SSH security settings updated.',
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final adminHasKey = vm.currentAdminUser?.hasSshPubKey ?? false;
    final lockoutRisk = !_passwordAuth && !adminHasKey;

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
                  isZh ? 'SSH 服务安全配置' : 'SSH Service Hardening',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
          TextField(
            key: const Key('ssh_port_input'),
            controller: _portCtrl,
            enabled: !vm.isReadOnlySession,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: isZh ? 'SSH 监听端口 (TCP Port)' : 'SSH TCP Port',
            ),
          ),
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const Key('ssh_password_auth_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '允许密码登录 (Password Authentication)' : 'Allow Password Authentication'),
              subtitle: Text(
                isZh
                    ? '关闭后仅允许 SSH 公钥登录，可彻底防暴力破解。'
                    : 'Disable for key-only SSH login to block brute-force attacks.',
              ),
              value: _passwordAuth,
              onChanged: vm.isReadOnlySession
                  ? null
                  : (v) => setState(() {
                        _passwordAuth = v;
                        if (v) _ackLockoutRisk = false;
                      }),
            ),
          ),
          if (lockoutRisk) ...[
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
                            isZh
                                ? '防锁死安全拦截：当前管理员未配置 SSH 公钥'
                                : 'Anti-Lockout Guard: No SSH Public Key Detected',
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
                      isZh
                          ? '检测到账号「${vm.currentAdminUser?.username ?? 'admin'}」尚未绑定 SSH 公钥。此时关闭密码登录将导致您无法通过 SSH 连入主机！'
                          : 'Account "${vm.currentAdminUser?.username ?? 'admin'}" has no SSH public key. Disabling password login right now will lock out SSH access.',
                      style: theme.textTheme.bodySmall,
                    ),
                    CheckboxListTile(
                      key: const Key('ssh_lockout_ack_checkbox'),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: _ackLockoutRisk,
                      onChanged: vm.isReadOnlySession
                          ? null
                          : (v) => setState(() => _ackLockoutRisk = v ?? false),
                      title: Text(
                        isZh
                            ? '我确认其他账号已配好 SSH 公钥或暂不使用 SSH，仍要强制禁用密码登录'
                            : 'I understand the lockout risk and still want to disable SSH password auth',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.critical,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              isZh
                  ? '安全说明：TrueNAS 25.10 已原生移除 root 密码直连开关，改由用户账号与密码登录组 (password_login_groups) 细粒度管控。'
                  : 'Note: TrueNAS 25.10 removed the legacy rootlogin toggle; SSH access is governed per-user and via password_login_groups.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '允许 TCP 端口转发 (TCP Forwarding)' : 'Allow TCP Port Forwarding'),
              value: _tcpFwd,
              onChanged: vm.isReadOnlySession
                  ? null
                  : (v) => setState(() => _tcpFwd = v),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('ssh_config_save_btn'),
              onPressed: (vm.isReadOnlySession ||
                      vm.isBusy ||
                      (lockoutRisk && !_ackLockoutRisk))
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(isZh ? '预览并保存 SSH 配置' : 'Preview & Save SSH'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Global SMB Service Configuration Sheet (`smb.*`).
class SmbGlobalConfigSheet extends StatefulWidget {
  const SmbGlobalConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const SmbGlobalConfigSheet(),
    );
  }

  @override
  State<SmbGlobalConfigSheet> createState() => _SmbGlobalConfigSheetState();
}

class _SmbGlobalConfigSheetState extends State<SmbGlobalConfigSheet> {
  late final TextEditingController _netbiosCtrl;
  late final TextEditingController _workgroupCtrl;
  late final TextEditingController _descCtrl;
  late bool _aapl;
  late bool _multichannel;
  late String _minimumProtocol;

  @override
  void initState() {
    super.initState();
    final cfg = context.read<SystemOpsViewModel>().smbConfig;
    _netbiosCtrl = TextEditingController(text: cfg.netbiosName);
    _workgroupCtrl = TextEditingController(text: cfg.workgroup);
    _descCtrl = TextEditingController(text: cfg.description);
    _aapl = cfg.appleExtensions;
    _multichannel = cfg.multichannel;
    _minimumProtocol = cfg.minimumProtocol;
  }

  @override
  void dispose() {
    _netbiosCtrl.dispose();
    _workgroupCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final payload = vm.buildSmbUpdatePayload(
      netbiosName: _netbiosCtrl.text.trim(),
      workgroup: _workgroupCtrl.text.trim().isEmpty
          ? 'WORKGROUP'
          : _workgroupCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      appleExtensions: _aapl,
      multichannel: _multichannel,
      minimumProtocol: _minimumProtocol,
    );
    final plan = vm.planUpdateSmbGlobalConfig(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateSmbGlobalConfig(payload),
      successMessage: isZh ? 'SMB 全局配置已保存。' : 'Global SMB settings saved.',
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder_shared_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isZh ? 'SMB 全局服务配置' : 'Global SMB Settings',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
          TextField(
            controller: _netbiosCtrl,
            enabled: !vm.isReadOnlySession,
            decoration: InputDecoration(
              labelText: isZh ? 'NetBIOS 主机名' : 'NetBIOS Name',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _workgroupCtrl,
            enabled: !vm.isReadOnlySession,
            decoration: InputDecoration(
              labelText: isZh ? '工作组 (Workgroup)' : 'Workgroup',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descCtrl,
            enabled: !vm.isReadOnlySession,
            decoration: InputDecoration(
              labelText: isZh ? '描述信息' : 'Description',
            ),
          ),
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '启用 Apple SMB2/3 扩展（macOS / Time Machine 优化）' : 'Enable Apple SMB2/3 Extensions'),
              value: _aapl,
              onChanged: vm.isReadOnlySession ? null : (v) => setState(() => _aapl = v),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const Key('smb_multichannel_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '启用 SMB 多通道加速 (Multichannel)' : 'Enable SMB Multichannel'),
              subtitle: Text(
                isZh ? '双网口或多队列网卡并发加速读写传输。' : 'Aggregates multiple NIC paths for higher SMB throughput.',
              ),
              value: _multichannel,
              onChanged: vm.isReadOnlySession
                  ? null
                  : (v) => setState(() => _multichannel = v),
            ),
          ),
          if (vm.supportsSmbMinimumProtocol) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const Key('smb_minimum_protocol_dropdown'),
              initialValue: _minimumProtocol,
              decoration: InputDecoration(
                labelText: isZh
                    ? '最低 SMB 协议版本 (TrueNAS 27.0+)'
                    : 'Minimum SMB Protocol (TrueNAS 27.0+)',
                helperText: isZh
                    ? '默认 SMB2 兼顾安全与兼容性；SMB1 存在高危漏洞仅限极老设备。'
                    : 'SMB2 is recommended; SMB1 is insecure and SMB3 may block legacy devices.',
                border: const OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem(
                  value: 'SMB2',
                  child: Text(isZh ? 'SMB2（推荐默认）' : 'SMB2 (Recommended)'),
                ),
                DropdownMenuItem(
                  value: 'SMB3',
                  child: Text(isZh ? 'SMB3（仅现代设备）' : 'SMB3 (Modern clients only)'),
                ),
                DropdownMenuItem(
                  value: 'SMB1',
                  child: Text(isZh ? 'SMB1（老旧兼容 · 不安全）' : 'SMB1 (Legacy · Unsafe)'),
                ),
              ],
              onChanged: vm.isReadOnlySession
                  ? null
                  : (v) {
                      if (v != null) setState(() => _minimumProtocol = v);
                    },
            ),
          ] else
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(isZh ? '兼容老旧 SMB1 协议（不推荐）' : 'Enable Legacy SMB1 Support (Unsafe)'),
                value: _minimumProtocol == 'SMB1',
                onChanged: vm.isReadOnlySession
                    ? null
                    : (v) => setState(() => _minimumProtocol = v ? 'SMB1' : 'SMB2'),
              ),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('smb_config_save_btn'),
              onPressed: (vm.isReadOnlySession || vm.isBusy)
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(isZh ? '预览并保存 SMB 配置' : 'Preview & Save SMB'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Global NFS Service Configuration Sheet (`nfs.*`).
class NfsGlobalConfigSheet extends StatefulWidget {
  const NfsGlobalConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => const NfsGlobalConfigSheet(),
    );
  }

  @override
  State<NfsGlobalConfigSheet> createState() => _NfsGlobalConfigSheetState();
}

class _NfsGlobalConfigSheetState extends State<NfsGlobalConfigSheet> {
  late bool _nfsV4;
  late bool _allowNonRoot;
  late bool _v4Krb;

  @override
  void initState() {
    super.initState();
    final cfg = context.read<SystemOpsViewModel>().nfsConfig;
    _nfsV4 = cfg.nfsV4Enabled;
    _allowNonRoot = cfg.allowNonRoot;
    _v4Krb = cfg.v4Krb;
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final payload = <String, dynamic>{
      'protocols': _nfsV4 ? ['NFSV3', 'NFSV4'] : ['NFSV3'],
      'allow_nonroot': _allowNonRoot,
      'v4_krb': _v4Krb,
    };
    final plan = vm.planUpdateNfsGlobalConfig(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateNfsGlobalConfig(payload),
      successMessage: isZh ? 'NFS 全局配置已保存。' : 'Global NFS settings saved.',
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lan_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isZh ? 'NFS 全局服务配置' : 'Global NFS Settings',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '启用 NFSv4 协议支持' : 'Enable NFSv4 Protocol'),
              value: _nfsV4,
              onChanged: vm.isReadOnlySession ? null : (v) => setState(() => _nfsV4 = v),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '允许非 root 端口挂载 (Allow Non-Root Mount)' : 'Allow Non-Root Mount'),
              subtitle: Text(
                isZh ? 'macOS / 部分播放器挂载 NFS 时建议开启。' : 'Helpful for macOS and certain media players.',
              ),
              value: _allowNonRoot,
              onChanged: vm.isReadOnlySession
                  ? null
                  : (v) => setState(() => _allowNonRoot = v),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? 'NFSv4 强制 Kerberos 安全认证' : 'Require Kerberos for NFSv4'),
              value: _v4Krb,
              onChanged: vm.isReadOnlySession ? null : (v) => setState(() => _v4Krb = v),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('nfs_config_save_btn'),
              onPressed: (vm.isReadOnlySession || vm.isBusy)
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(isZh ? '预览并保存 NFS 配置' : 'Preview & Save NFS'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Global FTP Service Configuration Sheet (`ftp.*`).
class FtpGlobalConfigSheet extends StatefulWidget {
  const FtpGlobalConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => const FtpGlobalConfigSheet(),
    );
  }

  @override
  State<FtpGlobalConfigSheet> createState() => _FtpGlobalConfigSheetState();
}

class _FtpGlobalConfigSheetState extends State<FtpGlobalConfigSheet> {
  late final TextEditingController _portCtrl;
  late final TextEditingController _clientsCtrl;
  late final TextEditingController _timeoutCtrl;
  late bool _tls;
  late bool _onlyLocal;
  int? _sslTlsCertificateId;

  @override
  void initState() {
    super.initState();
    final vm = context.read<SystemOpsViewModel>();
    final cfg = vm.ftpConfig;
    _portCtrl = TextEditingController(text: cfg.port.toString());
    _clientsCtrl = TextEditingController(text: cfg.clients.toString());
    _timeoutCtrl = TextEditingController(text: cfg.timeout.toString());
    _tls = cfg.tls;
    _onlyLocal = cfg.onlyLocal;
    _sslTlsCertificateId =
        cfg.sslTlsCertificateId ?? vm.generalConfig.uiCertificateId ?? vm.certificates.firstOrNull?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<SystemOpsViewModel>().certificates.isEmpty) {
        context.read<SystemOpsViewModel>().loadSecurity();
      }
    });
  }

  @override
  void dispose() {
    _portCtrl.dispose();
    _clientsCtrl.dispose();
    _timeoutCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final effectiveCertId = _sslTlsCertificateId ??
        vm.generalConfig.uiCertificateId ??
        vm.certificates.firstOrNull?.id;
    if (_tls && effectiveCertId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh
                ? '启用 FTPS/TLS 前必须选择一张已安装的 TrueNAS TLS 证书。'
                : 'A valid TrueNAS TLS certificate must be selected when FTPS/TLS is enabled.',
          ),
        ),
      );
      return;
    }
    final payload = <String, dynamic>{
      'port': (int.tryParse(_portCtrl.text.trim()) ?? 21).clamp(1, 65535),
      'clients': (int.tryParse(_clientsCtrl.text.trim()) ?? 32).clamp(1, 10000),
      'timeout': (int.tryParse(_timeoutCtrl.text.trim()) ?? 600).clamp(0, 10000),
      'tls': _tls,
      'ssltls_certificate': _tls ? effectiveCertId : null,
      'onlylocal': _onlyLocal,
    };
    final plan = vm.planUpdateFtpGlobalConfig(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateFtpGlobalConfig(payload),
      successMessage: isZh ? 'FTP 服务配置已保存。' : 'FTP settings saved.',
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_upload_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isZh ? 'FTP 服务配置' : 'FTP Service Settings',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _portCtrl,
                  enabled: !vm.isReadOnlySession,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: isZh ? '端口' : 'Port'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _clientsCtrl,
                  enabled: !vm.isReadOnlySession,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: isZh ? '最大连接数' : 'Max Clients'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _timeoutCtrl,
                  enabled: !vm.isReadOnlySession,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: isZh ? '超时(秒)' : 'Timeout (s)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '仅允许本地账号登录（禁止匿名）' : 'Allow Local Users Only (No Anonymous)'),
              value: _onlyLocal,
              onChanged: vm.isReadOnlySession ? null : (v) => setState(() => _onlyLocal = v),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isZh ? '启用 FTPS (TLS 加密传输)' : 'Enable FTPS (TLS Encryption)'),
              value: _tls,
              onChanged: vm.isReadOnlySession ? null : (v) => setState(() => _tls = v),
            ),
          ),
          if (_tls) ...[
            const SizedBox(height: 8),
            if (vm.certificates.isNotEmpty)
              DropdownButtonFormField<int>(
                key: const Key('ftp_tls_cert_dropdown'),
                isExpanded: true,
                initialValue: vm.certificates.any((c) => c.id == _sslTlsCertificateId)
                    ? _sslTlsCertificateId
                    : (vm.certificates.any((c) => c.id == vm.generalConfig.uiCertificateId)
                        ? vm.generalConfig.uiCertificateId
                        : vm.certificates.first.id),
                decoration: InputDecoration(
                  labelText: isZh ? 'FTPS 使用的 TLS 证书' : 'TLS Certificate for FTPS',
                ),
                items: [
                  for (final cert in vm.certificates)
                    DropdownMenuItem<int>(
                      value: cert.id,
                      child: Text(
                        '${cert.name} (#${cert.id})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: vm.isReadOnlySession
                    ? null
                    : (v) => setState(() => _sslTlsCertificateId = v),
              )
            else
              Text(
                isZh
                    ? '未找到可用 TLS 证书，请先在「系统管理 → 安全与认证」创建或导入证书后再启用 FTPS。'
                    : 'No TLS certificates found. Create or import a certificate under System → Security before enabling FTPS.',
                style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
              ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('ftp_config_save_btn'),
              onPressed: (vm.isReadOnlySession ||
                      vm.isBusy ||
                      (_tls && vm.certificates.isEmpty && _sslTlsCertificateId == null))
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(isZh ? '预览并保存 FTP 配置' : 'Preview & Save FTP'),
            ),
          ),
        ],
      ),
    );
  }
}
