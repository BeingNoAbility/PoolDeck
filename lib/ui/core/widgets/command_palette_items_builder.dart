part of 'command_palette_dialog.dart';

extension _PoolDeckCommandPaletteItems on _PoolDeckCommandPaletteState {
  List<_CommandItem> _buildStaticNavItems(AppLocalizations l10n) => [
        _CommandItem(
          id: 'overview',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavOverviewTitle,
          subtitle: l10n.cmdNavOverviewSub,
          keywords: l10n.cmdNavOverviewKw,
          icon: Icons.dashboard_rounded,
          route: '/overview',
        ),
        _CommandItem(
          id: 'storage_pools',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavPoolsTitle,
          subtitle: l10n.cmdNavPoolsSub,
          keywords: l10n.cmdNavPoolsKw,
          icon: Icons.storage_rounded,
          route: '/storage',
        ),
        _CommandItem(
          id: 'storage_datasets',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavDatasetsTitle,
          subtitle: l10n.cmdNavDatasetsSub,
          keywords: l10n.cmdNavDatasetsKw,
          icon: Icons.account_tree_outlined,
          route: '/storage?tab=datasets',
          requiresProMode: true,
        ),
        _CommandItem(
          id: 'storage_backup',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavBackupTitle,
          subtitle: l10n.cmdNavBackupSub,
          keywords: l10n.cmdNavBackupKw,
          icon: Icons.verified_user_outlined,
          route: '/storage?tab=protection',
        ),
        _CommandItem(
          id: 'smart_tests',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavSmartTitle,
          subtitle: l10n.cmdNavSmartSub,
          keywords: l10n.cmdNavSmartKw,
          icon: Icons.monitor_heart_outlined,
          route: '/storage',
          requiresProMode: true,
        ),
        _CommandItem(
          id: 'spaces_smb',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavSpacesTitle,
          subtitle: l10n.cmdNavSpacesSub,
          keywords: l10n.cmdNavSpacesKw,
          icon: Icons.folder_shared_rounded,
          route: '/spaces',
        ),
        _CommandItem(
          id: 'spaces_accounts',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavAccountsTitle,
          subtitle: l10n.cmdNavAccountsSub,
          keywords: l10n.cmdNavAccountsKw,
          icon: Icons.people_outline_rounded,
          route: '/spaces?tab=accounts',
        ),
        _CommandItem(
          id: 'spaces_nfs',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavNfsTitle,
          subtitle: l10n.cmdNavNfsSub,
          keywords: l10n.cmdNavNfsKw,
          icon: Icons.lan_outlined,
          route: '/spaces?tab=nfs',
          requiresProMode: true,
        ),
        _CommandItem(
          id: 'apps_installed',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavAppsTitle,
          subtitle: l10n.cmdNavAppsSub,
          keywords: l10n.cmdNavAppsKw,
          icon: Icons.cloud_done_rounded,
          route: '/apps',
        ),
        _CommandItem(
          id: 'apps_vms',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavVmsTitle,
          subtitle: l10n.cmdNavVmsSub,
          keywords: l10n.cmdNavVmsKw,
          icon: Icons.computer_rounded,
          route: '/virtualization',
          requiresProMode: true,
        ),
        _CommandItem(
          id: 'sys_notifications',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavNotifTitle,
          subtitle: l10n.cmdNavNotifSub,
          keywords: l10n.cmdNavNotifKw,
          icon: Icons.notifications_active_outlined,
          route: '/system?tab=notifications',
        ),
        _CommandItem(
          id: 'sys_audit',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavAuditTitle,
          subtitle: l10n.cmdNavAuditSub,
          keywords: l10n.cmdNavAuditKw,
          icon: Icons.shield_outlined,
          route: '/system?tab=audit',
        ),
        _CommandItem(
          id: 'sys_services',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavServicesTitle,
          subtitle: l10n.cmdNavServicesSub,
          keywords: l10n.cmdNavServicesKw,
          icon: Icons.miscellaneous_services_outlined,
          route: '/system?tab=services',
          requiresProMode: true,
        ),
        _CommandItem(
          id: 'sys_network',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavNetworkTitle,
          subtitle: l10n.cmdNavNetworkSub,
          keywords: l10n.cmdNavNetworkKw,
          icon: Icons.lan_outlined,
          route: '/system?tab=network',
        ),
        _CommandItem(
          id: 'sys_automation',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavAutoTitle,
          subtitle: l10n.cmdNavAutoSub,
          keywords: l10n.cmdNavAutoKw,
          icon: Icons.schedule_rounded,
          route: '/system?tab=automation',
          requiresProMode: true,
        ),
        _CommandItem(
          id: 'sys_security',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavSecurityTitle,
          subtitle: l10n.cmdNavSecuritySub,
          keywords: l10n.cmdNavSecurityKw,
          icon: Icons.verified_user_rounded,
          route: '/system?tab=security',
        ),
        _CommandItem(
          id: 'sys_general',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavGeneralTitle,
          subtitle: l10n.cmdNavGeneralSub,
          keywords: l10n.cmdNavGeneralKw,
          icon: Icons.tune_rounded,
          route: '/system?tab=general',
          requiresProMode: true,
        ),
        _CommandItem(
          id: 'settings_client',
          group: _CommandGroup.navigation,
          title: l10n.cmdNavSettingsTitle,
          subtitle: l10n.cmdNavSettingsSub,
          keywords: l10n.cmdNavSettingsKw,
          icon: Icons.settings_rounded,
          route: '/settings',
        ),
      ];


  List<_CommandItem> _buildAllItems(BuildContext context, AppLocalizations l10n) {
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    final conn = Provider.of<ConnectionViewModel?>(context, listen: false);
    final ops = Provider.of<SystemOpsViewModel?>(context, listen: false);
    final net = Provider.of<NetworkAndAutomationViewModel?>(context, listen: false);
    final virt = Provider.of<VirtualizationViewModel?>(context, listen: false);
    final snap = dash?.snapshot;

    final items = <_CommandItem>[];
    if (snap != null) _appendSnapshotAssets(items, snap, l10n);
    _appendVirtNetOpsAssets(items, virt: virt, net: net, ops: ops, l10n: l10n);
    _appendQuickActions(
      items,
      dash: dash,
      conn: conn,
      ops: ops,
      snap: snap,
      l10n: l10n,
    );
    items.addAll(_buildStaticNavItems(l10n));
    return items;
  }

  void _appendSnapshotAssets(
    List<_CommandItem> items,
    DashboardSnapshot snap,
    AppLocalizations l10n,
  ) {
      for (final pool in snap.pools) {
        final name = pool.dto.name;
        final pct = '${(pool.usedRatio * 100).round()}';
        items.add(
          _CommandItem(
            id: 'asset_pool_$name',
            group: _CommandGroup.assets,
            title: l10n.cmdAssetPoolTitle(name),
            subtitle: l10n.cmdAssetPoolSub(pool.dto.status, pct),
            keywords: l10n.cmdAssetPoolKw(name, pool.dto.status),
            icon: Icons.storage_rounded,
            route: '/storage?pool=${Uri.encodeQueryComponent(name)}',
          ),
        );
      }
      for (final disk in snap.physicalDisks.where((d) => !d.isPhantomZeroSize)) {
        final poolLabel = (disk.pool != null && disk.pool!.isNotEmpty)
            ? disk.pool!
            : l10n.cmdDiskUnused;
        final tempLabel =
            disk.temperatureCelsius != null ? ' · ${disk.temperatureCelsius}°C' : '';
        final sizeLabel = disk.sizeBytes > 0
            ? ' · ${PoolDeckFormatters.formatBytes(disk.sizeBytes)}'
            : '';
        final sub = '${disk.model.isNotEmpty ? disk.model : disk.type}$sizeLabel$tempLabel';
        items.add(
          _CommandItem(
            id: 'asset_disk_${disk.name}',
            group: _CommandGroup.assets,
            title: l10n.cmdAssetDiskTitle(disk.name, poolLabel),
            subtitle: sub,
            keywords: l10n.cmdAssetDiskKw(
              '${disk.name} ${disk.model} ${disk.serial} $poolLabel',
            ),
            icon: Icons.disc_full_outlined,
            route: '',
            customExecute: (rootCtx) async {
              showDriveHardwareDetailModal(
                rootCtx,
                deviceName: disk.name,
                disk: disk,
                roleLabel: poolLabel,
                status: 'ONLINE',
                showIoErrors: false,
              );
            },
          ),
        );
      }
      for (final share in snap.allSmbShares) {
        items.add(
          _CommandItem(
            id: 'asset_share_${share.id}',
            group: _CommandGroup.assets,
            title: l10n.cmdAssetShareTitle(share.name),
            subtitle: share.path,
            keywords: l10n.cmdAssetShareKw('${share.name} ${share.path}'),
            icon: Icons.folder_shared_rounded,
            route: '/spaces?share=${Uri.encodeQueryComponent(share.name)}',
          ),
        );
      }
      for (final app in snap.installedApps) {
        items.add(
          _CommandItem(
            id: 'asset_app_${app.name}',
            group: _CommandGroup.assets,
            title: l10n.cmdAssetAppTitle(app.name),
            subtitle:
                '${app.state}${app.upgradeAvailable ? l10n.cmdAssetAppUpgradeTag : ''}',
            keywords: l10n.cmdAssetAppKw('${app.name} ${app.state}'),
            icon: Icons.apps_rounded,
            route: '/apps?app=${Uri.encodeQueryComponent(app.name)}',
          ),
        );
      }
  }

  void _appendVirtNetOpsAssets(
    List<_CommandItem> items, {
    required VirtualizationViewModel? virt,
    required NetworkAndAutomationViewModel? net,
    required SystemOpsViewModel? ops,
    required AppLocalizations l10n,
  }) {
    if (virt != null) {
      for (final vmItem in virt.vms) {
        items.add(
          _CommandItem(
            id: 'asset_vm_${vmItem.id}',
            group: _CommandGroup.assets,
            title: l10n.cmdAssetVmTitle(vmItem.name),
            subtitle: '${vmItem.status} · ${vmItem.vcpus} vCPU / ${vmItem.memoryMiB} MiB',
            keywords: l10n.cmdAssetVmKw('${vmItem.name} ${vmItem.status}'),
            icon: Icons.computer_rounded,
            route: '/virtualization?vm=${Uri.encodeQueryComponent(vmItem.name)}',
          ),
        );
      }
      for (final lxc in virt.lxcContainers) {
        items.add(
          _CommandItem(
            id: 'asset_lxc_${lxc.name}',
            group: _CommandGroup.assets,
            title: l10n.cmdAssetLxcTitle(lxc.name),
            subtitle: lxc.status,
            keywords: l10n.cmdAssetLxcKw('${lxc.name} ${lxc.status}'),
            icon: Icons.view_in_ar_rounded,
            route: '/virtualization?vm=${Uri.encodeQueryComponent(lxc.name)}',
          ),
        );
      }
    }
    if (net != null) {
      for (final nic in net.interfaces) {
        final ips = nic.displayIps.isEmpty ? 'DHCP' : nic.displayIps.join(', ');
        items.add(
          _CommandItem(
            id: 'asset_nic_${nic.id}',
            group: _CommandGroup.assets,
            title: l10n.cmdAssetNicTitle(nic.name),
            subtitle: '${nic.type} · $ips',
            keywords: l10n.cmdAssetNicKw('${nic.name} ${nic.type} $ips'),
            icon: nic.isBridge
                ? Icons.device_hub_rounded
                : Icons.settings_ethernet_rounded,
            route: '/system?tab=network&nic=${Uri.encodeQueryComponent(nic.name)}',
          ),
        );
      }
    }
    if (ops != null) {
      for (final svc in ops.services.where(
        (s) => const {'cifs', 'ssh', 'nfs', 'ups', 'ftp'}.contains(s.service),
      )) {
        items.add(
          _CommandItem(
            id: 'asset_svc_${svc.service}',
            group: _CommandGroup.assets,
            title: l10n.cmdAssetSvcTitle(svc.service.toUpperCase()),
            subtitle: svc.isRunning ? l10n.wireAppStateRunning : l10n.wireAppStateStopped,
            keywords: l10n.cmdAssetSvcKw(svc.service),
            icon: Icons.miscellaneous_services_rounded,
            route: '/system?tab=services',
          ),
        );
      }
    }

  }

  void _appendQuickActions(
    List<_CommandItem> items, {
    required DashboardViewModel? dash,
    required ConnectionViewModel? conn,
    required SystemOpsViewModel? ops,
    required DashboardSnapshot? snap,
    required AppLocalizations l10n,
  }) {
    items.add(
      _CommandItem(
        id: 'care_pack',
        group: _CommandGroup.actions,
        title: l10n.cmdActCareTitle,
        subtitle: l10n.cmdActCareSub,
        keywords: l10n.cmdActCareKw,
        icon: Icons.auto_fix_high_rounded,
        route: '/overview',
        actionId: 'open_care_pack',
      ),
    );
    if (dash != null) {
      items.add(
        _CommandItem(
          id: 'action_refresh_all',
          group: _CommandGroup.actions,
          title: l10n.cmdActRefreshTitle,
          subtitle: l10n.cmdActRefreshSub,
          keywords: l10n.cmdActRefreshKw,
          icon: Icons.refresh_rounded,
          route: '',
          customExecute: (_) async {
            unawaited(dash.refresh(forceRefresh: true));
          },
        ),
      );
    }
    _appendSessionAndServiceQuickActions(
      items,
      conn: conn,
      ops: ops,
      snap: snap,
      l10n: l10n,
    );
    items.addAll([
      _CommandItem(
        id: 'action_open_activity_center',
        group: _CommandGroup.actions,
        title: l10n.cmdActActivityTitle,
        subtitle: l10n.cmdActActivitySub,
        keywords: l10n.cmdActActivityKw,
        icon: Icons.notifications_active_outlined,
        route: '',
        customExecute: (rootCtx) async {
          await GlobalActivityCenterSheet.show(rootCtx, initialTab: 0);
        },
      ),
      _CommandItem(
        id: 'action_toggle_theme',
        group: _CommandGroup.actions,
        title: l10n.cmdActThemeTitle,
        subtitle: l10n.cmdActThemeSub,
        keywords: l10n.cmdActThemeKw,
        icon: Icons.dark_mode_outlined,
        route: '',
        customExecute: (rootCtx) async {
          final prefs = rootCtx.read<AppPreferencesViewModel>();
          final brightness = Theme.of(rootCtx).brightness;
          prefs.setThemeMode(
            brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark,
          );
        },
      ),
      if (dash != null && snap != null)
        _CommandItem(
          id: 'action_open_native_webui',
          group: _CommandGroup.actions,
          title: l10n.cmdActWebuiTitle,
          subtitle: snap.endpoint.nativeWebUiUri.toString(),
          keywords: l10n.cmdActWebuiKw,
          icon: Icons.open_in_new_rounded,
          route: '',
          customExecute: (_) async {
            await dash.openNativeWebUi(snap.endpoint.nativeWebUiUri);
          },
        ),
      _CommandItem(
        id: 'toggle_mode',
        group: _CommandGroup.actions,
        title: l10n.cmdActModeTitle,
        subtitle: l10n.cmdActModeSub,
        keywords: l10n.cmdActModeKw,
        icon: Icons.swap_horiz_rounded,
        route: '',
        actionId: 'toggle_workspace_mode',
      ),
    ]);
  }

  void _appendSessionAndServiceQuickActions(
    List<_CommandItem> items, {
    required ConnectionViewModel? conn,
    required SystemOpsViewModel? ops,
    required DashboardSnapshot? snap,
    required AppLocalizations l10n,
  }) {
    final policy = SessionAccessPolicy.of(context, listen: false);
    if (conn != null &&
        conn.isConnected &&
        (!conn.isReadOnlySession || conn.canUnlockFullAdmin)) {
      final locking = !conn.isReadOnlySession;
      items.add(
        _CommandItem(
          id: 'action_toggle_readonly',
          group: _CommandGroup.actions,
          title: locking ? l10n.cmdActLockRoTitle : l10n.cmdActUnlockRoTitle,
          subtitle: locking ? l10n.cmdActLockRoSub : l10n.cmdActUnlockRoSub,
          keywords: l10n.cmdActRoKw,
          icon: locking ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
          route: '',
          customExecute: (rootCtx) async {
            if (locking) {
              await UnlockFullAdminCoordinator.lockToReadOnly(rootCtx);
            } else {
              await UnlockFullAdminCoordinator
                  .unlockWithConfirmationAndBiometrics(rootCtx);
            }
          },
        ),
      );
    }
    if (ops != null && policy.canWrite(const ['service.control'])) {
      final smbSvc = ops.services
          .where((s) => s.service == 'cifs' || s.service == 'smb')
          .firstOrNull;
      if (smbSvc != null) {
        items.add(
          _CommandItem(
            id: 'action_restart_smb',
            group: _CommandGroup.actions,
            title: l10n.cmdActRestartSmbTitle,
            subtitle: l10n.cmdActRestartSmbSub,
            keywords: l10n.cmdActRestartSmbKw,
            icon: Icons.restart_alt_rounded,
            route: '',
            customExecute: (rootCtx) async {
              await PoolDeckActionRunner.of(rootCtx).runOperationAction<void>(
                rootCtx,
                operation: ops.repository.restartServiceOp(service: smbSvc),
                execute: (op) => ops.executeOperation(op, reloadServices: true),
                successMessage: AppLocalizations.of(rootCtx).cmdActRestartSmbOk,
              );
            },
          ),
        );
      }
    }
    if (snap != null &&
        snap.pools.isNotEmpty &&
        policy.canWrite(const ['pool.scrub'])) {
      final firstPool = snap.pools.first.dto.name;
      items.add(
        _CommandItem(
          id: 'action_scrub_pool',
          group: _CommandGroup.actions,
          title: l10n.cmdActScrubTitle(firstPool),
          subtitle: l10n.cmdActScrubSub,
          keywords: l10n.cmdActScrubKw(firstPool),
          icon: Icons.health_and_safety_outlined,
          route: '/storage?pool=${Uri.encodeQueryComponent(firstPool)}',
        ),
      );
    }
  }

}
