import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';

/// Safety level assigned to any TrueNAS Pool, Dataset, or Share.
enum GuardrailStatus {
  /// Explicitly created/managed by PoolDeck (`[PoolDeck]` marker).
  managed,

  /// Clean standard configuration compatible with PoolDeck's simplified model.
  standardEditable,

  /// Complex native/enterprise setup protected from accidental overwrite.
  readOnlyProtected,
}

class GuardrailAssessment {
  const GuardrailAssessment({
    required this.status,
    required this.reasons,
    required this.nativeWebUiUri,
    this.reasonCodes = const [],
  });

  final GuardrailStatus status;
  final List<String> reasons;
  final List<GuardrailReasonCode> reasonCodes;
  final Uri nativeWebUiUri;

  bool get isReadOnly => status == GuardrailStatus.readOnlyProtected;

  /// Returns localized reasons from typed [reasonCodes] (exhaustive compile-time
  /// translations), falling back to raw [reasons] only for synthetic fixtures.
  List<String> localizedReasons({required bool isZh}) {
    if (reasonCodes.isNotEmpty) {
      return reasonCodes
          .map((code) => code.toLocalized(isZh: isZh))
          .toList(growable: false);
    }
    return reasons;
  }
}

/// Evaluates TrueNAS pools, datasets, and ACLs as a stateless Single Source of
/// Truth to enforce PoolDeck's Read-Only Safety Guardrails.
class GuardrailEvaluator {
  const GuardrailEvaluator();

  static const String managedMarker = kPoolDeckManagedMarker;
  static const int _maxSimpleAceCount = 12;

  /// Evaluates whether a storage pool topology is safe for simplified
  /// management or should be protected in read-only mode.
  GuardrailAssessment evaluatePool({
    required PoolDto pool,
    required Uri baseWebUiUri,
  }) {
    final codes = <GuardrailReasonCode>[];

    if (pool.specialVdevs.isNotEmpty) {
      codes.add(const SpecialVdevReason());
    }
    if (pool.dedupVdevs.isNotEmpty) {
      codes.add(const DedupVdevReason());
    }
    for (final vdev in pool.dataVdevs) {
      if (vdev.type.startsWith('DRAID')) {
        codes.add(DraidTopologyReason(vdev.type));
      }
    }
    final distinctDataTypes = pool.dataVdevs.map((v) => v.type).toSet();
    if (distinctDataTypes.length > 1) {
      codes.add(MixedDataVdevTypesReason(distinctDataTypes.toList()));
    }

    final nativeUri = baseWebUiUri.replace(path: '/storage');

    if (codes.isNotEmpty) {
      final uniqueCodes = codes.toSet().toList(growable: false);
      return GuardrailAssessment(
        status: GuardrailStatus.readOnlyProtected,
        reasonCodes: uniqueCodes,
        reasons: uniqueCodes.map((c) => c.toEnglish()).toList(growable: false),
        nativeWebUiUri: nativeUri,
      );
    }

    return GuardrailAssessment(
      status: GuardrailStatus.standardEditable,
      reasonCodes: const [],
      reasons: const [],
      nativeWebUiUri: nativeUri,
    );
  }

  /// Evaluates a Dataset + optional ACL + optional SMB share to decide whether
  /// simplified permission editing is safe.
  ///
  /// When [familyUserUids] is supplied on an external (non-`pooldeck:managed`)
  /// dataset, any custom local group (other than builtin admins 544 / builtin
  /// users 545) or service/non-family user (e.g. `apps` UID/GID 568) triggers
  /// Read-Only Protection so simplified edits never silently wipe app or
  /// custom group permissions.
  GuardrailAssessment evaluateDataset({
    required DatasetDto dataset,
    FilesystemAclDto? acl,
    SmbShareDto? smbShare,
    required Uri baseWebUiUri,
    Set<int>? familyUserUids,
  }) {
    final codes = <GuardrailReasonCode>[];
    final hasMarker = dataset.comments.contains(managedMarker) ||
        (smbShare?.comment.contains(managedMarker) ?? false);

    if (dataset.isZvol) {
      codes.add(const BlockZvolReason());
    }
    if (isSystemInternalDatasetName(dataset.name)) {
      codes.add(const SystemInternalDatasetReason());
    }
    if (dataset.locked) {
      codes.add(const EncryptedLockedReason());
    }
    final isPosixDataset = dataset.aclType == 'POSIX' ||
        dataset.aclType == 'POSIX1E' ||
        acl?.aclType == 'POSIX1E' ||
        acl?.aclType == 'POSIX';
    if (isPosixDataset) {
      codes.add(const PosixAclReason());
    }

    if (acl != null && !acl.trivial && !isPosixDataset) {
      if (acl.entries.length > _maxSimpleAceCount) {
        codes.add(ComplexAceCountReason(acl.entries.length));
      }
      for (final entry in acl.entries) {
        if (entry.type == 'DENY') {
          codes.add(const DenyAceReason());
        }
        if (entry.hasAdvancedFlags) {
          codes.add(const CustomInheritanceFlagsReason());
        }
        final who = entry.who ?? '';
        if (who.contains('\\') || who.contains('@') && !who.endsWith('@')) {
          codes.add(ExternalDirectoryIdentityReason(who));
        }
        // TrueNAS domain-mapped IDs typically reside in high ranges (> 100000).
        if (entry.id != null && entry.id! >= 100000) {
          codes.add(DirectoryServiceUidReason(entry.id!));
        }

        // Protect non-PoolDeck datasets containing custom local groups or
        // service accounts (e.g. TrueNAS `apps` UID/GID 568) from accidental
        // simplified ACL overwrites. Managed spaces preserve these ACEs via
        // merge-preserving compilation.
        if (!hasMarker) {
          final tag = entry.tag.toUpperCase();
          final id = entry.id;
          if (tag == 'GROUP' && id != null && id != 544 && id != 545 && id < 100000) {
            codes.add(ExternalServiceGroupReason(id, isApps: id == 568));
          } else if (tag == 'USER' && id != null && id < 100000) {
            final isServiceUid = id == 568 || id < 1000;
            final isUnknownNonFamilyUser =
                familyUserUids != null && !familyUserUids.contains(id);
            if (isServiceUid || isUnknownNonFamilyUser) {
              codes.add(ExternalServiceUserReason(id, isApps: id == 568));
            }
          }
        }
      }
    }

    final nativeUri = baseWebUiUri.replace(path: '/datasets');

    if (codes.isNotEmpty) {
      final uniqueCodes = codes.toSet().toList(growable: false);
      return GuardrailAssessment(
        status: GuardrailStatus.readOnlyProtected,
        reasonCodes: uniqueCodes,
        reasons: uniqueCodes.map((c) => c.toEnglish()).toList(growable: false),
        nativeWebUiUri: nativeUri,
      );
    }

    return GuardrailAssessment(
      status: hasMarker
          ? GuardrailStatus.managed
          : GuardrailStatus.standardEditable,
      reasonCodes: const [],
      reasons: const [],
      nativeWebUiUri: nativeUri,
    );
  }
}
