import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

/// WebUI TLS Certificates (`certificate.*`) & ACME DNS-01 Authenticators
/// (`acme.dns.authenticator.*`) management card mounted inside Security & 2FA
/// (`/system?tab=security`, Mobile `/device/ops/security`).
///
/// Closes the final 21/21 high-tier security baseline check (`baseline:cert_expiry`)
/// natively inside PoolDeck.
class TlsCertificatesAndAcmeCard extends StatelessWidget {
  const TlsCertificatesAndAcmeCard({super.key});

  Future<void> _switchActiveCert(
    BuildContext context,
    SystemOpsViewModel vm,
    TlsCertificateDto cert,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planSwitchWebUiCertificate(cert: cert, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeSwitchWebUiCertificate(cert.id),
      successMessage: isZh
          ? '已将 WebUI 证书切换为「${cert.name}」'
          : 'Switched WebUI certificate to "${cert.name}"',
    );
  }

  Future<void> _deleteCert(
    BuildContext context,
    SystemOpsViewModel vm,
    TlsCertificateDto cert,
  ) async {
    if (cert.id == vm.activeUiCertificateId) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteCertificate(cert: cert, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeDeleteCertificate(cert.id),
      successMessage: isZh
          ? '已删除未使用的证书「${cert.name}」'
          : 'Deleted unused certificate "${cert.name}"',
    );
  }

  Future<void> _deleteAcmeAuth(
    BuildContext context,
    SystemOpsViewModel vm,
    AcmeDnsAuthenticatorDto auth,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteAcmeAuthenticator(auth: auth, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeDeleteAcmeAuthenticator(auth.id),
      successMessage: isZh
          ? '已删除 ACME DNS 认证器「${auth.name}」'
          : 'Deleted ACME DNS authenticator "${auth.name}"',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<SystemOpsViewModel>();
    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final showAcmeSection = isPro || vm.acmeAuthenticators.isNotEmpty;

    final activeId = vm.activeUiCertificateId;
    final activeCert = vm.certificates
        .where((c) => c.id == activeId)
        .firstOrNull;
    final lockCertCreate = compat?.isMethodLocked('certificate.create') ?? false;
    final lockCertDelete = compat?.isMethodLocked('certificate.delete') ?? false;
    final lockAcmeCreate =
        compat?.isMethodLocked('acme.dns.authenticator.create') ?? false;
    final lockAcmeDelete =
        compat?.isMethodLocked('acme.dns.authenticator.delete') ?? false;
    final lockGeneralUpdate =
        compat?.isMethodLocked('system.general.update') ?? false;

    final activeDays = activeCert?.daysRemaining;
    final headerColor = activeCert == null
        ? theme.colorScheme.primary
        : (activeCert.isExpired
            ? colors.critical
            : (activeCert.isExpiringSoon ? colors.attention : colors.healthy));

    final summaryText = activeCert != null
        ? (isZh
            ? '当前 WebUI 证书：${activeCert.name}${activeDays != null ? (activeDays < 0 ? "（已过期 ${-activeDays} 天）" : "（剩余 $activeDays 天）") : ""} · 共 ${vm.certificates.length} 张证书'
            : 'Active WebUI cert: ${activeCert.name}${activeDays != null ? (activeDays < 0 ? " (expired ${-activeDays}d ago)" : " (${activeDays}d left)") : ""} · ${vm.certificates.length} total')
        : (isZh
            ? '共 ${vm.certificates.length} 张 TLS 证书 · ${vm.acmeAuthenticators.length} 个 ACME DNS 认证器'
            : '${vm.certificates.length} TLS cert(s) · ${vm.acmeAuthenticators.length} ACME DNS authenticator(s)');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ApiCompatLockBanner(
          methods: [
            'certificate.create',
            'certificate.delete',
            'acme.dns.authenticator.create',
            'acme.dns.authenticator.delete',
          ],
          nativeWebUiPath: '/credentials/certificates',
        ),
        PoolDeckCollapsibleCard(
          headerKey: const Key('tls_certs_card_header'),
          leadingIcon: Icons.https_outlined,
          title: isZh
              ? 'WebUI TLS 证书与 ACME 自动续签'
              : 'WebUI TLS Certificates & ACME',
          summaryText: summaryText,
          accentColor: headerColor,
          initiallyExpanded: isPro ||
              (activeCert?.isExpired ?? false) ||
              (activeCert?.isExpiringSoon ?? false),
          trailingBadge: SoftBadgePill(
            label: activeDays == null
                ? (isZh ? '${vm.certificates.length} 张' : '${vm.certificates.length}')
                : (activeDays < 0
                    ? (isZh ? '已过期' : 'Expired')
                    : (isZh ? '剩余 ${activeDays}d' : '${activeDays}d left')),
            color: headerColor,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('tls_create_self_signed_btn'),
                    onPressed: (vm.isReadOnlySession ||
                            lockCertCreate ||
                            vm.isBusy)
                        ? null
                        : () => _CreateSelfSignedCertSheet.show(context),
                    icon: Icon(
                      lockCertCreate
                          ? Icons.lock_outline_rounded
                          : Icons.add_moderator_outlined,
                      size: 17,
                    ),
                    label: Text(
                      isZh ? '快速生成新自签名证书' : 'Create Self-Signed Cert',
                    ),
                  ),
                  if (showAcmeSection)
                    OutlinedButton.icon(
                      key: const Key('acme_add_auth_btn'),
                    onPressed: (vm.isReadOnlySession ||
                            lockAcmeCreate ||
                            vm.isBusy)
                        ? null
                        : () => _AcmeAuthenticatorSheet.show(context),
                    icon: Icon(
                      lockAcmeCreate
                          ? Icons.lock_outline_rounded
                          : Icons.dns_outlined,
                      size: 16,
                    ),
                    label: Text(
                      isZh ? '新增 ACME DNS 认证器' : 'Add ACME DNS Auth',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (vm.certificates.isEmpty)
                Text(
                  isZh
                      ? '暂未查询到 TLS 证书列表。'
                      : 'No TLS certificates returned by server.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...vm.certificates.map((cert) {
                  final isActive = cert.id == activeId;
                  final days = cert.daysRemaining;
                  final cColor = cert.isExpired
                      ? colors.critical
                      : (cert.isExpiringSoon
                          ? colors.attention
                          : (isActive ? colors.healthy : theme.colorScheme.primary));
                  final statusLabel = isActive
                      ? (isZh ? '当前 WebUI' : 'Active UI')
                      : (cert.isExpired
                          ? (isZh ? '已过期' : 'Expired')
                          : (days != null ? '${days}d' : 'Valid'));
                  return PoolDeckCollapsibleRow(
                    rowKey: Key('tls_cert_row_${cert.id}'),
                    title: cert.name,
                    summaryHint:
                        '${cert.commonName.isNotEmpty ? cert.commonName : cert.issuer}${days != null ? (days < 0 ? (isZh ? " · 已过期 ${-days} 天" : " · Expired ${-days}d") : (isZh ? " · 剩余 $days 天" : " · ${days}d left")) : ""}',
                    statusLabel: statusLabel,
                    icon: isActive
                        ? Icons.verified_rounded
                        : Icons.workspace_premium_outlined,
                    accentColor: cColor,
                    expandedBody: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (cert.issuer.isNotEmpty)
                              SoftBadgePill(
                                label: cert.issuer,
                                color: theme.colorScheme.secondary,
                              ),
                            SoftBadgePill(
                              label: '${cert.keyType} ${cert.keyLength}',
                              color: theme.colorScheme.primary,
                            ),
                            if (cert.isAcme)
                              SoftBadgePill(
                                label: 'ACME',
                                color: colors.healthy,
                              ),
                          ],
                        ),
                        if (cert.sanList.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'SAN: ${cert.sanList.join(", ")}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (!isActive)
                              FilledButton.tonalIcon(
                                key: Key('tls_switch_cert_${cert.id}'),
                                onPressed: (vm.isReadOnlySession ||
                                        lockGeneralUpdate ||
                                        vm.isBusy)
                                    ? null
                                    : () => _switchActiveCert(context, vm, cert),
                                icon: const Icon(
                                  Icons.swap_horiz_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  isZh ? '设为 WebUI 活动证书' : 'Use for WebUI',
                                ),
                              ),
                            Tooltip(
                              message: isActive
                                  ? (isZh
                                      ? '当前 WebUI 正在使用的活动证书禁止删除'
                                      : 'Active WebUI certificate cannot be deleted')
                                  : (isZh ? '删除未使用证书' : 'Delete unused cert'),
                              child: TextButton.icon(
                                key: Key('tls_delete_cert_${cert.id}'),
                                style: TextButton.styleFrom(
                                  foregroundColor: theme.colorScheme.error,
                                ),
                                onPressed: (isActive ||
                                        vm.isReadOnlySession ||
                                        lockCertDelete ||
                                        vm.isBusy)
                                    ? null
                                    : () => _deleteCert(context, vm, cert),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 16,
                                ),
                                label: Text(isZh ? '删除' : 'Delete'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              if (showAcmeSection) ...[
                const Divider(height: 20),
                Text(
                  isZh
                      ? 'ACME DNS-01 认证器（${vm.acmeAuthenticators.length}）'
                      : 'ACME DNS-01 Authenticators (${vm.acmeAuthenticators.length})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (vm.acmeAuthenticators.isEmpty)
                  Text(
                    isZh
                        ? '尚未配置 Cloudflare / Route53 / OVH 等 DNS-01 认证器。'
                        : 'No ACME DNS-01 authenticators configured yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  ...vm.acmeAuthenticators.map(
                    (auth) => Container(
                      key: Key('acme_auth_row_${auth.id}'),
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.cardBorder),
                      ),
                      child: Row(
                        children: [
                          SoftBadgePill(
                            label: auth.authenticator.toUpperCase(),
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              auth.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            key: Key('acme_delete_auth_${auth.id}'),
                            tooltip: isZh ? '删除认证器' : 'Delete authenticator',
                            onPressed: (vm.isReadOnlySession ||
                                    lockAcmeDelete ||
                                    vm.isBusy)
                                ? null
                                : () => _deleteAcmeAuth(context, vm, auth),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CreateSelfSignedCertSheet extends StatefulWidget {
  const _CreateSelfSignedCertSheet();

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const _CreateSelfSignedCertSheet(),
    );
  }

  @override
  State<_CreateSelfSignedCertSheet> createState() =>
      _CreateSelfSignedCertSheetState();
}

class _CreateSelfSignedCertSheetState
    extends State<_CreateSelfSignedCertSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _cnCtrl;
  late final TextEditingController _sanCtrl;
  int _lifetimeDays = 825;
  bool _setActive = true;

  @override
  void initState() {
    super.initState();
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    final host = dash?.snapshot?.systemInfo.hostname ?? 'truenas';
    final year = DateTime.now().year;
    _nameCtrl = TextEditingController(text: 'pooldeck_tls_$year');
    _cnCtrl = TextEditingController(text: '$host.local');
    _sanCtrl = TextEditingController(text: '$host.local');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _cnCtrl.dispose();
    _sanCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SystemOpsViewModel>();
    final name = _nameCtrl.text.trim();
    final cn = _cnCtrl.text.trim();
    final sans = _sanCtrl.text
        .split(RegExp(r'[\n,;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    final effectiveSans = sans.isEmpty ? [cn] : sans;

    final plan = vm.planCreateSelfSignedCertificate(
      name: name,
      commonName: cn,
      sanList: effectiveSans,
      lifetimeDays: _lifetimeDays,
      setAsActiveWebUiCert: _setActive,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeCreateSelfSignedCertificate(
        name: name,
        commonName: cn,
        sanList: effectiveSans,
        lifetimeDays: _lifetimeDays,
        setAsActiveWebUiCert: _setActive,
      ),
      successMessage: isZh
          ? '新自签名 TLS 证书「$name」已生成'
          : 'Created self-signed TLS certificate "$name"',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    return PoolDeckSheetScaffold(
      title: isZh ? '快速生成自签名 TLS 证书' : 'Create Self-Signed TLS Certificate',
      subtitle: isZh
          ? '一键替代已过期或即将过期的 TrueNAS 默认证书'
          : 'Replace an expired or expiring TrueNAS built-in certificate in one step',
      icon: Icons.add_moderator_outlined,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('tls_cert_name_field'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '证书名称' : 'Certificate Name',
              ),
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.isEmpty) return isZh ? '不能为空' : 'Required';
                if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(t)) {
                  return isZh
                      ? '仅支持字母、数字、下划线与横杠'
                      : 'Alphanumeric, underscore, hyphen only';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('tls_cert_cn_field'),
              controller: _cnCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '通用域名 (Common Name)' : 'Common Name (CN)',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? (isZh ? '不能为空' : 'Required') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _sanCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: isZh
                    ? '备用域名 / IP（SAN，逗号或换行分隔）'
                    : 'Subject Alternative Names (comma or newline separated)',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _lifetimeDays,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isZh ? '有效期限' : 'Certificate Lifetime',
              ),
              items: [
                DropdownMenuItem(
                  value: 825,
                  child: Text(
                    isZh ? '825 天（约 2.2 年，推荐兼容苹果/浏览器）' : '825 days (~2.2 years, Apple/Browser safe)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 3650,
                  child: Text(
                    isZh ? '3650 天（10 年，内网长期省心）' : '3650 days (10 years, homelab long-term)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _lifetimeDays = v);
              },
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isZh
                      ? '生成后立即设为 WebUI 活动证书'
                      : 'Activate immediately for TrueNAS WebUI',
                ),
                value: _setActive,
                onChanged: (v) => setState(() => _setActive = v),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('tls_cert_submit_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(isZh ? '预览并生成证书' : 'Preview & Create'),
        ),
      ],
    );
  }
}

class _AcmeAuthenticatorSheet extends StatefulWidget {
  const _AcmeAuthenticatorSheet();

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const _AcmeAuthenticatorSheet(),
    );
  }

  @override
  State<_AcmeAuthenticatorSheet> createState() =>
      _AcmeAuthenticatorSheetState();
}

class _AcmeAuthenticatorSheetState extends State<_AcmeAuthenticatorSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  String _provider = 'cloudflare';
  final _emailCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  final _accessIdCtrl = TextEditingController();
  final _consumerKeyCtrl = TextEditingController();
  String _ovhEndpoint = 'ovh-eu';

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _tokenCtrl.dispose();
    _accessIdCtrl.dispose();
    _consumerKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SystemOpsViewModel>();
    final attrs = switch (_provider) {
      'route53' => <String, dynamic>{
          'authenticator': 'route53',
          'access_key_id': _accessIdCtrl.text.trim(),
          'secret_access_key': _tokenCtrl.text.trim(),
        },
      'OVH' => <String, dynamic>{
          'authenticator': 'OVH',
          'application_key': _accessIdCtrl.text.trim(),
          'application_secret': _tokenCtrl.text.trim(),
          'consumer_key': _consumerKeyCtrl.text.trim(),
          'endpoint': _ovhEndpoint,
        },
      _ => <String, dynamic>{
          'authenticator': 'cloudflare',
          if (_emailCtrl.text.trim().isNotEmpty)
            'cloudflare_email': _emailCtrl.text.trim(),
          'api_token': _tokenCtrl.text.trim(),
        },
    };
    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'attributes': attrs,
    };
    final plan = vm.planSaveAcmeAuthenticator(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeSaveAcmeAuthenticator(payload: payload),
      successMessage: isZh
          ? 'ACME DNS 认证器「${payload['name']}」已保存'
          : 'Saved ACME DNS authenticator "${payload['name']}"',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    return PoolDeckSheetScaffold(
      title: isZh ? '新增 ACME DNS-01 认证器' : 'Add ACME DNS-01 Authenticator',
      subtitle: isZh
          ? '用于自动续签内网/公网 HTTPS 证书，API 令牌在预览与日志中自动脱敏'
          : 'Automates Let\'s Encrypt DNS-01 renewals; secret tokens are masked in Dry-Run',
      icon: Icons.dns_outlined,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('acme_name_field'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '认证器名称' : 'Authenticator Name',
                hintText: 'Cloudflare-DNS',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? (isZh ? '不能为空' : 'Required') : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _provider,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isZh ? 'DNS 服务商' : 'DNS Provider',
              ),
              items: const [
                DropdownMenuItem(
                  value: 'cloudflare',
                  child: Text('Cloudflare', overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem(
                  value: 'route53',
                  child: Text('AWS Route53', overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem(
                  value: 'OVH',
                  child: Text('OVH', overflow: TextOverflow.ellipsis),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _provider = v);
              },
            ),
            const SizedBox(height: 12),
            if (_provider == 'cloudflare') ...[
              TextFormField(
                controller: _emailCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? 'Cloudflare 邮箱（可选）' : 'Cloudflare Email (optional)',
                ),
              ),
              const SizedBox(height: 12),
            ] else ...[
              TextFormField(
                controller: _accessIdCtrl,
                decoration: InputDecoration(
                  labelText: _provider == 'route53'
                      ? 'AWS Access Key ID'
                      : 'OVH Application Key',
                ),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? (isZh ? '不能为空' : 'Required') : null,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              key: const Key('acme_token_field'),
              controller: _tokenCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: _provider == 'cloudflare'
                    ? 'Cloudflare API Token'
                    : 'Secret Access Key / Application Secret',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? (isZh ? '不能为空' : 'Required') : null,
            ),
            if (_provider == 'OVH') ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _consumerKeyCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'OVH Consumer Key',
                ),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? (isZh ? '不能为空' : 'Required') : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _ovhEndpoint,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: isZh ? 'OVH 区域节点 (Endpoint)' : 'OVH Endpoint',
                ),
                items: const [
                  DropdownMenuItem(value: 'ovh-eu', child: Text('ovh-eu')),
                  DropdownMenuItem(value: 'ovh-ca', child: Text('ovh-ca')),
                  DropdownMenuItem(value: 'ovh-us', child: Text('ovh-us')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _ovhEndpoint = v);
                },
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('acme_submit_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(isZh ? '预览并保存认证器' : 'Preview & Save'),
        ),
      ],
    );
  }
}
