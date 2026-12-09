import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';

void main() {
  const extractor = CatalogSchemaExtractor();
  late Map<String, dynamic> detailsFixtures;

  setUpAll(() {
    final raw = jsonDecode(
      File('test/fixtures/truenas_25_10_wire_fixtures.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    detailsFixtures = (raw['responses'] as Map<String, dynamic>)['catalog.get_app_details']
        as Map<String, dynamic>;
  });

  group('CatalogSchemaExtractor against Real TrueNAS 25.10.7 Schemas', () {
    test('extracts Jellyfin real schema (port 30013, additional_storage, GPU, zero native fallback)', () {
      final details = CatalogAppDetailsDto.fromJson(
        detailsFixtures['jellyfin'] as Map<String, dynamic>,
      );
      final plan = extractor.extract(
        details,
        nativeWebUiUri: Uri.parse('https://192.0.2.10:443'),
        usedPorts: const {8096},
      );

      expect(plan.requiresNativeWebUi, isFalse);
      expect(plan.hasTimezoneQuestion, isTrue);
      expect(plan.primaryWebPort?.defaultPort, 30013);
      expect(plan.primaryWebPort?.hasPortConflict, isFalse);
      expect(plan.supportsAdditionalHostMount, isTrue);
      expect(plan.supportsGpuPassthrough, isTrue);
      expect(
        plan.nativeInstallUri.toString(),
        'https://192.0.2.10/ui/apps/available/stable/jellyfin/install',
      );

      final built = extractor.buildValues(
        plan: plan,
        appName: 'my-jellyfin',
        timezone: 'Asia/Shanghai',
        webPort: 30013,
        additionalMount: const CatalogAdditionalMount(
          hostPath: '/mnt/tank/media',
          mountPath: '/media',
        ),
        enableGpuPassthrough: true,
      );
      expect(built.isValid, isTrue);
      expect(built.values['TZ'], 'Asia/Shanghai');
      expect((built.values['network'] as Map)['web_port']['port_number'], 30013);
      final addList = (built.values['storage'] as Map)['additional_storage'] as List;
      expect(addList.length, 1);
      expect(addList.first['type'], 'host_path');
      expect(addList.first['mount_path'], '/media');
      expect(addList.first['host_path_config']['path'], '/mnt/tank/media');
      expect((built.values['resources'] as Map)['gpus']['use_all_gpus'], isTrue);
      expect(built.grantAclMountPaths, ['/mnt/tank/media']);
    });

    test('extracts qBittorrent real schema (port conflict auto-suggest + downloads host_path preserves mount_path)', () {
      final details = CatalogAppDetailsDto.fromJson(
        detailsFixtures['qbittorrent'] as Map<String, dynamic>,
      );
      final plan = extractor.extract(
        details,
        usedPorts: const {30024},
      );

      expect(plan.requiresNativeWebUi, isFalse);
      expect(plan.primaryWebPort?.defaultPort, 30024);
      expect(plan.primaryWebPort?.hasPortConflict, isTrue);
      expect(plan.primaryWebPort?.suggestedPort, 30025);
      expect(plan.primaryDataStorageSlot?.variable, 'downloads');

      final built = extractor.buildValues(
        plan: plan,
        appName: 'qb-home',
        webPort: 30025,
        storageHostPaths: const {'downloads': '/mnt/tank/downloads'},
        usedPorts: const {30024},
      );
      expect(built.isValid, isTrue);
      final dlSlot = (built.values['storage'] as Map)['downloads'] as Map;
      expect(dlSlot['type'], 'host_path');
      expect(dlSlot['mount_path'], '/downloads');
      expect(dlSlot['host_path_config']['path'], '/mnt/tank/downloads');
      expect(built.grantAclMountPaths, ['/mnt/tank/downloads']);
    });

    test('extracts Immich real schema (required db_password & redis_password + data host_path)', () {
      final details = CatalogAppDetailsDto.fromJson(
        detailsFixtures['immich'] as Map<String, dynamic>,
      );
      final plan = extractor.extract(details);

      expect(plan.requiresNativeWebUi, isFalse);
      final keys = plan.scalarFields.map((f) => f.key).toList();
      expect(keys, containsAll(['immich.db_password', 'immich.redis_password']));
      expect(plan.primaryDataStorageSlot?.variable, 'data');

      // Missing required passwords must fail validation cleanly
      final invalid = extractor.buildValues(
        plan: plan,
        appName: 'immich-home',
        webPort: 30041,
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.validationError, contains('Required field'));

      // Providing strong generated secrets succeeds
      final dbPass = CatalogSchemaExtractor.generateStrongSecret();
      final redisPass = CatalogSchemaExtractor.generateStrongSecret();
      expect(dbPass.length, 24);
      final valid = extractor.buildValues(
        plan: plan,
        appName: 'immich-home',
        webPort: 30041,
        scalarInputs: {
          'immich.db_password': dbPass,
          'immich.redis_password': redisPass,
        },
        storageHostPaths: const {'data': '/mnt/tank/photos'},
      );
      expect(valid.isValid, isTrue);
      expect((valid.values['immich'] as Map)['db_password'], dbPass);
      expect((valid.values['immich'] as Map)['redis_password'], redisPass);
      expect(valid.grantAclMountPaths, ['/mnt/tank/photos']);
    });

    test('detects complex conditional required show_if schema and links to native TrueNAS WebUI', () {
      final complexDetails = CatalogAppDetailsDto.fromJson({
        'name': 'enterprise-idp',
        'title': 'Enterprise IdP',
        'train': 'community',
        'latest_version': '2.0.0',
        'versions': {
          '2.0.0': {
            'values': {'TZ': 'Etc/UTC', 'idp': <String, dynamic>{}},
            'schema': {
              'questions': [
                {
                  'variable': 'TZ',
                  'label': 'Timezone',
                  'schema': {'type': 'string', 'required': true, 'default': 'Etc/UTC'},
                },
                {
                  'variable': 'idp',
                  'label': 'IdP Settings',
                  'schema': {
                    'type': 'dict',
                    'attrs': [
                      {
                        'variable': 'ldap_bind_dn',
                        'label': 'LDAP Bind DN',
                        'schema': {
                          'type': 'string',
                          'required': true,
                          'show_if': [
                            ['auth_mode', '=', 'ldap'],
                          ],
                        },
                      },
                      {
                        'variable': 'tls_certs',
                        'label': 'Certificates',
                        'schema': {
                          'type': 'list',
                          'required': true,
                        },
                      },
                    ],
                  },
                },
              ],
            },
          },
        },
      });

      final plan = extractor.extract(
        complexDetails,
        nativeWebUiUri: Uri.parse('https://192.0.2.10:8443'),
      );
      expect(plan.requiresNativeWebUi, isTrue);
      expect(plan.complexSchemaReasons.length, 2);
      expect(
        plan.nativeInstallUri.toString(),
        'https://192.0.2.10:8443/ui/apps/available/community/enterprise-idp/install',
      );
    });

    test('lifecycle execution plans localize cleanly to Chinese', () {
      final details = CatalogAppDetailsDto.fromJson(
        detailsFixtures['qbittorrent'] as Map<String, dynamic>,
      );
      final plan = extractor.extract(details);
      final built = extractor.buildValues(
        plan: plan,
        appName: 'qb-home',
        webPort: 30024,
        storageHostPaths: const {'downloads': '/mnt/tank/downloads'},
      );

      final installZh = PoolDeckZhLocalizer.localizePlan(
        extractor.buildInstallPlan(
          summary: details.summary,
          built: built,
          webPort: 30024,
        ),
        isZh: true,
      );
      expect(installZh.title, contains('安装 TrueNAS 官方应用'));
      expect(installZh.summary, contains('TrueNAS 官方应用商店'));

      final rbZh = PoolDeckZhLocalizer.localizePlan(
        extractor.buildRollbackPlan(appName: 'qb-home', targetVersion: '1.4.20'),
        isZh: true,
      );
      expect(rbZh.title, contains('回滚官方应用'));

      final convZh = PoolDeckZhLocalizer.localizePlan(
        extractor.buildConvertToCustomPlan('qb-home'),
        isZh: true,
      );
      expect(convZh.title, contains('转为自定义 Compose'));
      expect(convZh.warnings.first, contains('不可逆'));

      final pullZh = PoolDeckZhLocalizer.localizePlan(
        extractor.buildPullImagesPlan(
          appName: 'jellyfin',
          outdatedImages: const [OutdatedAppImageDto(imageName: 'jellyfin/jellyfin:10.10.7')],
        ),
        isZh: true,
      );
      expect(pullZh.title, contains('拉取最新镜像并重部署'));
    });
  });
}
