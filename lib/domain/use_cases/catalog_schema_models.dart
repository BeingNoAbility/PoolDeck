part of 'catalog_schema_extractor.dart';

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
    this.requiresAdditionalHostMount = false,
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
  final bool requiresAdditionalHostMount;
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

