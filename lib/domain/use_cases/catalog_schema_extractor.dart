import 'dart:math';

import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

part 'catalog_schema_models.dart';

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

    final scalar = _extractScalarFields(details);
    final primaryWebPort = _extractPrimaryWebPort(
      byVar: byVar,
      defaultValues: details.defaultValues,
      usedPorts: usedPorts,
    );
    final storage = _extractStorageSlots(
      byVar: byVar,
      defaultValues: details.defaultValues,
    );

    final supportsRunAs568 = byVar.containsKey('run_as');
    final resourcesQ = byVar['resources'];
    final supportsGpu = resourcesQ != null &&
        resourcesQ.attrs.any((a) => a.variable == 'gpus');
    final nativeInstallUri = nativeWebUiUri?.replace(
      path:
          '/ui/apps/available/${details.summary.train}/${details.summary.name}/install',
    );

    return CatalogLightFormPlan(
      details: details,
      hasTimezoneQuestion: hasTz,
      defaultTimezone: effectiveTz,
      scalarFields: scalar.fields,
      primaryWebPort: primaryWebPort,
      storageSlots: storage.slots,
      supportsAdditionalHostMount: storage.supportsAdditionalHostMount,
      requiresAdditionalHostMount: storage.requiresAdditionalHostMount,
      supportsRunAs568: supportsRunAs568,
      supportsGpuPassthrough: supportsGpu,
      hasAvailableGpus: gpuChoices.isNotEmpty,
      requiresNativeWebUi: scalar.complexReasons.isNotEmpty,
      complexSchemaReasons: scalar.complexReasons,
      nativeInstallUri: nativeInstallUri,
    );
  }

  ({List<CatalogScalarField> fields, List<String> complexReasons})
      _extractScalarFields(CatalogAppDetailsDto details) {
    final fields = <CatalogScalarField>[];
    final complexReasons = <String>[];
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
            final isUsefulToggle =
                attr.type == 'boolean' && !attr.hasShowIf && attr.variable == 'enable_ml';
            if (attr.required || isUsefulToggle) {
              fields.add(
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
          fields.add(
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
    return (fields: fields, complexReasons: complexReasons);
  }

  CatalogPortField? _extractPrimaryWebPort({
    required Map<String, CatalogQuestionDto> byVar,
    required Map<String, dynamic> defaultValues,
    required Set<int> usedPorts,
  }) {
    final netQ = byVar['network'];
    if (netQ == null) return null;
    final netDefaults = defaultValues['network'] is Map
        ? Map<String, dynamic>.from(defaultValues['network'] as Map)
        : const <String, dynamic>{};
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
    if (portDict == null) return null;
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
    if (defPort == null || defPort <= 0) return null;
    return CatalogPortField(
      variable: portDict.variable,
      label: portDict.label,
      defaultPort: defPort,
      suggestedPort: _findFreePort(defPort, usedPorts),
      hasPortConflict: usedPorts.contains(defPort),
    );
  }

  ({
    List<CatalogStorageSlot> slots,
    bool supportsAdditionalHostMount,
    bool requiresAdditionalHostMount,
  }) _extractStorageSlots({
    required Map<String, CatalogQuestionDto> byVar,
    required Map<String, dynamic> defaultValues,
  }) {
    final slots = <CatalogStorageSlot>[];
    var supportsAdditionalHostMount = false;
    var requiresAdditionalHostMount = false;
    final storageQ = byVar['storage'];
    final storageDefaults = defaultValues['storage'] is Map
        ? Map<String, dynamic>.from(defaultValues['storage'] as Map)
        : const <String, dynamic>{};
    if (storageQ != null) {
      for (final attr in storageQ.attrs) {
        if (attr.variable == 'additional_storage' && attr.type == 'list') {
          supportsAdditionalHostMount = true;
          if (attr.required || attr.minItems > 0) {
            requiresAdditionalHostMount = true;
          }
          continue;
        }
        if (attr.type != 'dict') continue;
        final typeAttr = attr.attrs.cast<CatalogQuestionDto?>().firstWhere(
              (a) => a != null && a.variable == 'type',
              orElse: () => null,
            );
        if (typeAttr == null ||
            !typeAttr.enumValues.any((e) => e.value == 'host_path')) {
          continue;
        }
        final defEntry = storageDefaults[attr.variable] is Map
            ? Map<String, dynamic>.from(storageDefaults[attr.variable] as Map)
            : const <String, dynamic>{};
        slots.add(
          CatalogStorageSlot(
            variable: attr.variable,
            label: attr.label,
            description: attr.description,
            defaultType: defEntry['type']?.toString() ?? 'ix_volume',
            mountPathHint: defEntry['mount_path']?.toString(),
            isPrimaryDataSlot:
                _primaryDataSlotNames.contains(attr.variable.toLowerCase()),
          ),
        );
      }
    }
    slots.sort((a, b) {
      if (a.isPrimaryDataSlot != b.isPrimaryDataSlot) {
        return a.isPrimaryDataSlot ? -1 : 1;
      }
      return a.variable.compareTo(b.variable);
    });
    return (
      slots: slots,
      supportsAdditionalHostMount: supportsAdditionalHostMount,
      requiresAdditionalHostMount: requiresAdditionalHostMount,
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
    CatalogValuesBuildResult invalid(String message) => CatalogValuesBuildResult(
          appName: cleanName,
          values: const {},
          grantAclMountPaths: const [],
          validationError: message,
        );

    if (cleanName.isEmpty) return invalid('App name cannot be empty.');
    if (!RegExp(r'^[a-z0-9][a-z0-9-]{0,38}[a-z0-9]$|^[a-z0-9]$')
        .hasMatch(cleanName)) {
      return invalid('App name must use lowercase letters, numbers, and hyphens.');
    }

    final values = _deepCloneMap(plan.details.defaultValues);
    if (plan.hasTimezoneQuestion) {
      final tz = (timezone ?? plan.defaultTimezone).trim();
      values['TZ'] = tz.isNotEmpty ? tz : 'Etc/UTC';
    }

    final scalarErr = _applyScalarInputs(
      plan: plan,
      scalarInputs: scalarInputs,
      values: values,
    );
    if (scalarErr != null) return invalid(scalarErr);

    final portErr = _applyWebPort(
      plan: plan,
      webPort: webPort,
      usedPorts: usedPorts,
      values: values,
    );
    if (portErr != null) return invalid(portErr);

    final allAdditionalMounts = <CatalogAdditionalMount>[
      if (additionalMount != null && additionalMount.hostPath.trim().isNotEmpty)
        additionalMount,
      for (final m in additionalMounts)
        if (m.hostPath.trim().isNotEmpty) m,
    ];
    if (plan.requiresAdditionalHostMount && allAdditionalMounts.isEmpty) {
      return invalid('At least one host folder mount is required.');
    }
    final aclPaths = <String>[];
    if (storageHostPaths.isNotEmpty || allAdditionalMounts.isNotEmpty) {
      final storageMap = values['storage'] is Map
          ? Map<String, dynamic>.from(values['storage'] as Map)
          : <String, dynamic>{};
      final slotErr = _applyStorageHostPaths(
        storageHostPaths: storageHostPaths,
        datasets: datasets,
        storageMap: storageMap,
        aclPaths: aclPaths,
      );
      if (slotErr != null) return invalid(slotErr);
      final addErr = _applyAdditionalMounts(
        mounts: allAdditionalMounts,
        datasets: datasets,
        storageMap: storageMap,
        aclPaths: aclPaths,
      );
      if (addErr != null) return invalid(addErr);
      values['storage'] = storageMap;
    }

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

  String? _applyScalarInputs({
    required CatalogLightFormPlan plan,
    required Map<String, dynamic> scalarInputs,
    required Map<String, dynamic> values,
  }) {
    for (final field in plan.scalarFields) {
      final provided = scalarInputs.containsKey(field.key)
          ? scalarInputs[field.key]
          : field.defaultValue;
      if (field.required &&
          (provided == null || (provided is String && provided.trim().isEmpty))) {
        return 'Required field "${field.label}" cannot be empty.';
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
    return null;
  }

  String? _applyWebPort({
    required CatalogLightFormPlan plan,
    required int? webPort,
    required Set<int> usedPorts,
    required Map<String, dynamic> values,
  }) {
    if (plan.primaryWebPort == null || webPort == null) return null;
    if (webPort < 1024 || webPort > 65535) {
      return 'Host port must be between 1024 and 65535.';
    }
    if (usedPorts.contains(webPort)) {
      return 'Port $webPort is already used by another TrueNAS app.';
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
    return null;
  }

  String? _applyStorageHostPaths({
    required Map<String, String> storageHostPaths,
    required List<DatasetSpaceSummary> datasets,
    required Map<String, dynamic> storageMap,
    required List<String> aclPaths,
  }) {
    for (final entry in storageHostPaths.entries) {
      final rawPath = entry.value.trim();
      if (rawPath.isEmpty) continue;
      final eval = DatasetWritePolicy.evaluateMountPath(
        path: rawPath,
        datasets: datasets,
      );
      if (!eval.isValidMntPath) {
        return 'Mount path must start with /mnt/ and cannot contain "..".';
      }
      if (eval.isProtected) {
        final dsLabel = eval.matchedDataset?.smbShare?.name ??
            eval.matchedDataset?.dataset.name ??
            eval.normalizedPath;
        return 'Blocked automatic ACL mutation on Read-Only Protected dataset "$dsLabel" (${eval.normalizedPath}). Select a writable space instead.';
      }
      final hostPath = eval.normalizedPath;
      final existing = storageMap[entry.key] is Map
          ? Map<String, dynamic>.from(storageMap[entry.key] as Map)
          : <String, dynamic>{};
      storageMap[entry.key] = <String, dynamic>{
        if (existing.containsKey('mount_path'))
          'mount_path': existing['mount_path'],
        'type': 'host_path',
        'host_path_config': {'acl_enable': false, 'path': hostPath},
      };
      if (!aclPaths.contains(hostPath)) aclPaths.add(hostPath);
    }
    return null;
  }

  String? _applyAdditionalMounts({
    required List<CatalogAdditionalMount> mounts,
    required List<DatasetSpaceSummary> datasets,
    required Map<String, dynamic> storageMap,
    required List<String> aclPaths,
  }) {
    if (mounts.isEmpty) return null;
    final addList = storageMap['additional_storage'] is List
        ? List<dynamic>.from(storageMap['additional_storage'] as List)
        : <dynamic>[];
    final seenMountPaths = <String>{};
    for (final mount in mounts) {
      final eval = DatasetWritePolicy.evaluateMountPath(
        path: mount.hostPath,
        datasets: datasets,
      );
      if (!eval.isValidMntPath) {
        return 'Mount path must start with /mnt/ and cannot contain "..".';
      }
      final containerPath = mount.mountPath.trim();
      final segments = containerPath.split('/');
      if (!containerPath.startsWith('/') ||
          containerPath.length < 2 ||
          segments.any((s) => s == '..' || s == '.')) {
        return 'Container mount path must be an absolute path like /media.';
      }
      if (!seenMountPaths.add(containerPath)) {
        return 'Duplicate container mount path "$containerPath".';
      }
      if (eval.isProtected && !mount.readOnly) {
        final dsLabel = eval.matchedDataset?.smbShare?.name ??
            eval.matchedDataset?.dataset.name ??
            eval.normalizedPath;
        return 'Blocked automatic ACL mutation on Read-Only Protected dataset "$dsLabel" (${eval.normalizedPath}). Switch to read-only mount or pick a writable space.';
      }
      addList.add({
        'type': 'host_path',
        'read_only': mount.readOnly,
        'mount_path': containerPath,
        'host_path_config': {'acl_enable': false, 'path': eval.normalizedPath},
      });
      if (!mount.readOnly &&
          !eval.isProtected &&
          !aclPaths.contains(eval.normalizedPath)) {
        aclPaths.add(eval.normalizedPath);
      }
    }
    storageMap['additional_storage'] = addList;
    return null;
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
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanGrantAppAclStep,
            {'p0': p},
          ),
          rpcMethod: 'filesystem.setacl',
          rpcParamsPreview: [
            {'path': p, 'uid': 568, 'perms': 'MODIFY'},
          ],
        ),
      ExecutionStep(
        plainTitleMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanInstallOfficialStep,
          {'p0': summary.title, 'p1': built.appName},
        ),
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
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanInstallOfficialTitle,
        {'p0': summary.title, 'p1': built.appName},
      ),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanInstallOfficialSummary,
        {'p0': summary.title},
      ),
      steps: steps,
      warningMessages: summary.risks.map((raw) {
        final norm = raw.trim().toLowerCase();
        if (norm == 'host networking' ||
            norm == 'host_network' ||
            norm.contains('host network')) {
          return const LocalizedMessage(
            DomainModelL10nKey.catHostNetworkingPlainHint,
          );
        }
        return LocalizedMessage.literal(raw);
      }).toList(growable: false),
    );
  }

  /// Transparent Dry-Run plan for rolling back an official TrueNAS Catalog app.
  ExecutionPlan buildRollbackPlan({
    required String appName,
    required String targetVersion,
    bool rollbackSnapshot = true,
  }) {
    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRollbackAppTitle,
        {'p0': appName, 'p1': targetVersion},
      ),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRollbackAppSummary,
        {'p0': appName, 'p1': targetVersion},
      ),
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanRollbackAppStep,
            {'p0': appName, 'p1': targetVersion},
          ),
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
      warningMessages: [
        if (rollbackSnapshot)
          const LocalizedMessage(UseCasePlanL10nKey.ucPlanRollbackAppWarn),
      ],
    );
  }

  /// Transparent Dry-Run plan for one-way conversion from Official Catalog to
  /// Custom Compose (`app.convert_to_custom`).
  ExecutionPlan buildConvertToCustomPlan(String appName) {
    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanConvertCustomTitle,
        {'p0': appName},
      ),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanConvertCustomSummary,
        {'p0': appName},
      ),
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanConvertCustomStep,
            {'p0': appName},
          ),
          rpcMethod: 'app.convert_to_custom',
          rpcParamsPreview: [appName],
          isDestructive: true,
        ),
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanConvertCustomWarn),
      ],
    );
  }

  /// Transparent Dry-Run plan for pulling latest images & redeploying Custom Compose.
  ExecutionPlan buildPullImagesPlan({
    required String appName,
    required List<OutdatedAppImageDto> outdatedImages,
  }) {
    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanPullImagesTitle,
        {'p0': appName},
      ),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanPullImagesSummary,
        {'p0': appName},
      ),
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanPullImagesStep,
            {'p0': appName},
          ),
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
