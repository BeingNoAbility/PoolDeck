import 'dart:convert';
import 'dart:io';

import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

import 'truenas_schema_validator.dart';

Map<String, dynamic>? _cachedMethods25;
Map<String, dynamic>? _cachedMethods27;

/// Loads the official TrueNAS JSON Schema fixture (`25.10.7` or `27.0.0`) once
/// per test isolate and builds a fresh [StrictTrueNasSchemaValidator] with an
/// isolated coverage/violation ledger.
StrictTrueNasSchemaValidator createOfficialSchemaValidator({
  String versionString = 'TrueNAS-27.0.0',
  bool throwOnViolation = false,
}) {
  final isV27 = versionString.contains('27.');
  final Map<String, dynamic> methods;
  if (isV27) {
    _cachedMethods27 ??= (jsonDecode(
      File('test/fixtures/truenas_27_0_0_contracts_schema.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>)['methods'] as Map<String, dynamic>;
    methods = _cachedMethods27!;
  } else {
    _cachedMethods25 ??= (jsonDecode(
      File('test/fixtures/truenas_25_10_7_contracts_schema.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>)['methods'] as Map<String, dynamic>;
    methods = _cachedMethods25!;
  }
  return StrictTrueNasSchemaValidator(
    truenasVersion: versionString,
    methods: methods,
    throwOnViolation: throwOnViolation,
  );
}

/// Creates an [EmbeddedDemoTrueNasServer] wired to the real official TrueNAS
/// JSON Schema for [versionString], eliminating circular mock-mirrors-bug
/// false greens in tests.
({
  EmbeddedDemoTrueNasServer server,
  StrictTrueNasSchemaValidator validator,
}) createStrictDemoServer({
  String versionString = 'TrueNAS-27.0.0',
  String hostname = 'home-truenas-demo',
  String validUsername = 'truenas_admin',
  String validPassword = 'demo-password',
  Set<String> validApiKeys = const {'1-demo-pooldeck-key'},
  SecurityContext? securityContext,
  bool simulateDegradedTank = false,
  bool appsPoolConfigured = true,
  bool simulateReadOnlyUser = false,
  bool requireTwoFactor = false,
  String validOtpCode = '123456',
  Map<String, dynamic> simulatedMethodSchemaOverrides = const {},
  Set<String> simulatedRemovedMethods = const {},
  bool throwOnViolation = false,
  DemoScalePreset scalePreset = DemoScalePreset.standard,
  ({int code, String message})? Function(
    String method,
    List<dynamic> params, {
    required bool isReadOnlySession,
  })? onBeforeDispatch,
}) {
  final validator = createOfficialSchemaValidator(
    versionString: versionString,
    throwOnViolation: throwOnViolation,
  );
  final server = EmbeddedDemoTrueNasServer(
    versionString: versionString,
    hostname: hostname,
    validUsername: validUsername,
    validPassword: validPassword,
    validApiKeys: validApiKeys,
    securityContext: securityContext,
    simulateDegradedTank: simulateDegradedTank,
    appsPoolConfigured: appsPoolConfigured,
    simulateReadOnlyUser: simulateReadOnlyUser,
    requireTwoFactor: requireTwoFactor,
    validOtpCode: validOtpCode,
    simulatedMethodSchemaOverrides: simulatedMethodSchemaOverrides,
    simulatedRemovedMethods: simulatedRemovedMethods,
    onBeforeDispatch: (method, params, {required isReadOnlySession}) {
      final customErr = onBeforeDispatch?.call(
        method,
        params,
        isReadOnlySession: isReadOnlySession,
      );
      if (customErr != null) return customErr;
      final violation = validator.validateCall(
        method: method,
        params: params,
        isReadOnlySession: isReadOnlySession,
        simulatedRemovedMethods: simulatedRemovedMethods,
      );
      return violation == null
          ? null
          : (code: violation.code, message: violation.toString());
    },
    methodsSchemaBuilder: ({required isReadOnlySession}) =>
        validator.buildCoreGetMethodsResponse(
          isReadOnlySession: isReadOnlySession,
          removedMethods: simulatedRemovedMethods,
          schemaOverrides: simulatedMethodSchemaOverrides,
        ),
    scalePreset: scalePreset,
  );
  return (server: server, validator: validator);
}
