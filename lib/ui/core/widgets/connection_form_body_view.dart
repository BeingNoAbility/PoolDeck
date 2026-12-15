part of 'connection_form_sheet.dart';

extension _ConnectionFormBodyView on _ConnectionFormBodyState {
  Widget _buildFormBody(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<ConnectionViewModel>();
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final keychainUnavailable = vm.vaultService.isUsingVolatileFallback;

    final effectivePasswordMode = keychainUnavailable
        ? CredentialPersistenceMode.sessionOnly
        : (_readOnlyMode &&
                _passwordPersistence ==
                    CredentialPersistenceMode.issueDeviceApiKey)
            ? CredentialPersistenceMode.sessionOnly
            : _passwordPersistence;

    Widget buildPersistenceOption({
      required CredentialPersistenceMode mode,
      required String title,
      required String subtitle,
      required bool enabled,
    }) {
      final selected = effectivePasswordMode == mode;
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: selected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
              : theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: Key('cred_mode_${mode.name}'),
            borderRadius: BorderRadius.circular(12),
            onTap: enabled
                ? () => _rebuild(() => _passwordPersistence = mode)
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected
                      ? theme.colorScheme.primary.withValues(alpha: 0.55)
                      : colors.cardBorder,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: !enabled
                        ? theme.disabledColor
                        : (selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: enabled ? null : theme.disabledColor,
                          ),
                        ),
                        if (_showPersistenceDetails || !enabled) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: enabled
                                  ? theme.colorScheme.onSurfaceVariant
                                  : theme.disabledColor,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showInlineLanScan) ...[
          PoolDeckCollapsibleCard(
            headerKey: const Key('connection_sheet_mdns_collapsible'),
            embedded: true,
            title: l10n.onboardingDiscoveredServers,
            summaryText: vm.discoveredDevices.isEmpty
                ? (vm.isScanning
                    ? l10n.onboardingScanning
                    : (AppLocalizations.of(context).connTapToScanLocalLan))
                : (AppLocalizations.of(context).connFoundDeviceS((vm.discoveredDevices.length).toString())),
            leadingIcon: Icons.radar_rounded,
            initiallyExpanded: vm.discoveredDevices.isNotEmpty,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: vm.isScanning ? null : vm.startLanScan,
                    icon: vm.isScanning
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.radar_rounded, size: 16),
                    label: Text(l10n.onboardingScanLan),
                  ),
                ),
                const SizedBox(height: 8),
                if (vm.discoveredDevices.isEmpty)
                  Text(
                    vm.isScanning
                        ? l10n.onboardingScanning
                        : l10n.onboardingNoDevicesFound,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: vm.discoveredDevices
                        .map(
                          (d) => ActionChip(
                            avatar: Icon(
                              d.isLikelyTrueNas
                                  ? Icons.verified_rounded
                                  : Icons.router_rounded,
                              size: 16,
                            ),
                            label: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 240),
                              child: Text(
                                '${d.name} (${d.host})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            onPressed: () {
                              final hasCustomPort =
                                  d.port > 0 && d.port != 443 && d.port != 80;
                              final addr = hasCustomPort
                                  ? '${d.host}:${d.port}'
                                  : d.host;
                              _hostCtrl.text = addr;
                              _onHostChanged(addr);
                              if (!Platform.isAndroid || d.recommendedUseTls) {
                                _rebuild(() => _useTls = d.recommendedUseTls);
                              }
                            },
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        if (widget.showAccessModeToggle) ...[
          SegmentedButton<bool>(
            key: const Key('connection_access_mode_toggle'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment<bool>(
                value: false,
                icon: const Icon(Icons.admin_panel_settings_outlined, size: 16),
                label: Text(AppLocalizations.of(context).connFullAdmin),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: Text(AppLocalizations.of(context).vaultReadOnly),
              ),
            ],
            selected: {_readOnlyMode},
            onSelectionChanged: (s) {
              _rebuild(() => _applyReadOnlyMode(s.first));
              widget.onReadOnlyChanged?.call(s.first);
            },
          ),
          const SizedBox(height: 14),
        ],

        TextField(
          key: const Key('connection_host_field'),
          controller: _hostCtrl,
          onChanged: _onHostChanged,
          decoration: InputDecoration(
            labelText: l10n.onboardingHostLabel,
            hintText: l10n.onboardingHostHint,
            prefixIcon: const Icon(Icons.lan_rounded),
          ),
        ),
        const SizedBox(height: 8),
        if (!widget.isCompactMobile &&
            !_showRemoteAndTls &&
            _remoteCtrl.text.trim().isEmpty &&
            _useTls)
          InkWell(
            key: const Key('connection_advanced_endpoint_toggle'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _rebuild(() => _showRemoteAndTls = true),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 15,
                    color: colors.healthy,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).connHttpsEncryptedByDefaultExpand,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          )
        else ...[
          const SizedBox(height: 4),
          TextField(
            key: const Key('connection_remote_field'),
            controller: _remoteCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).connRemoteAddressOptionalVpnIp,
              hintText: AppLocalizations.of(context).connEG100XX,
              prefixIcon: const Icon(Icons.vpn_lock_rounded),
            ),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              l10n.onboardingUseHttps,
              style: theme.textTheme.bodySmall,
            ),
            value: _useTls,
            onChanged: (v) => _rebuild(() => _useTls = v),
          ),
        ],
        const SizedBox(height: 8),

        // Auth method selector (explicitly decoupled from access mode & persistence)
        SegmentedButton<bool>(
          key: const Key('connection_auth_method_toggle'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment<bool>(
              value: false,
              label: Text(l10n.onboardingAuthModePassword),
            ),
            ButtonSegment<bool>(
              value: true,
              label: Text(l10n.onboardingAuthModeApiKey),
            ),
          ],
          selected: {_useApiKey},
          onSelectionChanged: (s) => _rebuild(() => _useApiKey = s.first),
        ),
        const SizedBox(height: 14),

        if (!_useApiKey) ...[
          if (widget.isCompactMobile) ...[
            TextField(
              key: const Key('connection_username_field'),
              controller: _userCtrl,
              decoration: InputDecoration(
                labelText: l10n.onboardingUsernameLabel,
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('mobile_password_field'),
              controller: _passwordCtrl,
              focusNode: _passwordFocusNode,
              obscureText: true,
              onSubmitted: (_) => _submit(vm),
              decoration: InputDecoration(
                labelText: l10n.onboardingPasswordLabel,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
              ),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('connection_username_field'),
                    controller: _userCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.onboardingUsernameLabel,
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('desktop_password_field'),
                    controller: _passwordCtrl,
                    focusNode: _passwordFocusNode,
                    obscureText: true,
                    onSubmitted: (_) => _submit(vm),
                    decoration: InputDecoration(
                      labelText: l10n.onboardingPasswordLabel,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  AppLocalizations.of(context).connCredentialPersistence,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _rebuild(
                  () => _showPersistenceDetails = !_showPersistenceDetails,
                ),
                child: Text(
                  _showPersistenceDetails
                      ? (AppLocalizations.of(context).connHideDetails)
                      : (AppLocalizations.of(context).connCompare),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (!widget.isCompactMobile && !_showPersistenceDetails)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  key: const Key('cred_mode_issueDeviceApiKey'),
                  visualDensity: VisualDensity.compact,
                  selected: effectivePasswordMode ==
                      CredentialPersistenceMode.issueDeviceApiKey,
                  label: Text(
                    AppLocalizations.of(context).connDeviceKeyRec,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onSelected: (!_readOnlyMode && !keychainUnavailable)
                      ? (_) => _rebuild(
                            () => _passwordPersistence =
                                CredentialPersistenceMode.issueDeviceApiKey,
                          )
                      : null,
                ),
                ChoiceChip(
                  key: const Key('cred_mode_savePasswordInKeychain'),
                  visualDensity: VisualDensity.compact,
                  selected: effectivePasswordMode ==
                      CredentialPersistenceMode.savePasswordInKeychain,
                  label: Text(
                    AppLocalizations.of(context).connSavePassword,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onSelected: !keychainUnavailable
                      ? (_) => _rebuild(
                            () => _passwordPersistence =
                                CredentialPersistenceMode.savePasswordInKeychain,
                          )
                      : null,
                ),
                ChoiceChip(
                  key: const Key('cred_mode_sessionOnly'),
                  visualDensity: VisualDensity.compact,
                  selected: effectivePasswordMode ==
                      CredentialPersistenceMode.sessionOnly,
                  label: Text(
                    AppLocalizations.of(context).connSessionOnly,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onSelected: (_) => _rebuild(
                    () => _passwordPersistence =
                        CredentialPersistenceMode.sessionOnly,
                  ),
                ),
              ],
            )
          else ...[
            buildPersistenceOption(
              mode: CredentialPersistenceMode.issueDeviceApiKey,
              enabled: !_readOnlyMode && !keychainUnavailable,
              title: AppLocalizations.of(context).connIssueDeviceApiKeyRecommended,
              subtitle: _readOnlyMode
                  ? (AppLocalizations.of(context).connFullAdminOnlyReadOnly)
                  : (AppLocalizations.of(context).connMintsARevocableDeviceKey),
            ),
            buildPersistenceOption(
              mode: CredentialPersistenceMode.savePasswordInKeychain,
              enabled: !keychainUnavailable,
              title: AppLocalizations.of(context).connSavePasswordInOsKeychain,
              subtitle: keychainUnavailable
                  ? (AppLocalizations.of(context).connOsKeychainUnavailable)
                  : (AppLocalizations.of(context).connEncryptedInOsKeychainWithout),
            ),
            buildPersistenceOption(
              mode: CredentialPersistenceMode.sessionOnly,
              enabled: true,
              title: AppLocalizations.of(context).connThisSessionOnlyDoNot,
              subtitle: AppLocalizations.of(context).connKeptInMemoryForBackground,
            ),
          ],
          const SizedBox(height: 2),
          Text(
            effectivePasswordMode ==
                    CredentialPersistenceMode.issueDeviceApiKey
                ? l10n.onboardingPasswordNote
                : (effectivePasswordMode ==
                        CredentialPersistenceMode.savePasswordInKeychain
                    ? (AppLocalizations.of(context).connActivePolicyPasswordEncryptedIn)
                    : (AppLocalizations.of(context).connActivePolicyInMemorySession)),
            key: Key(
              widget.isCompactMobile
                  ? 'mobile_onboarding_password_mode_note'
                  : 'onboarding_password_mode_note',
            ),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ] else ...[
          TextField(
            key: const Key('connection_apikey_field'),
            controller: _apiKeyCtrl,
            onSubmitted: (_) => _submit(vm),
            decoration: InputDecoration(
              labelText: l10n.onboardingApiKeyLabel,
              hintText: l10n.onboardingApiKeyHint,
              prefixIcon: const Icon(Icons.key_rounded),
            ),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            key: const Key('api_key_remember_switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              AppLocalizations.of(context).connRememberThisApiKeyIn,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              keychainUnavailable
                  ? (AppLocalizations.of(context).connOsKeychainUnavailableSessionOnly)
                  : (_rememberApiKey
                      ? (AppLocalizations.of(context).connSavedSecurelyFor1Tap)
                      : (AppLocalizations.of(context).connVolatileSessionOnlyWipedOn)),
              style: theme.textTheme.labelSmall,
            ),
            value: !keychainUnavailable && _rememberApiKey,
            onChanged: keychainUnavailable
                ? null
                : (v) => _rebuild(() => _rememberApiKey = v),
          ),
        ],

        if (_reconnectNotice != null) ...[
          const SizedBox(height: 12),
          Container(
            key: Key(
              widget.isCompactMobile
                  ? 'mobile_onboarding_reconnect_notice'
                  : 'onboarding_reconnect_notice',
            ),
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.guardrailContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colors.guardrail.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              _reconnectNotice!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.guardrail,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (vm.errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context).localizeConnectionError(
              vm.errorMessage!,
            ),
            style: TextStyle(
              color: theme.colorScheme.error,
              fontSize: 13,
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('connection_submit_btn'),
            onPressed: vm.isConnecting ? null : () => _submit(vm),
            icon: vm.isConnecting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(l10n.onboardingConnectButton),
          ),
        ),
      ],
    );
  }
}
