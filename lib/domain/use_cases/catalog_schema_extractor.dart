import 'dart:math';

import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

/// A lightweight scalar/enum/boolean input field extracted from a TrueNAS
/// official Catalog `catalog.get_app_details` schema.
class CatalogScalarField {
  const CatalogScalarField({
    required this.key,
    required this.section,
    required this.variable,
    required this.label,
    required this.type,
    this.description = '',
    this.required = false,
    this.isPrivate = false,
    this.defaultValue,
    this.enumValues = const [],
  });

  /// Dot-separated identifier (`immich.db_password` or top-level `TZ`).
  final String key;
  final String section;
  final String variable;
  final String label;
  final String type; // string, int, boolean
  final String description;
  final bool required;
  final bool isPrivate;
  final dynamic defaultValue;
  final List<({String value, String description})> enumValues;

  bool get isEnum => enumValues.isNotEmpty;
}

/// Primary published WebUI port extracted from `network.*`.
class CatalogPortField {
  const CatalogPortField({
    required this.variable,
    required this.label,
    required this.defaultPort,
    required this.suggestedPort,
    required this.hasPortConflict,
  });

  final String variable;
  final String label;
  final int defaultPort;
  final int suggestedPort;
  final bool hasPortConflict;
}

/// A bindable storage slot extracted from `storage.*` supporting `host_path`.
class CatalogStorageSlot {
  const CatalogStorageSlot({
    required this.variable,
    required this.label,
    this.description = '',
    this.defaultType = 'ix_volume',
    this.mountPathHint,
    this.isPrimaryDataSlot = false,
  });

  final String variable;
  final String label;
  final String description;
  final String defaultType;
  final String? mountPathHint;
  final bool isPrimaryDataSlot;
}

/// Extracted lightweight installation form plan for an official TrueNAS Catalog app.
class CatalogLightFormPlan {
  const CatalogLightFormPlan({
    required this.details,
    required this.hasTimezoneQuestion,
    required this.defaultTimezone,
    required this.scalarFields,
    this.primaryWebPort,
    this.storageSlots = const [],
    this.supportsAdditionalHostMount = false,
    this.supportsRunAs568 = true,
    this.supportsGpuPassthrough = false,
    this.hasAvailableGpus = false,
    this.requiresNativeWebUi = false,
    this.complexSchemaReasons = const [],
    this.nativeInstallUri,
  });

  final CatalogAppDetailsDto details;
  final bool hasTimezoneQuestion;
  final String defaultTimezone;
  final List<CatalogScalarField> scalarFields;
  final CatalogPortField? primaryWebPort;
  final List<CatalogStorageSlot> storageSlots;
  final bool supportsAdditionalHostMount;
  final bool supportsRunAs568;
  final bool supportsGpuPassthrough;
  final bool hasAvailableGpus;

  /// True when the official app declares complex conditional (`show_if`) or
  /// nested required fields without safe defaults that exceed the lightweight
  /// form — UI guides the user straight to [nativeInstallUri].
  final bool requiresNativeWebUi;
  final List<String> complexSchemaReasons;
  final Uri? nativeInstallUri;

  CatalogStorageSlot? get primaryDataStorageSlot {
    for (final s in storageSlots) {
      if (s.isPrimaryDataSlot) return s;
    }
    return null;
  }
}

/// Additional host-path mount appended to `storage.additional_storage`.
class CatalogAdditionalMount {
  const CatalogAdditionalMount({
    required this.hostPath,
    required this.mountPath,
    this.readOnly = false,
  });

  final String hostPath;
  final String mountPath;
  final bool readOnly;
}

/// Validated `values` payload ready for `app.create(custom_app: false)`.
class CatalogValuesBuildResult {
  const CatalogValuesBuildResult({
    required this.appName,
    required this.values,
    required this.grantAclMountPaths,
    this.validationError,
  });

  final String appName;
  final Map<String, dynamic> values;
  final List<String> grantAclMountPaths;
  final String? validationError;

  bool get isValid => validationError == null;
}

/// Progressive TrueNAS Official Catalog schema extractor & lifecycle plan builder.
///
/// Handles the uniform 7-section TrueNAS 25.x/26.x catalog question schema
/// (`TZ`, `<appName>`, `run_as`, `network`, `storage`, `labels`, `resources`)
/// without hardcoding per-app forms, and cleanly redirects genuinely complex
/// schemas to the native TrueNAS WebUI install page.
class CatalogSchemaExtractor {
  const CatalogSchemaExtractor();

  static const Set<String> _primaryDataSlotNames = {
    'data',
    'downloads',
    'media',
    'library',
    'photos',
    'pictures',
    'movies',
    'music',
    'books',
    'files',
    'storage',
    'documents',
    'backups',
  };

  static const Set<String> _standardSections = {
    'TZ',
    'run_as',
    'network',
    'storage',
    'labels',
    'resources',
  };

  static const Set<String> _supportedScalarTypes = {
    'string',
    'int',
    'boolean',
  };

  /// Generates a cryptographically secure alphanumeric secret for required
  /// database/redis password fields (e.g. Immich official catalog install).
  static String generateStrongSecret({int length = 24}) {
    const alphabet =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
    final rand = Random.secure();
    return List.generate(
      length,
      (_) => alphabet[rand.nextInt(alphabet.length)],
    ).join();
  }

  /// Infers a sensible default IANA timezone without requiring native plugins.
  static String defaultLocalTimezone() {
    final offset = DateTime.now().timeZoneOffset;
    if (offset.inHours == 8 && offset.inMinutes % 60 == 0) {
      return 'Asia/Shanghai';
    }
    if (offset.inHours == 9 && offset.inMinutes % 60 == 0) {
      return 'Asia/Tokyo';
    }
    if (offset.inHours == 0 && offset.inMinutes == 0) {
      return 'Etc/UTC';
    }
    return 'Etc/UTC';
  }

  /// Extracts a lightweight form plan from real `catalog.get_app_details` data.
  CatalogLightFormPlan extract(
    CatalogAppDetailsDto details, {
    Uri? nativeWebUiUri,
    Set<int> usedPorts = const {},
    Map<String, dynamic> gpuChoices = const {},
  }) {
    final byVar = {for (final q in details.questions) q.variable: q};
    final hasTz = byVar.containsKey('TZ');
    final tzDefault = details.defaultValues['TZ']?.toString();
    final effectiveTz = (tzDefault != null &&
            tzDefault.isNotEmpty &&
            tzDefault != 'Etc/UTC')
        ? tzDefault
        : defaultLocalTimezone();

    final scalarFields = <CatalogScalarField>[];
    final complexReasons = <String>[];

    // 1. Inspect app-specific section(s) and non-standard top-level questions.
    for (final q in details.questions) {
      if (_standardSections.contains(q.variable)) continue;

      if (q.type == 'dict') {
        final sectionDefaults = details.defaultValues[q.variable] is Map
            ? Map<String, dynamic>.from(details.defaultValues[q.variable] as Map)
            : const <String, dynamic>{};

        for (final attr in q.attrs) {
          final currentDefault = sectionDefaults.containsKey(attr.variable)
              ? sectionDefaults[attr.variable]
              : attr.defaultValue;

          if (_supportedScalarTypes.contains(attr.type)) {
            if (attr.required && attr.hasShowIf && !_hasNonEmptyValue(currentDefault)) {
              complexReasons.add(
                'Conditional required field "${q.variable}.${attr.variable}" requires TrueNAS native form.',
              );
              continue;
            }
            // Surface required fields (especially empty passwords) and helpful
            // top-level boolean toggles (like Immich `enable_ml`).
            final isUsefulToggle =
                attr.type == 'boolean' && !attr.hasShowIf && attr.variable == 'enable_ml';
            if (attr.required || isUsefulToggle) {
              scalarFields.add(
                CatalogScalarField(
                  key: '${q.variable}.${attr.variable}',
                  section: q.variable,
                  variable: attr.variable,
                  label: attr.label,
                  type: attr.type,
                  description: attr.description,
                  required: attr.required,
                  isPrivate: attr.isPrivate,
                  defaultValue: currentDefault,
                  enumValues: attr.enumValues,
                ),
              );
            }
          } else if (attr.required && !_hasNonEmptyValue(currentDefault)) {
            complexReasons.add(
              'Complex required ${attr.type} field "${q.variable}.${attr.variable}" requires TrueNAS native form.',
            );
          }
        }
      } else if (_supportedScalarTypes.contains(q.type)) {
        final currentDefault = details.defaultValues.containsKey(q.variable)
            ? details.defaultValues[q.variable]
            : q.defaultValue;
        if (q.required && q.hasShowIf && !_hasNonEmptyValue(currentDefault)) {
          complexReasons.add(
            'Conditional required field "${q.variable}" requires TrueNAS native form.',
          );
        } else if (q.required) {
          scalarFields.add(
            CatalogScalarField(
              key: q.variable,
              section: '',
              variable: q.variable,
              label: q.label,
              type: q.type,
              description: q.description,
              required: true,
              isPrivate: q.isPrivate,
              defaultValue: currentDefault,
              enumValues: q.enumValues,
            ),
          );
        }
      } else if (q.required && !_hasNonEmptyValue(details.defaultValues[q.variable])) {
        complexReasons.add(
          'Complex required ${q.type} field "${q.variable}" requires TrueNAS native form.',
        );
      }
    }

    // 2. Extract primary published web port from `network`.
    CatalogPortField? primaryWebPort;
    final netQ = byVar['network'];
    final netDefaults = details.defaultValues['network'] is Map
        ? Map<String, dynamic>.from(details.defaultValues['network'] as Map)
        : const <String, dynamic>{};
    if (netQ != null) {
      CatalogQuestionDto? portDict;
      for (final a in netQ.attrs) {
        if (a.variable == 'web_port' && a.type == 'dict') {
          portDict = a;
          break;
        }
      }
      portDict ??= netQ.attrs.cast<CatalogQuestionDto?>().firstWhere(
            (a) =>
                a != null &&
                a.type == 'dict' &&
                a.variable.contains('port') &&
                a.attrs.any((sub) => sub.variable == 'port_number'),
            orElse: () => null,
          );
      if (portDict != null) {
        final defMap = netDefaults[portDict.variable] is Map
            ? Map<String, dynamic>.from(netDefaults[portDict.variable] as Map)
            : const <String, dynamic>{};
        int? defPort = (defMap['port_number'] as num?)?.toInt();
        if (defPort == null) {
          final numAttr = portDict.attrs.cast<CatalogQuestionDto?>().firstWhere(
                (a) => a != null && a.variable == 'port_number',
                orElse: () => null,
              );
          defPort = (numAttr?.defaultValue as num?)?.toInt();
        }
        if (defPort != null && defPort > 0) {
          final hasConflict = usedPorts.contains(defPort);
          final suggested = _findFreePort(defPort, usedPorts);
          primaryWebPort = CatalogPortField(
            variable: portDict.variable,
            label: portDict.label,
            defaultPort: defPort,
            suggestedPort: suggested,
            hasPortConflict: hasConflict,
          );
        }
      }
    }

    // 3. Extract bindable storage slots from `storage`.
    final storageSlots = <CatalogStorageSlot>[];
    var supportsAdditionalHostMount = false;
    final storageQ = byVar['storage'];
    final storageDefaults = details.defaultValues['storage'] is Map
        ? Map<String, dynamic>.from(details.defaultValues['storage'] as Map)
        : const <String, dynamic>{};
    if (storageQ != null) {
      for (final attr in storageQ.attrs) {
        if (attr.variable == 'additional_storage' && attr.type == 'list') {
          supportsAdditionalHostMount = true;
          continue;
        }
        if (attr.type != 'dict') continue;
        final typeAttr = attr.attrs.cast<CatalogQuestionDto?>().firstWhere(
              (a) => a != null && a.variable == 'type',
              orElse: () => null,
            );
        final supportsHostPath = typeAttr != null &&
            typeAttr.enumValues.any((e) => e.value == 'host_path');
        if (!supportsHostPath) continue;

        final defEntry = storageDefaults[attr.variable] is Map
            ? Map<String, dynamic>.from(storageDefaults[attr.variable] as Map)
            : const <String, dynamic>{};
        final isPrimary = _primaryDataSlotNames.contains(attr.variable.toLowerCase());
        storageSlots.add(
          CatalogStorageSlot(
            variable: attr.variable,
            label: attr.label,
            description: attr.description,
            defaultType: defEntry['type']?.toString() ?? 'ix_volume',
            mountPathHint: defEntry['mount_path']?.toString(),
            isPrimaryDataSlot: isPrimary,
          ),
        );
      }
    }
    // Put primary data slots first for ergonomic UX.
    storageSlots.sort((a, b) {
      if (a.isPrimaryDataSlot != b.isPrimaryDataSlot) {
        return a.isPrimaryDataSlot ? -1 : 1;
      }
      return a.variable.compareTo(b.variable);
    });

    // 4. Detect `run_as` & GPU passthrough support.
    final supportsRunAs568 = byVar.containsKey('run_as');
    final resourcesQ = byVar['resources'];
    final supportsGpu = resourcesQ != null &&
        resourcesQ.attrs.any((a) => a.variable == 'gpus');

    Uri? nativeInstallUri;
    if (nativeWebUiUri != null) {
      nativeInstallUri = nativeWebUiUri.replace(
        path:
            '/ui/apps/available/${details.summary.train}/${details.summary.name}/install',
      );
    }

    return CatalogLightFormPlan(
      details: details,
      hasTimezoneQuestion: hasTz,
      defaultTimezone: effectiveTz,
      scalarFields: scalarFields,
      primaryWebPort: primaryWebPort,
      storageSlots: storageSlots,
      supportsAdditionalHostMount: supportsAdditionalHostMount,
      supportsRunAs568: supportsRunAs568,
      supportsGpuPassthrough: supportsGpu,
      hasAvailableGpus: gpuChoices.isNotEmpty,
      requiresNativeWebUi: complexReasons.isNotEmpty,
      complexSchemaReasons: complexReasons,
      nativeInstallUri: nativeInstallUri,
    );
  }

  /// Validates user inputs and compiles the final `app.create` `values` map.
  CatalogValuesBuildResult buildValues({
    required CatalogLightFormPlan plan,
    required String appName,
    String? timezone,
    Map<String, dynamic> scalarInputs = const {},
    int? webPort,
    Map<String, String> storageHostPaths = const {},
    CatalogAdditionalMount? additionalMount,
    List<CatalogAdditionalMount> additionalMounts = const [],
    List<DatasetSpaceSummary> datasets = const [],
    bool enableGpuPassthrough = false,
    Set<int> usedPorts = const {},
  }) {
    final cleanName = appName.trim().toLowerCase();
    if (cleanName.isEmpty) {
      return const CatalogValuesBuildResult(
        appName: '',
        values: {},
        grantAclMountPaths: [],
        validationError: 'App name cannot be empty.',
      );
    }
    if (!RegExp(r'^[a-z0-9][a-z0-9-]{0,38}[a-z0-9]$|^[a-z0-9]$')
        .hasMatch(cleanName)) {
      return CatalogValuesBuildResult(
        appName: cleanName,
        values: const {},
        grantAclMountPaths: const [],
        validationError:
            'App name must use lowercase letters, numbers, and hyphens.',
      );
    }

    final values = _deepCloneMap(plan.details.defaultValues);

    if (plan.hasTimezoneQuestion) {
      final tz = (timezone ?? plan.defaultTimezone).trim();
      values['TZ'] = tz.isNotEmpty ? tz : 'Etc/UTC';
    }

    // Apply & validate scalar fields
    for (final field in plan.scalarFields) {
      final provided = scalarInputs.containsKey(field.key)
          ? scalarInputs[field.key]
          : field.defaultValue;

      if (field.required) {
        if (provided == null ||
            (provided is String && provided.trim().isEmpty)) {
          return CatalogValuesBuildResult(
            appName: cleanName,
            values: const {},
            grantAclMountPaths: const [],
            validationError: 'Required field "${field.label}" cannot be empty.',
          );
        }
      }

      if (field.section.isNotEmpty) {
        final secMap = values[field.section] is Map
            ? Map<String, dynamic>.from(values[field.section] as Map)
            : <String, dynamic>{};
        secMap[field.variable] = provided;
        values[field.section] = secMap;
      } else {
        values[field.variable] = provided;
      }
    }

    // Apply & validate primary WebUI port
    if (plan.primaryWebPort != null && webPort != null) {
      if (webPort < 1024 || webPort > 65535) {
        return CatalogValuesBuildResult(
          appName: cleanName,
          values: const {},
          grantAclMountPaths: const [],
          validationError: 'Host port must be between 1024 and 65535.',
        );
      }
      if (usedPorts.contains(webPort)) {
        return CatalogValuesBuildResult(
          appName: cleanName,
          values: const {},
          grantAclMountPaths: const [],
          validationError: 'Port $webPort is already used by another TrueNAS app.',
        );
      }
      final netMap = values['network'] is Map
          ? Map<String, dynamic>.from(values['network'] as Map)
          : <String, dynamic>{};
      final portMap = netMap[plan.primaryWebPort!.variable] is Map
          ? Map<String, dynamic>.from(
              netMap[plan.primaryWebPort!.variable] as Map,
            )
          : <String, dynamic>{};
      portMap['bind_mode'] = 'published';
      portMap['port_number'] = webPort;
      netMap[plan.primaryWebPort!.variable] = portMap;
      values['network'] = netMap;
    }

    // Apply storage host paths & record paths needing UID 568 ACL
    final allAdditionalMounts = <CatalogAdditionalMount>[
      if (additionalMount != null && additionalMount.hostPath.trim().isNotEmpty)
        additionalMount,
      for (final m in additionalMounts)
        if (m.hostPath.trim().isNotEmpty) m,
    ];
    final aclPaths = <String>[];
    if (storageHostPaths.isNotEmpty || allAdditionalMounts.isNotEmpty) {
      final storageMap = values['storage'] is Map
          ? Map<String, dynamic>.from(values['storage'] as Map)
          : <String, dynamic>{};

      for (final entry in storageHostPaths.entries) {
        final rawPath = entry.value.trim();
        if (rawPath.isEmpty) continue;
        final eval = DatasetWritePolicy.evaluateMountPath(
          path: rawPath,
          datasets: datasets,
        );
        if (!eval.isValidMntPath) {
          return CatalogValuesBuildResult(
            appName: cleanName,
            values: const {},
            grantAclMountPaths: const [],
            validationError:
                'Mount path must start with /mnt/ and cannot contain "..".',
          );
        }
        if (eval.isProtected) {
          final dsLabel = eval.matchedDataset?.smbShare?.name ??
              eval.matchedDataset?.dataset.name ??
              eval.normalizedPath;
          return CatalogValuesBuildResult(
            appName: cleanName,
            values: const {},
            grantAclMountPaths: const [],
            validationError:
                'Blocked automatic ACL mutation on Read-Only Protected dataset "$dsLabel" (${eval.normalizedPath}). Select a writable space instead.',
          );
        }
        final hostPath = eval.normalizedPath;
        final existing = storageMap[entry.key] is Map
            ? Map<String, dynamic>.from(storageMap[entry.key] as Map)
            : <String, dynamic>{};
        final updatedSlot = <String, dynamic>{
          if (existing.containsKey('mount_path'))
            'mount_path': existing['mount_path'],
          'type': 'host_path',
          'host_path_config': {
            'acl_enable': false,
            'path': hostPath,
          },
        };
        storageMap[entry.key] = updatedSlot;
        if (!aclPaths.contains(hostPath)) aclPaths.add(hostPath);
      }

      if (allAdditionalMounts.isNotEmpty) {
        final addList = storageMap['additional_storage'] is List
            ? List<dynamic>.from(storageMap['additional_storage'] as List)
            : <dynamic>[];
        final seenMountPaths = <String>{};
        for (final mount in allAdditionalMounts) {
          final eval = DatasetWritePolicy.evaluateMountPath(
            path: mount.hostPath,
            datasets: datasets,
          );
          if (!eval.isValidMntPath) {
            return CatalogValuesBuildResult(
              appName: cleanName,
              values: const {},
              grantAclMountPaths: const [],
              validationError:
                  'Mount path must start with /mnt/ and cannot contain "..".',
            );
          }
          final containerPath = mount.mountPath.trim();
          final segments = containerPath.split('/');
          if (!containerPath.startsWith('/') ||
              containerPath.length < 2 ||
              segments.any((s) => s == '..' || s == '.')) {
            return CatalogValuesBuildResult(
              appName: cleanName,
              values: const {},
              grantAclMountPaths: const [],
              validationError:
                  'Container mount path must be an absolute path like /media.',
            );
          }
          if (!seenMountPaths.add(containerPath)) {
            return CatalogValuesBuildResult(
              appName: cleanName,
              values: const {},
              grantAclMountPaths: const [],
              validationError:
                  'Duplicate container mount path "$containerPath".',
            );
          }
          if (eval.isProtected && !mount.readOnly) {
            final dsLabel = eval.matchedDataset?.smbShare?.name ??
                eval.matchedDataset?.dataset.name ??
                eval.normalizedPath;
            return CatalogValuesBuildResult(
              appName: cleanName,
              values: const {},
              grantAclMountPaths: const [],
              validationError:
                  'Blocked automatic ACL mutation on Read-Only Protected dataset "$dsLabel" (${eval.normalizedPath}). Switch to read-only mount or pick a writable space.',
            );
          }
          addList.add({
            'type': 'host_path',
            'read_only': mount.readOnly,
            'mount_path': containerPath,
            'host_path_config': {
              'acl_enable': false,
              'path': eval.normalizedPath,
            },
          });
          // Only request automatic UID 568 ACL grant for non-protected, writable mounts.
          if (!mount.readOnly &&
              !eval.isProtected &&
              !aclPaths.contains(eval.normalizedPath)) {
            aclPaths.add(eval.normalizedPath);
          }
        }
        storageMap['additional_storage'] = addList;
      }

      values['storage'] = storageMap;
    }

    // Apply GPU passthrough if requested & supported
    if (enableGpuPassthrough && plan.supportsGpuPassthrough) {
      final resMap = values['resources'] is Map
          ? Map<String, dynamic>.from(values['resources'] as Map)
          : <String, dynamic>{};
      final gpuMap = resMap['gpus'] is Map
          ? Map<String, dynamic>.from(resMap['gpus'] as Map)
          : <String, dynamic>{};
      gpuMap['use_all_gpus'] = true;
      resMap['gpus'] = gpuMap;
      values['resources'] = resMap;
    }

    return CatalogValuesBuildResult(
      appName: cleanName,
      values: values,
      grantAclMountPaths: aclPaths,
    );
  }

  /// Transparent Dry-Run plan for installing an official TrueNAS Catalog app.
  ExecutionPlan buildInstallPlan({
    required CatalogAppSummaryDto summary,
    required CatalogValuesBuildResult built,
    int? webPort,
  }) {
    final steps = <ExecutionStep>[
      for (final p in built.grantAclMountPaths)
        ExecutionStep(
          plainTitle: 'Grant app service account (UID 568) access to $p',
          rpcMethod: 'filesystem.setacl',
          rpcParamsPreview: [
            {'path': p, 'uid': 568, 'perms': 'MODIFY'},
          ],
        ),
      ExecutionStep(
        plainTitle:
            'Install official TrueNAS app "${summary.title}" as "${built.appName}"',
        rpcMethod: 'app.create',
        rpcParamsPreview: [
          {
            'app_name': built.appName,
            'catalog_app': summary.name,
            'train': summary.train,
            'custom_app': false,
            'web_port': ?webPort,
          },
        ],
      ),
    ];

    return ExecutionPlan(
      title: 'Install Official App ${summary.title} ("${built.appName}")',
      summary:
          'Installs "${summary.title}" directly from the official TrueNAS Catalog with native upgrade and rollback support.',
      steps: steps,
      warnings: summary.risks,
    );
  }

  /// Transparent Dry-Run plan for rolling back an official TrueNAS Catalog app.
  ExecutionPlan buildRollbackPlan({
    required String appName,
    required String targetVersion,
    bool rollbackSnapshot = true,
  }) {
    return ExecutionPlan(
      title: 'Roll Back App "$appName" to $targetVersion',
      summary:
          'Rolls back official app "$appName" to previous catalog version $targetVersion.',
      steps: [
        ExecutionStep(
          plainTitle: 'Roll back official app "$appName" to $targetVersion',
          rpcMethod: 'app.rollback',
          rpcParamsPreview: [
            appName,
            {
              'app_version': targetVersion,
              'rollback_snapshot': rollbackSnapshot,
            },
          ],
          isDestructive: rollbackSnapshot,
        ),
      ],
      warnings: [
        if (rollbackSnapshot)
          'Rolling back app snapshots may revert internal app configuration changes made after $targetVersion.',
      ],
    );
  }

  /// Transparent Dry-Run plan for one-way conversion from Official Catalog to
  /// Custom Compose (`app.convert_to_custom`).
  ExecutionPlan buildConvertToCustomPlan(String appName) {
    return ExecutionPlan(
      title: 'Convert "$appName" to Custom Compose',
      summary:
          'Converts official app "$appName" into an editable Custom Docker Compose app so you can freely modify YAML and images.',
      steps: [
        ExecutionStep(
          plainTitle: 'Convert "$appName" to Custom Compose',
          rpcMethod: 'app.convert_to_custom',
          rpcParamsPreview: [appName],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'This conversion is one-way and cannot be reversed. Official Catalog automatic upgrades and version rollbacks will no longer apply to this app.',
      ],
    );
  }

  /// Transparent Dry-Run plan for pulling latest images & redeploying Custom Compose.
  ExecutionPlan buildPullImagesPlan({
    required String appName,
    required List<OutdatedAppImageDto> outdatedImages,
  }) {
    return ExecutionPlan(
      title: 'Update Container Images for "$appName"',
      summary:
          'Pulls newer Docker images and redeploys "$appName" while keeping your mounted data intact.',
      steps: [
        ExecutionStep(
          plainTitle: 'Pull latest images and redeploy "$appName"',
          rpcMethod: 'app.pull_images',
          rpcParamsPreview: [
            appName,
            {
              'redeploy': true,
              'images': outdatedImages.map((e) => e.imageName).toList(),
            },
          ],
        ),
      ],
    );
  }

  static bool _hasNonEmptyValue(dynamic v) {
    if (v == null) return false;
    if (v is String) return v.trim().isNotEmpty;
    if (v is List) return v.isNotEmpty;
    if (v is Map) return v.isNotEmpty;
    return true;
  }

  static int _findFreePort(int preferred, Set<int> usedPorts) {
    var candidate = preferred;
    while (usedPorts.contains(candidate) && candidate < 65000) {
      candidate++;
    }
    return candidate;
  }

  static Map<String, dynamic> _deepCloneMap(Map<String, dynamic> src) {
    final out = <String, dynamic>{};
    for (final entry in src.entries) {
      out[entry.key] = _deepCloneValue(entry.value);
    }
    return out;
  }

  static dynamic _deepCloneValue(dynamic v) {
    if (v is Map) {
      return _deepCloneMap(Map<String, dynamic>.from(v));
    }
    if (v is List) {
      return v.map(_deepCloneValue).toList();
    }
    return v;
  }
}
