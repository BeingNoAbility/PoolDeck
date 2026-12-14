import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/services/demo/truenas_schema_validator.dart';

import '../fakes/strict_demo_server.dart';

/// Mutant-kill self-tests for [StrictTrueNasSchemaValidator].
///
/// Proves that our strict validator actually catches every class of real
/// TrueNAS JSON-RPC protocol bug (never silently passing broken payloads).
void main() {
  group('StrictTrueNasSchemaValidator Mutant-Kill Self-Tests', () {
    late StrictTrueNasSchemaValidator v25;
    late StrictTrueNasSchemaValidator v27;

    setUp(() {
      v25 = createOfficialSchemaValidator(versionString: 'TrueNAS-25.10.7');
      v27 = createOfficialSchemaValidator(versionString: 'TrueNAS-27.0.0');
    });

    test('Mutant 1: Unknown 27.0 method called on TrueNAS 25.10.7 fails -32601', () {
      final err = v25.validateCall(
        method: 'sharing.s3.query',
        params: const [],
        isReadOnlySession: false,
      );
      expect(err, isNotNull);
      expect(err!.code, -32601);
    });

    test('Mutant 2: Removed enable_smb1 sent to smb.update on TrueNAS 27.0.0 fails additionalProperties', () {
      // Valid on 25.10.7
      expect(
        v25.validateCall(
          method: 'smb.update',
          params: [
            {'enable_smb1': false},
          ],
          isReadOnlySession: false,
        ),
        isNull,
      );
      // Killed on 27.0.0!
      final err27 = v27.validateCall(
        method: 'smb.update',
        params: [
          {'enable_smb1': false},
        ],
        isReadOnlySession: false,
      );
      expect(err27, isNotNull);
      expect(err27!.code, -32602);
      expect(err27.message, contains('Additional properties are not allowed'));

      // Valid replacement minimum_protocol passes on 27.0.0
      expect(
        v27.validateCall(
          method: 'smb.update',
          params: [
            {'minimum_protocol': 'SMB3'},
          ],
          isReadOnlySession: false,
        ),
        isNull,
      );
      // Bad enum value killed on 27.0.0!
      final badEnum = v27.validateCall(
        method: 'smb.update',
        params: [
          {'minimum_protocol': 'SMB4'},
        ],
        isReadOnlySession: false,
      );
      expect(badEnum, isNotNull);
      expect(badEnum!.code, -32602);
      expect(badEnum.message, contains('enum'));
    });

    test('Mutant 3: Unknown key & non-namespaced user_properties key fail on pool.dataset.create while valid comments + colon key pass', () {
      final errUnknown = v27.validateCall(
        method: 'pool.dataset.create',
        params: [
          {'name': 'tank/photos', 'nonexistent_zfs_key': 'bad'},
        ],
        isReadOnlySession: false,
      );
      expect(errUnknown, isNotNull);
      expect(errUnknown!.code, -32602);
      expect(
        errUnknown.message,
        contains('Additional properties are not allowed'),
      );

      // ZFS user_properties keys MUST match `.*:.*`
      final errNoColon = v27.validateCall(
        method: 'pool.dataset.create',
        params: [
          {
            'name': 'tank/photos',
            'user_properties': [
              {'key': 'comments', 'value': 'invalid without colon'},
            ],
          },
        ],
        isReadOnlySession: false,
      );
      expect(errNoColon, isNotNull);
      expect(errNoColon!.code, -32602);
      expect(errNoColon.message, contains('pattern'));

      // Valid top-level comments + colon-namespaced user_properties passes
      expect(
        v27.validateCall(
          method: 'pool.dataset.create',
          params: [
            {
              'name': 'tank/photos',
              'comments': '[PoolDeck] Family Photos',
              'user_properties': [
                {'key': 'org.pooldeck:space', 'value': 'photos'},
              ],
            },
          ],
          isReadOnlySession: false,
        ),
        isNull,
      );
    });

    test('Mutant 4: Invalid S3 bucket DNS pattern, length, or missing owner is killed', () {
      final badUpper = v27.validateCall(
        method: 'sharing.s3.create',
        params: [
          {'name': 'Invalid_Bucket!', 'layout': 'BUCKET', 'owner': 'apps'},
        ],
        isReadOnlySession: false,
      );
      expect(badUpper, isNotNull);
      expect(badUpper!.code, -32602);
      expect(badUpper.message, contains('pattern'));

      final badTooShort = v27.validateCall(
        method: 'sharing.s3.create',
        params: [
          {'name': 'ab', 'layout': 'BUCKET', 'owner': 'apps'},
        ],
        isReadOnlySession: false,
      );
      expect(badTooShort, isNotNull);
      expect(badTooShort!.code, -32602);

      final missingOwner = v27.validateCall(
        method: 'sharing.s3.create',
        params: [
          {'name': 'photos-backup-01', 'layout': 'BUCKET'},
        ],
        isReadOnlySession: false,
      );
      expect(missingOwner, isNotNull);
      expect(missingOwner!.code, -32602);
      expect(missingOwner.message, contains('owner'));

      // Valid bucket passes
      expect(
        v27.validateCall(
          method: 'sharing.s3.create',
          params: [
            {'name': 'photos-backup-01', 'layout': 'BUCKET', 'owner': 'apps'},
          ],
          isReadOnlySession: false,
        ),
        isNull,
      );
    });

    test('Mutant 5: Missing required positional or object property is killed', () {
      // Missing required positional id on container.delete
      final missingPos = v27.validateCall(
        method: 'container.delete',
        params: const [],
        isReadOnlySession: false,
      );
      expect(missingPos, isNotNull);
      expect(missingPos!.code, -32602);

      // Missing required object property `name` on sharing.s3.create
      final missingKey = v27.validateCall(
        method: 'sharing.s3.create',
        params: [
          {'layout': 'BUCKET'},
        ],
        isReadOnlySession: false,
      );
      expect(missingKey, isNotNull);
      expect(missingKey!.code, -32602);
      expect(missingKey.message, contains('Missing required'));
    });

    test('Mutant 6: Too many positional arguments & wrong primitive types are killed', () {
      final tooMany = v27.validateCall(
        method: 'core.ping',
        params: const ['unexpected'],
        isReadOnlySession: false,
      );
      expect(tooMany, isNotNull);
      expect(tooMany!.code, -32602);

      final wrongType = v27.validateCall(
        method: 'container.delete',
        params: const ['not-an-int'],
        isReadOnlySession: false,
      );
      expect(wrongType, isNotNull);
      expect(wrongType!.code, -32602);
    });

    test('Mutant 7: Write RPC called under READONLY_ADMIN session is killed with -32000 EACCES', () {
      final writeBlocked = v27.validateCall(
        method: 'sharing.smb.create',
        params: [
          {'name': 'test', 'path': '/mnt/tank/test'},
        ],
        isReadOnlySession: true,
      );
      expect(writeBlocked, isNotNull);
      expect(writeBlocked!.code, -32000);
      expect(writeBlocked.message, contains('EACCES'));

      // Official write-role interface check blocked under READONLY_ADMIN!
      final pendingBlocked = v27.validateCall(
        method: 'interface.has_pending_changes',
        params: const [],
        isReadOnlySession: true,
      );
      expect(pendingBlocked, isNotNull);
      expect(pendingBlocked!.code, -32000);

      // Read-only query permitted
      expect(
        v27.validateCall(
          method: 'pool.query',
          params: const [],
          isReadOnlySession: true,
        ),
        isNull,
      );
    });

    test('Mutant 8: 25.10 auth.login_ex rejects 27.0-only reconnect_token via discriminator oneOf', () {
      final err25 = v25.validateCall(
        method: 'auth.login_ex',
        params: [
          {
            'mechanism': 'PASSWORD_PLAIN',
            'username': 'truenas_admin',
            'password': 'demo-password',
            'login_options': {'reconnect_token': true},
          },
        ],
        isReadOnlySession: false,
      );
      expect(err25, isNotNull);
      expect(err25!.code, -32602);

      // Valid on 27.0.0!
      expect(
        v27.validateCall(
          method: 'auth.login_ex',
          params: [
            {
              'mechanism': 'PASSWORD_PLAIN',
              'username': 'truenas_admin',
              'password': 'demo-password',
              'login_options': {'reconnect_token': true},
            },
          ],
          isReadOnlySession: false,
        ),
        isNull,
      );
    });

    test('Mutant 9: Misspelled key inside container.delete options is killed', () {
      final err = v27.validateCall(
        method: 'container.delete',
        params: [
          1,
          {'force': false, 'destroy_children': true},
        ],
        isReadOnlySession: false,
      );
      expect(err, isNotNull);
      expect(err!.code, -32602);
      expect(err.message, contains('Additional properties'));
    });

    test('core.get_methods response omits write methods when isReadOnlySession is true', () {
      final roMethods =
          v27.buildCoreGetMethodsResponse(isReadOnlySession: true);
      expect(roMethods.containsKey('pool.query'), isTrue);
      expect(roMethods.containsKey('sharing.s3.query'), isTrue);
      expect(roMethods.containsKey('sharing.s3.create'), isFalse);
      expect(roMethods.containsKey('interface.has_pending_changes'), isFalse);
    });
  });
}
