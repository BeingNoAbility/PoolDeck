part of 'app.dart';

extension _AppBiometricLockView on _PoolDeckAppState {
  Widget _wrapSystemUiOverlay(BuildContext ctx, Widget child) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: iconBrightness,
        systemNavigationBarContrastEnforced: false,
      ),
      child: child,
    );
  }

  Widget _buildLockSurface(BuildContext ctx) {
    final theme = Theme.of(ctx);
    final l10n = AppLocalizations.of(ctx);
    final vaultUnavailable = _prefsVm.biometricLockUnavailable;
    return FocusScope(
      autofocus: true,
      child: Material(
        key: const Key('app_biometric_lock_overlay'),
        color: theme.colorScheme.surface,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PoolDeckLogo(size: 68, showShadow: true),
                  const SizedBox(height: 16),
                  Icon(
                    vaultUnavailable
                        ? Icons.key_off_rounded
                        : Icons.fingerprint_rounded,
                    size: 36,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.appPooldeckIsLocked,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    vaultUnavailable
                        ? l10n.appOsKeychainIsUnavailablePooldeck
                        : l10n.appBiometricLockIsEnabledAuthenticate,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (vaultUnavailable) ...[
                    const SizedBox(height: 10),
                    Text(
                      l10n.appKeychainDiagnosticHint,
                      key: const Key('app_keychain_diagnostic_hint'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (_biometricError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _biometricError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const Key('app_biometric_unlock_btn'),
                    onPressed: () => _unlockBiometricGate(ctx),
                    icon: Icon(
                      vaultUnavailable
                          ? Icons.refresh_rounded
                          : Icons.lock_open_rounded,
                    ),
                    label: Text(
                      vaultUnavailable
                          ? l10n.appRetryKeychain
                          : l10n.appUnlockWithBiometrics,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSplashApp({
    required ThemeData lightTheme,
    required ThemeData darkTheme,
    required ThemeMode themeMode,
    required Locale? locale,
  }) {
    final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST');
    return MaterialApp(
      title: 'PoolDeck',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (ctx) => _wrapSystemUiOverlay(
          ctx,
          Scaffold(
            key: const Key('app_init_splash'),
            backgroundColor: Theme.of(ctx).colorScheme.surface,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PoolDeckLogo(size: 64, showShadow: true),
                  if (!isTestEnv) ...[
                    const SizedBox(height: 18),
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
