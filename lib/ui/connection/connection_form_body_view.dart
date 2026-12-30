import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

/// Stateless presentation layer for [ConnectionFormBody], extracted as a
/// standalone collaborator library to keep form state and UI rendering cleanly
/// separated.
class ConnectionFormBodyView extends StatelessWidget {
  const ConnectionFormBodyView({
    super.key,
    required this.hostCtrl,
    required this.remoteCtrl,
    required this.userCtrl,
    required this.passwordCtrl,
    required this.apiKeyCtrl,
    required this.passwordFocusNode,
    required this.isCompactMobile,
    required this.showInlineLanScan,
    required this.autoExpandLanScan,
    required this.showAccessModeToggle,
    required this.hideInlineSubmitButton,
    required this.useTls,
    required this.useApiKey,
    required this.readOnlyMode,
    required this.showPassword,
    required this.finishingConnect,
    required this.passwordPersistence,
    required this.rememberApiKey,
    required this.showPersistenceDetails,
    required this.showRemoteAndTls,
    required this.reconnectNotice,
    required this.hostError,
    required this.passwordError,
    required this.apiKeyError,
    required this.onHostChanged,
    required this.onClearVmError,
    required this.onUseTlsChanged,
    required this.onShowRemoteAndTls,
    required this.onReadOnlyChanged,
    required this.onUseApiKeyChanged,
    required this.onToggleShowPassword,
    required this.onPasswordChanged,
    required this.onApiKeyChanged,
    required this.onPasswordPersistenceChanged,
    required this.onRememberApiKeyChanged,
    required this.onTogglePersistenceDetails,
    required this.onSubmit,
  });

  final TextEditingController hostCtrl;
  final TextEditingController remoteCtrl;
  final TextEditingController userCtrl;
  final TextEditingController passwordCtrl;
  final TextEditingController apiKeyCtrl;
  final FocusNode passwordFocusNode;
  final bool isCompactMobile;
  final bool showInlineLanScan;
  final bool autoExpandLanScan;
  final bool showAccessModeToggle;
  final bool hideInlineSubmitButton;
  final bool useTls;
  final bool useApiKey;
  final bool readOnlyMode;
  final bool showPassword;
  final bool finishingConnect;
  final CredentialPersistenceMode passwordPersistence;
  final bool rememberApiKey;
  final bool showPersistenceDetails;
  final bool showRemoteAndTls;
  final String? reconnectNotice;
  final String? hostError;
  final String? passwordError;
  final String? apiKeyError;
  final ValueChanged<String> onHostChanged;
  final VoidCallback onClearVmError;
  final ValueChanged<bool> onUseTlsChanged;
  final VoidCallback onShowRemoteAndTls;
  final ValueChanged<bool> onReadOnlyChanged;
  final ValueChanged<bool> onUseApiKeyChanged;
  final VoidCallback onToggleShowPassword;
  final VoidCallback onPasswordChanged;
  final VoidCallback onApiKeyChanged;
  final ValueChanged<CredentialPersistenceMode> onPasswordPersistenceChanged;
  final ValueChanged<bool> onRememberApiKeyChanged;
  final VoidCallback onTogglePersistenceDetails;
  final Future<void> Function(ConnectionViewModel vm) onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<ConnectionViewModel>();
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final keychainUnavailable = vm.vaultService.isUsingVolatileFallback;
    final effectivePasswordMode = keychainUnavailable
        ? CredentialPersistenceMode.sessionOnly
        : (readOnlyMode &&
                passwordPersistence ==
                    CredentialPersistenceMode.issueDeviceApiKey)
            ? CredentialPersistenceMode.sessionOnly
            : passwordPersistence;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showInlineLanScan) ...[
          _buildLanScanSection(context, l10n, vm),
          const SizedBox(height: 14),
        ],
        if (showAccessModeToggle) ...[
          _buildAccessModeToggle(l10n),
          const SizedBox(height: 14),
        ],
        ..._buildEndpointFields(context, l10n),
        const SizedBox(height: 8),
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
          selected: {useApiKey},
          onSelectionChanged: (s) => onUseApiKeyChanged(s.first),
        ),
        const SizedBox(height: 14),
        if (!useApiKey)
          ..._buildPasswordAuthSection(
            context,
            l10n,
            vm,
            keychainUnavailable: keychainUnavailable,
            effectivePasswordMode: effectivePasswordMode,
          )
        else
          ..._buildApiKeyAuthSection(
            context,
            l10n,
            vm,
            keychainUnavailable: keychainUnavailable,
          ),
        ..._buildFormFooter(l10n, vm, theme, colors),
      ],
    );
  }

  Widget _buildAccessModeToggle(AppLocalizations l10n) => SegmentedButton<bool>(
        key: const Key('connection_access_mode_toggle'),
        showSelectedIcon: false,
        segments: [
          ButtonSegment<bool>(
            value: false,
            icon: const Icon(Icons.admin_panel_settings_outlined, size: 16),
            label: Text(l10n.connFullAdmin),
          ),
          ButtonSegment<bool>(
            value: true,
            icon: const Icon(Icons.visibility_outlined, size: 16),
            label: Text(l10n.vaultReadOnly),
          ),
        ],
        selected: {readOnlyMode},
        onSelectionChanged: (s) => onReadOnlyChanged(s.first),
      );

  List<Widget> _buildFormFooter(
    AppLocalizations l10n,
    ConnectionViewModel vm,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      [
        if (reconnectNotice != null) ...[
          const SizedBox(height: 12),
          Container(
            key: Key(
              isCompactMobile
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
              reconnectNotice!,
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
            l10n.localizeConnectionError(vm.errorMessage!),
            style: TextStyle(color: colors.critical, fontSize: 13),
          ),
        ],
        if (!hideInlineSubmitButton) ...[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('connection_submit_btn'),
              onPressed: (vm.isConnecting || finishingConnect)
                  ? null
                  : () => onSubmit(vm),
              icon: (vm.isConnecting || finishingConnect)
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
      ];

  Widget _buildLanScanSection(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
  ) {
    final theme = Theme.of(context);
    return PoolDeckCollapsibleCard(
      headerKey: const Key('connection_sheet_mdns_collapsible'),
      embedded: true,
      rememberExpansion: false,
      title: l10n.onboardingDiscoveredServers,
      summaryText: vm.discoveredDevices.isEmpty
          ? (vm.isScanning
              ? l10n.onboardingScanning
              : l10n.connTapToScanLocalLan)
          : l10n.connFoundDeviceS(vm.discoveredDevices.length.toString()),
      leadingIcon: Icons.radar_rounded,
      initiallyExpanded: autoExpandLanScan ||
          vm.isScanning ||
          vm.discoveredDevices.isNotEmpty,
      forceExpandWhenAlerting:
          vm.isScanning || vm.discoveredDevices.isNotEmpty,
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
                        final addr =
                            hasCustomPort ? '${d.host}:${d.port}' : d.host;
                        hostCtrl.text = addr;
                        onHostChanged(addr);
                        if (!Platform.isAndroid || d.recommendedUseTls) {
                          onUseTlsChanged(d.recommendedUseTls);
                        }
                      },
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildEndpointFields(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return [
      TextField(
        key: const Key('connection_host_field'),
        controller: hostCtrl,
        onChanged: onHostChanged,
        decoration: InputDecoration(
          labelText: l10n.onboardingHostLabel,
          hintText: l10n.onboardingHostHint,
          errorText: hostError,
          errorStyle: TextStyle(color: colors.critical),
          prefixIcon: const Icon(Icons.lan_rounded),
        ),
      ),
      const SizedBox(height: 8),
      if (!isCompactMobile &&
          !showRemoteAndTls &&
          remoteCtrl.text.trim().isEmpty &&
          useTls)
        InkWell(
          key: const Key('connection_advanced_endpoint_toggle'),
          borderRadius: BorderRadius.circular(8),
          onTap: onShowRemoteAndTls,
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
                    l10n.connHttpsEncryptedByDefaultExpand,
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
          controller: remoteCtrl,
          decoration: InputDecoration(
            labelText: l10n.connRemoteAddressOptionalVpnIp,
            hintText: l10n.connEG100XX,
            prefixIcon: const Icon(Icons.vpn_lock_rounded),
          ),
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(l10n.onboardingUseHttps, style: theme.textTheme.bodySmall),
          value: useTls,
          onChanged: onUseTlsChanged,
        ),
      ],
    ];
  }

  List<Widget> _buildPasswordAuthSection(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm, {
    required bool keychainUnavailable,
    required CredentialPersistenceMode effectivePasswordMode,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final userField = TextField(
      key: const Key('connection_username_field'),
      controller: userCtrl,
      onChanged: (_) => onClearVmError(),
      decoration: InputDecoration(
        labelText: l10n.onboardingUsernameLabel,
        prefixIcon: const Icon(Icons.person_outline_rounded),
      ),
    );
    final passField = TextField(
      key: Key(
        isCompactMobile ? 'mobile_password_field' : 'desktop_password_field',
      ),
      controller: passwordCtrl,
      focusNode: passwordFocusNode,
      obscureText: !showPassword,
      onChanged: (_) => onPasswordChanged(),
      onSubmitted: (_) => onSubmit(vm),
      decoration: InputDecoration(
        labelText: l10n.onboardingPasswordLabel,
        errorText: passwordError,
        errorStyle: TextStyle(color: colors.critical),
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          key: const Key('connection_password_visibility_btn'),
          tooltip: showPassword
              ? l10n.tooltipHidePassword
              : l10n.tooltipShowPassword,
          icon: Icon(
            showPassword
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
          onPressed: onToggleShowPassword,
        ),
      ),
    );
    return [
      if (isCompactMobile) ...[
        userField,
        const SizedBox(height: 12),
        passField,
      ] else
        Row(
          children: [
            Expanded(child: userField),
            const SizedBox(width: 12),
            Expanded(child: passField),
          ],
        ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Text(
              l10n.connCredentialPersistence,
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
            onPressed: onTogglePersistenceDetails,
            child: Text(
              showPersistenceDetails ? l10n.connHideDetails : l10n.connCompare,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      ..._buildPersistencePicker(
        context,
        l10n,
        keychainUnavailable: keychainUnavailable,
        effectivePasswordMode: effectivePasswordMode,
      ),
      const SizedBox(height: 2),
      Text(
        effectivePasswordMode == CredentialPersistenceMode.issueDeviceApiKey
            ? l10n.onboardingPasswordNote
            : (effectivePasswordMode ==
                    CredentialPersistenceMode.savePasswordInKeychain
                ? l10n.connActivePolicyPasswordEncryptedIn
                : l10n.connActivePolicyInMemorySession),
        key: Key(
          isCompactMobile
              ? 'mobile_onboarding_password_mode_note'
              : 'onboarding_password_mode_note',
        ),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ];
  }

  List<Widget> _buildPersistencePicker(
    BuildContext context,
    AppLocalizations l10n, {
    required bool keychainUnavailable,
    required CredentialPersistenceMode effectivePasswordMode,
  }) {
    if (!isCompactMobile && !showPersistenceDetails) {
      return [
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
                l10n.connDeviceKeyRec,
                style: const TextStyle(fontSize: 12),
              ),
              onSelected: (!readOnlyMode && !keychainUnavailable)
                  ? (_) => onPasswordPersistenceChanged(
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
                l10n.connSavePassword,
                style: const TextStyle(fontSize: 12),
              ),
              onSelected: !keychainUnavailable
                  ? (_) => onPasswordPersistenceChanged(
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
                l10n.connSessionOnly,
                style: const TextStyle(fontSize: 12),
              ),
              onSelected: (_) => onPasswordPersistenceChanged(
                CredentialPersistenceMode.sessionOnly,
              ),
            ),
          ],
        ),
      ];
    }
    return [
      _buildPersistenceOptionCard(
        context,
        mode: CredentialPersistenceMode.issueDeviceApiKey,
        effectivePasswordMode: effectivePasswordMode,
        enabled: !readOnlyMode && !keychainUnavailable,
        title: l10n.connIssueDeviceApiKeyRecommended,
        subtitle: readOnlyMode
            ? l10n.connFullAdminOnlyReadOnly
            : l10n.connMintsARevocableDeviceKey,
      ),
      _buildPersistenceOptionCard(
        context,
        mode: CredentialPersistenceMode.savePasswordInKeychain,
        effectivePasswordMode: effectivePasswordMode,
        enabled: !keychainUnavailable,
        title: l10n.connSavePasswordInOsKeychain,
        subtitle: keychainUnavailable
            ? l10n.connOsKeychainUnavailable
            : l10n.connEncryptedInOsKeychainWithout,
      ),
      _buildPersistenceOptionCard(
        context,
        mode: CredentialPersistenceMode.sessionOnly,
        effectivePasswordMode: effectivePasswordMode,
        enabled: true,
        title: l10n.connThisSessionOnlyDoNot,
        subtitle: l10n.connKeptInMemoryForBackground,
      ),
    ];
  }

  Widget _buildPersistenceOptionCard(
    BuildContext context, {
    required CredentialPersistenceMode mode,
    required CredentialPersistenceMode effectivePasswordMode,
    required String title,
    required String subtitle,
    required bool enabled,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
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
          onTap: enabled ? () => onPasswordPersistenceChanged(mode) : null,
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
                      if (showPersistenceDetails || !enabled) ...[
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

  List<Widget> _buildApiKeyAuthSection(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm, {
    required bool keychainUnavailable,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return [
      TextField(
        key: const Key('connection_apikey_field'),
        controller: apiKeyCtrl,
        onChanged: (_) => onApiKeyChanged(),
        onSubmitted: (_) => onSubmit(vm),
        decoration: InputDecoration(
          labelText: l10n.onboardingApiKeyLabel,
          hintText: l10n.onboardingApiKeyHint,
          errorText: apiKeyError,
          errorStyle: TextStyle(color: colors.critical),
          prefixIcon: const Icon(Icons.key_rounded),
        ),
      ),
      const SizedBox(height: 6),
      SwitchListTile(
        key: const Key('api_key_remember_switch'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(
          l10n.connRememberThisApiKeyIn,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          keychainUnavailable
              ? l10n.connOsKeychainUnavailableSessionOnly
              : (rememberApiKey
                  ? l10n.connSavedSecurelyFor1Tap
                  : l10n.connVolatileSessionOnlyWipedOn),
          style: theme.textTheme.labelSmall,
        ),
        value: !keychainUnavailable && rememberApiKey,
        onChanged: keychainUnavailable ? null : onRememberApiKeyChanged,
      ),
    ];
  }
}
