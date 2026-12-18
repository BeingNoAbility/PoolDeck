part of 'config_audit_use_case.dart';

extension _ConfigAuditBaselineChecklist on ConfigAuditUseCase {
  List<ConfigDiffItem> _evaluateBaselineChecklistImpl(
    ConfigAuditSnapshot current, {
    required bool updateCheckPending,
  }) {
    final checks = <ConfigDiffItem>[];
    _addStorageBaselineChecks(checks, current);
    _addProtectionBaselineChecks(checks, current);
    _addSecurityNetworkChecks(checks, current);
    _addSecurityAuthAndUpdateChecks(
      checks,
      current,
      updateCheckPending: updateCheckPending,
    );
    _addRuntimeBaselineChecks(checks, current);
    return checks;
  }

  void _addStorageBaselineChecks(
    List<ConfigDiffItem> checks,
    ConfigAuditSnapshot current,
  ) {
    final hasNoPools = current.poolSummaries.isEmpty;

    // ──────────────── 1. Storage & Hardware Health (storage) ────────────────

    checks.add(
      ConfigDiffItem(
        section: 'pools',
        domain: 'storage',
        targetKey: 'baseline:redundancy',
        title: 'Storage Pool Redundancy',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckStoragePoolRedundancy),
        changeType: (hasNoPools || current.hasStripePool)
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        summaryValue: (hasNoPools ? 'No pools' : (current.hasStripePool ? 'STRIPE pool' : '${current.poolSummaries.length} protected')),
          summaryMessage: (hasNoPools ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckNoPools) : (current.hasStripePool ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckStripePool) : LocalizedMessage(ConfigAuditL10nKey.auditCheckProtected, {'p0': (current.poolSummaries.length).toString()}))),
        beforeValue: 'Recommended: Mirror / RAIDZ1 / RAIDZ2 redundancy',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedMirrorRaidz1Raidz2Redunda),
        afterValue: (hasNoPools ? 'No storage pool created yet' : (current.hasStripePool ? 'Zero-redundancy STRIPE pool detected' : '${current.poolSummaries.length} pool(s) protected')),
          afterMessage: (hasNoPools ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckNoStoragePoolCreatedYet) : (current.hasStripePool ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckZeroRedundancyStripePoolDetected) : LocalizedMessage(ConfigAuditL10nKey.auditCheckPoolSProtected, {'p0': (current.poolSummaries.length).toString()}))),
        recommendedRoute: '/storage',
      ),
    );

    if (!hasNoPools) {
      final hasHigh = current.highUsagePools.isNotEmpty;
      checks.add(
        ConfigDiffItem(
          section: 'pools',
          domain: 'storage',
          targetKey: 'baseline:pool_capacity',
          title: 'ZFS Pool Capacity Headroom (< 80%)',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckZfsPoolCapacityHeadroom80),
          changeType: hasHigh
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: (hasHigh ? current.highUsagePools.first : 'Healthy'),
          summaryMessage: (hasHigh ? LocalizedMessage.literal(current.highUsagePools.first) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckHealthy)),
          details: current.highUsagePools,
          beforeValue: 'Recommended: Keep ZFS pool usage below 80% to avoid fragmentation & write slowdown',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedKeepZfsPoolUsage),
          afterValue: (hasHigh ? 'Pools over 80%: ${current.highUsagePools.join(', ')}' : 'All storage pools have healthy capacity headroom (< 80%)'),
          afterMessage: (hasHigh ? LocalizedMessage(ConfigAuditL10nKey.auditCheckPoolsOver80, {'p0': current.highUsagePools.join(', ')}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckAllStoragePoolsHaveHealthy)),
          recommendedRoute: '/storage',
        ),
      );

      if (current.scrubEnabledPoolCount != null) {
        final scrubOk =
            current.scrubEnabledPoolCount! >= current.poolSummaries.length;
        checks.add(
          ConfigDiffItem(
            section: 'pools',
            domain: 'storage',
            targetKey: 'baseline:scrub',
            title: 'Scheduled ZFS Pool Scrub',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckScheduledZfsPoolScrub),
            changeType: scrubOk
                ? ConfigDiffType.baselineOk
                : ConfigDiffType.baselineWarning,
            summaryValue: '${current.scrubEnabledPoolCount}/${current.poolSummaries.length} pools',
          summaryMessage: LocalizedMessage(ConfigAuditL10nKey.auditCheckPools, {'p0': (current.scrubEnabledPoolCount).toString(), 'p1': (current.poolSummaries.length).toString()}),
            beforeValue: 'Recommended: Periodic scrub enabled on every storage pool',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedPeriodicScrubEnabledOn),
            afterValue: (scrubOk ? 'Enabled on all ${current.scrubEnabledPoolCount} pool(s)' : 'Only ${current.scrubEnabledPoolCount}/${current.poolSummaries.length} pool(s) have a scrub schedule'),
          afterMessage: (scrubOk ? LocalizedMessage(ConfigAuditL10nKey.auditCheckEnabledOnAllPoolS, {'p0': (current.scrubEnabledPoolCount).toString()}) : LocalizedMessage(ConfigAuditL10nKey.auditCheckOnlyPoolSHaveA, {'p0': (current.scrubEnabledPoolCount).toString(), 'p1': (current.poolSummaries.length).toString()})),
            recommendedRoute: '/storage',
          ),
        );
      }

      final diskIssues = <String>[
        ...current.ioErrorPools,
        ...current.hotDisks,
      ];
      checks.add(
        ConfigDiffItem(
          section: 'pools',
          domain: 'storage',
          targetKey: 'baseline:disk_health',
          title: 'Drive Thermals & ZFS I/O Errors',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckDriveThermalsZfsIO),
          changeType: diskIssues.isEmpty
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          summaryValue: (diskIssues.isEmpty ? '0 issues' : '${diskIssues.length} issue(s)'),
          summaryMessage: (diskIssues.isEmpty ? const LocalizedMessage(ConfigAuditL10nKey.auditCheck0Issues) : LocalizedMessage(ConfigAuditL10nKey.auditCheckIssueS, {'p0': (diskIssues.length).toString()})),
          details: diskIssues,
          beforeValue: 'Recommended: Drive temperatures < 50°C and zero ZFS read/write/checksum errors',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedDriveTemperatures50C),
          afterValue: (diskIssues.isEmpty ? 'All drives cool with 0 I/O errors' : diskIssues.join('；')),
          afterMessage: (diskIssues.isEmpty ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckAllDrivesCoolWith0) : LocalizedMessage.literal(diskIssues.join('；'))),
          recommendedRoute: '/storage',
        ),
      );
    }

    if (current.encryptedDatasetCount > 0) {
      checks.add(
        ConfigDiffItem(
          section: 'spaces',
          domain: 'storage',
          targetKey: 'baseline:encryption_keys',
          title: 'Encrypted Dataset Key Backup',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckEncryptedDatasetKeyBackup),
          changeType: ConfigDiffType.baselineOk,
          summaryValue: '${current.encryptedDatasetCount} encrypted',
          summaryMessage: LocalizedMessage(ConfigAuditL10nKey.auditCheckEncrypted, {'p0': (current.encryptedDatasetCount).toString()}),
          beforeValue: 'Reminder: Export & store ZFS encryption keys offline via Config Vault',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckReminderExportStoreZfsEncryption),
          afterValue: 'Detected ${current.encryptedDatasetCount} encrypted dataset(s); keep an offline key backup',
          afterMessage: LocalizedMessage(ConfigAuditL10nKey.auditCheckDetectedEncryptedDatasetSKeep, {'p0': (current.encryptedDatasetCount).toString()}),
          recommendedRoute: '/system?tab=audit',
        ),
      );
    }

    // ──────────────── 2. Data Protection & DR (protection) ────────────────
  }

  void _addProtectionBaselineChecks(
    List<ConfigDiffItem> checks,
    ConfigAuditSnapshot current,
  ) {

    final hasAutoSnapshots = current.snapshotTaskSummaries.isNotEmpty;
    final hasUnprotected = current.unprotectedSharedDatasets.isNotEmpty;
    checks.add(
      ConfigDiffItem(
        section: 'snapshots',
        domain: 'protection',
        targetKey: 'baseline:timemachine',
        title: 'Shared Space Auto-Snapshot Coverage',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckSharedSpaceAutoSnapshotCoverage),
        changeType: (hasUnprotected || (current.spaceSummaries.isNotEmpty && !hasAutoSnapshots))
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        summaryValue: (hasUnprotected ? '${current.unprotectedSharedDatasets.length} uncovered' : '${current.snapshotTaskSummaries.length} active'),
          summaryMessage: (hasUnprotected ? LocalizedMessage(ConfigAuditL10nKey.auditCheckUncovered, {'p0': (current.unprotectedSharedDatasets.length).toString()}) : LocalizedMessage(ConfigAuditL10nKey.auditCheckActive, {'p0': (current.snapshotTaskSummaries.length).toString()})),
        details: current.unprotectedSharedDatasets,
        beforeValue: 'Recommended: Every SMB-backed dataset covered by a periodic snapshot schedule',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedEverySmbBackedDataset),
        afterValue: (hasUnprotected ? 'Shared datasets without snapshot schedule: ${current.unprotectedSharedDatasets.join(', ')}' : (hasAutoSnapshots ? 'All shared datasets covered (${current.snapshotTaskSummaries.length} schedule(s))' : 'No automatic snapshot schedules configured')),
          afterMessage: (hasUnprotected ? LocalizedMessage(ConfigAuditL10nKey.auditCheckSharedDatasetsWithoutSnapshotSchedul, {'p0': current.unprotectedSharedDatasets.join(', ')}) : (hasAutoSnapshots ? LocalizedMessage(ConfigAuditL10nKey.auditCheckAllSharedDatasetsCoveredSchedule, {'p0': (current.snapshotTaskSummaries.length).toString()}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNoAutomaticSnapshotSchedulesConfigur))),
        recommendedRoute: '/spaces',
      ),
    );

    if (current.failedReplications.isNotEmpty || current.failedCloudSyncs.isNotEmpty) {
      final failed = [
        ...current.failedReplications.map((r) => 'Replication: $r'),
        ...current.failedCloudSyncs.map((c) => 'CloudSync: $c'),
      ];
      checks.add(
        ConfigDiffItem(
          section: 'snapshots',
          domain: 'protection',
          targetKey: 'baseline:offsite_jobs',
          title: 'ZFS Replication & Cloud Sync Jobs',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckZfsReplicationCloudSyncJobs),
          changeType: ConfigDiffType.baselineWarning,
          summaryValue: '${failed.length} failed',
          summaryMessage: LocalizedMessage(ConfigAuditL10nKey.auditCheckFailed, {'p0': (failed.length).toString()}),
          details: failed,
          beforeValue: 'Recommended: Keep offsite replication & cloud sync tasks passing',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedKeepOffsiteReplicationClo),
          afterValue: failed.join('；'),
          recommendedRoute: '/storage?tab=protection',
        ),
      );
    }

    checks.add(
      ConfigDiffItem(
        section: 'system',
        domain: 'protection',
        targetKey: 'baseline:ups',
        title: 'UPS Battery Power Protection',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckUpsBatteryPowerProtection),
        changeType: current.upsConfigured
            ? ConfigDiffType.baselineOk
            : ConfigDiffType.baselineWarning,
        summaryValue: (current.upsConfigured ? 'Active' : 'Not set'),
          summaryMessage: (current.upsConfigured ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckStatusActive) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNotSet)),
        beforeValue: 'Recommended: Configure UPS for clean shutdown during power outages',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedConfigureUpsForClean),
        afterValue: (current.upsConfigured ? 'UPS configured & active' : 'No UPS configured'),
          afterMessage: (current.upsConfigured ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckUpsConfiguredActive) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNoUpsConfigured)),
        recommendedRoute: '/system?tab=services',
      ),
    );

    // ──────────────── 3. Accounts & Network Security (security) ────────────────
  }

  void _addSecurityNetworkChecks(
    List<ConfigDiffItem> checks,
    ConfigAuditSnapshot current,
  ) {

    if (current.activeCertDaysRemaining != null) {
      final days = current.activeCertDaysRemaining!;
      final certWarn = days <= 30;
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:cert_expiry',
          title: 'WebUI TLS Certificate Validity',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckWebuiTlsCertificateValidity),
          changeType: certWarn
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: (days < 0 ? 'Expired ${-days}d ago' : '${days}d left'),
          summaryMessage: (days < 0 ? LocalizedMessage(ConfigAuditL10nKey.auditCheckExpiredDAgo, {'p0': (-days).toString()}) : LocalizedMessage(ConfigAuditL10nKey.auditCheckDLeft, {'p0': (days).toString()})),
          beforeValue: 'Recommended: Renew TLS certificate at least 30 days before expiry (built-in certs do not auto-renew)',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedRenewTlsCertificateAt),
          afterValue: (days < 0 ? 'Certificate "${current.activeCertName ?? 'default'}" expired ${-days} days ago' : 'Certificate "${current.activeCertName ?? 'default'}" valid for $days more days'),
          afterMessage: (days < 0 ? LocalizedMessage(ConfigAuditL10nKey.auditCheckCertificateExpiredDaysAgo, {'p0': (current.activeCertName ?? 'default').toString(), 'p1': (-days).toString()}) : LocalizedMessage(ConfigAuditL10nKey.auditCheckCertificateValidForMoreDays, {'p0': (current.activeCertName ?? 'default').toString(), 'p1': (days).toString()})),
          recommendedRoute: '/system?tab=security',
        ),
      );
    }

    if (current.uiHttpsRedirect != null) {
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:https_redirect',
          title: 'WebUI Force HTTP -> HTTPS Redirect',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckWebuiForceHttpHttpsRedirect),
          changeType: current.uiHttpsRedirect!
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          summaryValue: (current.uiHttpsRedirect! ? 'Enabled' : 'Off'),
          summaryMessage: (current.uiHttpsRedirect! ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckEnabled) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckOff)),
          beforeValue: 'Recommended: Enable HTTP -> HTTPS redirect in System -> General Settings',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedEnableHttpHttpsRedirect),
          afterValue: (current.uiHttpsRedirect! ? 'HTTPS redirect enabled' : 'HTTP -> HTTPS redirect is disabled'),
          afterMessage: (current.uiHttpsRedirect! ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckHttpsRedirectEnabled) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckHttpHttpsRedirectIsDisabled)),
          recommendedRoute: '/system?tab=general',
        ),
      );
    }

    if (current.enabledAlertServiceCount != null) {
      final hasAlerts = current.enabledAlertServiceCount! > 0;
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:alert_channels',
          title: 'Alert Notification Channels',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckAlertNotificationChannels),
          changeType: hasAlerts
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          summaryValue: (hasAlerts ? '${current.enabledAlertServiceCount} active' : 'None'),
          summaryMessage: (hasAlerts ? LocalizedMessage(ConfigAuditL10nKey.auditCheckActiveChannelsCount, {'p0': (current.enabledAlertServiceCount).toString()}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNone)),
          beforeValue: 'Recommended: Enable >= 1 alert service (Email / Telegram / Webhook) so disk failures are never missed',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedEnable1AlertService),
          afterValue: (hasAlerts ? '${current.enabledAlertServiceCount} alert notification service(s) active' : 'No external alert notification service enabled'),
          afterMessage: (hasAlerts ? LocalizedMessage(ConfigAuditL10nKey.auditCheckAlertNotificationServiceSActive, {'p0': (current.enabledAlertServiceCount).toString()}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNoExternalAlertNotificationService)),
          recommendedRoute: '/system?tab=notifications',
        ),
      );
    }

    if (current.hasSmbShares) {
      final hasGuest = current.guestOkShares.isNotEmpty;
      checks.add(
        ConfigDiffItem(
          section: 'spaces',
          domain: 'security',
          targetKey: 'baseline:smb_guest',
          title: 'SMB Anonymous Guest Exposure',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckSmbAnonymousGuestExposure),
          changeType: hasGuest
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: (hasGuest ? '${current.guestOkShares.length} guest-open' : 'Locked'),
          summaryMessage: (hasGuest ? LocalizedMessage(ConfigAuditL10nKey.auditCheckGuestOpen, {'p0': (current.guestOkShares.length).toString()}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckLocked)),
          details: current.guestOkShares,
          beforeValue: 'Recommended: Disable Guest Access on private SMB shares',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedDisableGuestAccessOn),
          afterValue: (hasGuest ? 'Guest-accessible SMB shares: ${current.guestOkShares.join(', ')}' : 'All SMB shares require authentication'),
          afterMessage: (hasGuest ? LocalizedMessage(ConfigAuditL10nKey.auditCheckGuestAccessibleSmbShares, {'p0': current.guestOkShares.join(', ')}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckAllSmbSharesRequireAuthentication)),
          recommendedRoute: '/spaces',
        ),
      );
    }

    if (current.unrestrictedNfsShares.isNotEmpty) {
      checks.add(
        ConfigDiffItem(
          section: 'nfs',
          domain: 'security',
          targetKey: 'baseline:nfs_unrestricted',
          title: 'Unrestricted NFS Exports',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckUnrestrictedNfsExports),
          changeType: ConfigDiffType.baselineWarning,
          summaryValue: '${current.unrestrictedNfsShares.length} unrestricted',
          summaryMessage: LocalizedMessage(ConfigAuditL10nKey.auditCheckUnrestricted, {'p0': (current.unrestrictedNfsShares.length).toString()}),
          details: current.unrestrictedNfsShares,
          beforeValue: 'Recommended: Restrict NFS exports by authorized networks or hosts',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedRestrictNfsExportsBy),
          afterValue: 'NFS exports with no network/host restriction: ${current.unrestrictedNfsShares.join(', ')}',
          afterMessage: LocalizedMessage(ConfigAuditL10nKey.auditCheckNfsExportsWithNoNetwork, {'p0': current.unrestrictedNfsShares.join(', ')}),
          recommendedRoute: '/spaces?tab=nfs',
        ),
      );
    }

  }

  void _addSecurityAuthAndUpdateChecks(
    List<ConfigDiffItem> checks,
    ConfigAuditSnapshot current, {
    required bool updateCheckPending,
  }) {
    if (current.twoFactorEnabled != null) {
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:2fa',
          title: 'Admin Two-Factor Auth (2FA)',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckAdminTwoFactorAuth2fa),
          changeType: current.twoFactorEnabled!
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          summaryValue: (current.twoFactorEnabled! ? 'Enabled' : 'Disabled'),
          summaryMessage: (current.twoFactorEnabled! ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckEnabled) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckDisabled)),
          beforeValue: 'Recommended: Enable global 2FA (TOTP) for administrators',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedEnableGlobal2faTotp),
          afterValue: (current.twoFactorEnabled! ? 'Enabled globally on TrueNAS' : 'Disabled (enable in System Ops > 2FA & Security)'),
          afterMessage: (current.twoFactorEnabled! ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckEnabledGloballyOnTruenas) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckDisabledEnableInSystemOps)),
          recommendedRoute: '/system?tab=security',
        ),
      );
    }

    final sshStatus = current.serviceSummaries['ssh'] ?? '';
    final sshRunning = sshStatus.startsWith('RUNNING');
    if (sshRunning &&
        (current.sshPasswordAuthEnabled != null ||
            current.sshRootLoginEnabled != null)) {
      final sshWeak = (current.sshPasswordAuthEnabled ?? false) ||
          (current.sshRootLoginEnabled ?? false);
      final reasons = <String>[
        if (current.sshPasswordAuthEnabled == true) 'Password auth enabled',
        if (current.sshRootLoginEnabled == true) 'Root SSH login enabled',
      ];
      final sshAfterMsg = (current.sshPasswordAuthEnabled == true &&
              current.sshRootLoginEnabled == true)
          ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckSshWeakBoth)
          : (current.sshPasswordAuthEnabled == true
              ? const LocalizedMessage(
                  ConfigAuditL10nKey.auditCheckSshWeakPasswordOnly,
                )
              : const LocalizedMessage(
                  ConfigAuditL10nKey.auditCheckSshWeakRootOnly,
                ));
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:ssh',
          title: 'SSH Key-Only & No-Root Hardening',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckSshKeyOnlyNoRoot),
          changeType: sshWeak
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: (sshWeak ? 'Needs hardening' : 'Hardened'),
          summaryMessage: (sshWeak ? LocalizedMessage(ConfigAuditL10nKey.auditCheckNeedsHardening, {'p0': (reasons.length).toString()}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckHardened)),
          details: reasons,
          beforeValue: 'Recommended: Disable SSH password auth & direct root login (keys only)',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedDisableSshPasswordAuth),
          afterValue: sshWeak
              ? reasons.join('; ')
              : 'SSH password auth & root login disabled',
          afterMessage: sshWeak
              ? sshAfterMsg
              : const LocalizedMessage(
                  ConfigAuditL10nKey.auditCheckSshPasswordAuthRootLogin,
                ),
          recommendedRoute: '/system?tab=services',
        ),
      );
    }

    checks.add(
      ConfigDiffItem(
        section: 'system',
        domain: 'security',
        targetKey: 'baseline:updates',
        title: 'Official TrueNAS Updates',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckOfficialTruenasUpdates),
        changeType: current.updateAvailableVersion != null
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        summaryValue: (current.updateAvailableVersion != null ? current.updateAvailableVersion! : (updateCheckPending ? 'Checking…' : 'Up to date')),
          summaryMessage: (current.updateAvailableVersion != null ? LocalizedMessage.literal(current.updateAvailableVersion!) : (updateCheckPending ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckChecking) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckUpToDate))),
        beforeValue: 'Recommended: Keep TrueNAS on the latest official stable release',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedKeepTruenasOnThe),
        afterValue: (current.updateAvailableVersion != null ? 'Update available: ${current.updateAvailableVersion}' : (updateCheckPending ? 'Checking for official updates…' : 'Up to date (${current.truenasVersion})')),
          afterMessage: (current.updateAvailableVersion != null ? LocalizedMessage(ConfigAuditL10nKey.auditCheckUpdateAvailable, {'p0': (current.updateAvailableVersion).toString()}) : (updateCheckPending ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckCheckingForOfficialUpdates) : LocalizedMessage(ConfigAuditL10nKey.auditCheckUpToDateVersion, {'p0': (current.truenasVersion).toString()}))),
        recommendedRoute: '/overview',
      ),
    );

    // ──────────────── 4. Apps & Virtualization Runtime (runtime) ────────────────
  }

  void _addRuntimeBaselineChecks(
    List<ConfigDiffItem> checks,
    ConfigAuditSnapshot current,
  ) {

    _addRuntimeWorkloadsChecks(checks, current);
    _addRuntimeConnectivityChecks(checks, current);
  }

  void _addRuntimeWorkloadsChecks(
    List<ConfigDiffItem> checks,
    ConfigAuditSnapshot current,
  ) {
    if (current.appSummaries.isNotEmpty) {
      final hasCrashed = current.crashedAppNames.isNotEmpty;
      final hasLatest = current.latestTagApps.isNotEmpty;
      final details = <String>[
        for (final c in current.crashedAppNames) 'Crashed: $c',
        for (final l in current.latestTagApps) 'Unpinned :latest image: $l',
      ];
      final detailMessages = <LocalizedMessage>[
        for (final c in current.crashedAppNames)
          LocalizedMessage(ConfigAuditL10nKey.auditCheckAppCrashedDetail, {'p0': c}),
        for (final l in current.latestTagApps)
          LocalizedMessage(ConfigAuditL10nKey.auditCheckAppLatestDetail, {'p0': l}),
      ];
      checks.add(
        ConfigDiffItem(
          section: 'apps',
          domain: 'runtime',
          targetKey: 'baseline:apps_runtime',
          title: 'Docker Apps Health & Image Pinning',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckDockerAppsHealthImagePinning),
          changeType: (hasCrashed || hasLatest)
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: (hasCrashed ? '${current.crashedAppNames.length} crashed' : (hasLatest ? '${current.latestTagApps.length} :latest' : '${current.appSummaries.length} healthy')),
          summaryMessage: (hasCrashed ? LocalizedMessage(ConfigAuditL10nKey.auditCheckCrashed, {'p0': (current.crashedAppNames.length).toString()}) : (hasLatest ? LocalizedMessage(ConfigAuditL10nKey.auditCheckLatest, {'p0': (current.latestTagApps.length).toString()}) : LocalizedMessage(ConfigAuditL10nKey.auditCheckHealthyAppsCount, {'p0': (current.appSummaries.length).toString()}))),
          details: details,
          detailMessages: detailMessages,
          beforeValue: 'Recommended: Zero CRASHED containers and pinned image tags instead of :latest in custom Compose apps',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedZeroCrashedContainersAnd),
          afterValue: (details.isEmpty ? 'All ${current.appSummaries.length} apps healthy with pinned tags' : '${details.length} app runtime / image-pinning finding(s)'),
          afterMessage: (details.isEmpty ? LocalizedMessage(ConfigAuditL10nKey.auditCheckAllAppsHealthyWithPinned, {'p0': (current.appSummaries.length).toString()}) : LocalizedMessage(ConfigAuditL10nKey.auditCheckAppRuntimeImagePinningFinding, {'p0': (details.length).toString()})),
          recommendedRoute: '/apps',
        ),
      );
    }

    if (current.vmSummaries.isNotEmpty) {
      final hasVmErr = current.errorVmNames.isNotEmpty;
      checks.add(
        ConfigDiffItem(
          section: 'vms',
          domain: 'runtime',
          targetKey: 'baseline:vm_health',
          title: 'KVM Virtual Machines Health',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckKvmVirtualMachinesHealth),
          changeType: hasVmErr
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: (hasVmErr ? '${current.errorVmNames.length} error' : '${current.vmSummaries.length} healthy'),
          summaryMessage: (hasVmErr ? LocalizedMessage(ConfigAuditL10nKey.auditCheckError, {'p0': (current.errorVmNames.length).toString()}) : LocalizedMessage(ConfigAuditL10nKey.auditCheckHealthyVmsCount, {'p0': (current.vmSummaries.length).toString()})),
          details: current.errorVmNames,
          beforeValue: 'Recommended: Review VMs reporting ERROR (often PCIe/USB passthrough changes on stopped VMs)',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedReviewVmsReportingError),
          afterValue: (hasVmErr ? 'VMs reporting ERROR: ${current.errorVmNames.join(', ')}' : 'All ${current.vmSummaries.length} VMs normal'),
          afterMessage: (hasVmErr ? LocalizedMessage(ConfigAuditL10nKey.auditCheckVmsReportingError, {'p0': current.errorVmNames.join(', ')}) : LocalizedMessage(ConfigAuditL10nKey.auditCheckAllVmsNormal, {'p0': (current.vmSummaries.length).toString()})),
          recommendedRoute: '/apps?tab=vms',
        ),
      );
    }

  }

  void _addRuntimeConnectivityChecks(
    List<ConfigDiffItem> checks,
    ConfigAuditSnapshot current,
  ) {
    if (current.interfaceSummaries.isNotEmpty) {
      final hasDowngrade = current.downgradedInterfaces.isNotEmpty;
      checks.add(
        ConfigDiffItem(
          section: 'network',
          domain: 'runtime',
          targetKey: 'baseline:nic_speed',
          title: 'Physical NIC Link Speed',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckPhysicalNicLinkSpeed),
          changeType: hasDowngrade
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: (hasDowngrade ? current.downgradedInterfaces.first : 'Full speed'),
          summaryMessage: (hasDowngrade ? LocalizedMessage.literal(current.downgradedInterfaces.first) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckFullSpeed)),
          details: current.downgradedInterfaces,
          beforeValue: 'Recommended: Ensure physical NICs are not downgraded to 100Mbps/10Mbps due to cabling',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedEnsurePhysicalNicsAre),
          afterValue: (hasDowngrade ? 'Potential link-speed downgrade: ${current.downgradedInterfaces.join(', ')}' : 'Active physical interfaces negotiating normally'),
          afterMessage: (hasDowngrade ? LocalizedMessage(ConfigAuditL10nKey.auditCheckPotentialLinkSpeedDowngrade, {'p0': current.downgradedInterfaces.join(', ')}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckActivePhysicalInterfacesNegotiatingN)),
          recommendedRoute: '/system?tab=network',
        ),
      );
    }

    final hasRemote =
        current.remoteHost != null && current.remoteHost!.trim().isNotEmpty;
    final hasDetectedRemoteApp = current.detectedRemoteApps.isNotEmpty;
    checks.add(
      ConfigDiffItem(
        section: 'system',
        domain: 'runtime',
        targetKey: 'baseline:remote',
        title: 'Encrypted Remote Access Endpoint',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckEncryptedRemoteAccessEndpoint),
        changeType: (hasRemote || hasDetectedRemoteApp)
            ? ConfigDiffType.baselineOk
            : ConfigDiffType.baselineWarning,
        summaryValue: (hasRemote ? 'Bound' : (hasDetectedRemoteApp ? 'Detected' : 'Not set')),
          summaryMessage: (hasRemote ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckBound) : (hasDetectedRemoteApp ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckDetected) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNotSet))),
        beforeValue: 'Recommended: Bind a VPN IP or domain (Tailscale / ZeroTier / WireGuard / DDNS)',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedBindAVpnIp),
        afterValue: (hasRemote ? current.remoteHost : (hasDetectedRemoteApp ? 'Detected on NAS (${current.detectedRemoteApps.join(', ')}) — bind remote address in PoolDeck' : 'Not configured yet')),
          afterMessage: (hasRemote ? LocalizedMessage.literal(current.remoteHost ?? '') : (hasDetectedRemoteApp ? LocalizedMessage(ConfigAuditL10nKey.auditCheckDetectedOnNasBindRemote, {'p0': current.detectedRemoteApps.join(', ')}) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNotConfiguredYet))),
        recommendedRoute: '/apps',
      ),
    );

    final cifsStatus = current.serviceSummaries['cifs'] ?? '';
    final smbStoppedWhileUsed =
        current.hasSmbShares && cifsStatus.startsWith('STOPPED');
    if (current.hasSmbShares) {
      checks.add(
        ConfigDiffItem(
          section: 'services',
          domain: 'runtime',
          targetKey: 'baseline:smb',
          title: 'SMB File Sharing Service',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckSmbFileSharingService),
          changeType: smbStoppedWhileUsed
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: (smbStoppedWhileUsed ? 'Stopped' : 'Running'),
          summaryMessage: (smbStoppedWhileUsed ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckStopped) : const LocalizedMessage(ConfigAuditL10nKey.auditCheckRunning)),
          beforeValue: 'Recommended: RUNNING when SMB shares exist',
          beforeMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckRecommendedRunningWhenSmbShares),
          afterValue: (cifsStatus.isEmpty ? 'Unknown' : cifsStatus),
          afterMessage: (cifsStatus.isEmpty ? const LocalizedMessage(ConfigAuditL10nKey.auditCheckUnknown) : LocalizedMessage.literal(cifsStatus)),
          recommendedRoute: '/system?tab=services',
        ),
      );
    }

  }
}
