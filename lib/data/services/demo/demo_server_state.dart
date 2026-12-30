import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/services/demo/demo_crud_table.dart';

/// Internal peer channel abstraction allowing `EmbeddedDemoTrueNasServer` to
/// serve both real TCP WebSockets (for loopback TLS/integration tests) and pure
/// in-memory Dart streams (for zero-port macOS App Sandbox Demo mode).
abstract interface class DemoPeerChannel {
  void send(String frame);
  Future<void> close();
}

/// Mutable in-memory state store owned by `EmbeddedDemoTrueNasServer` and
/// shared across its standalone domain RPC handler & fixture modules.
class DemoServerState {
  final Set<String> apiKeys = {};
  final Set<String> ephemeralAuthTokens = {};
  final Set<String> reconnectTokens = {};
  final Map<String, DemoPeerChannel> reconnectTokenOwners = {};
  final Set<String> taintedReadOnlyReconnectTokens = {};
  final Set<DemoPeerChannel> downgradedReadOnlySockets = {};
  int nextTokenSeq = 1;

  final List<Map<String, dynamic>> alerts = [];
  final List<Map<String, dynamic>> pools = [];
  final List<Map<String, dynamic>> disks = [];
  final List<Map<String, dynamic>> datasets = [];
  final List<Map<String, dynamic>> smbShares = [];
  final List<Map<String, dynamic>> users = [];
  final List<Map<String, dynamic>> snapshots = [];
  final List<Map<String, dynamic>> snapshotTasks = [];
  final List<Map<String, dynamic>> apps = [];
  String? dockerPool;
  final Map<String, Map<String, dynamic>> acls = {};
  final Map<int, Map<String, dynamic>> jobs = {};
  final Map<String, Uint8List> demoFiles = {};
  final Set<String> demoDirs = {};
  final Map<int, List<int>> downloadPayloadsByJobId = {};
  final Map<String, List<String>> appRollbackVersions = {};
  final Map<String, Map<String, dynamic>> appConfigs = {};
  final Set<String> upToDateImageApps = {};
  final List<Map<String, dynamic>> services = [];
  final List<Map<String, dynamic>> scrubTasks = [];
  final List<Map<String, dynamic>> alertServices = [];
  final List<Map<String, dynamic>> ntpServers = [];
  final List<Map<String, dynamic>> apiKeyRecords = [];

  final List<Map<String, dynamic>> cloudCredentials = [];
  final List<Map<String, dynamic>> cloudSyncTasks = [];
  final List<Map<String, dynamic>> cloudBackupTasks = [];
  final List<Map<String, dynamic>> keychainCredentials = [];
  final List<Map<String, dynamic>> replicationTasks = [];
  final List<Map<String, dynamic>> rsyncTasks = [];
  final Map<String, List<Map<String, dynamic>>> smbShareAcls = {};
  final List<Map<String, dynamic>> nfsShares = [];
  final List<Map<String, dynamic>> groups = [];
  final List<Map<String, dynamic>> importablePools = [];
  final Map<int, bool> poolUpgradedState = {};

  final List<Map<String, dynamic>> vms = [];
  final List<Map<String, dynamic>> vmDevices = [];
  final List<Map<String, dynamic>> experimentalInstances = [];
  List<Map<String, dynamic>> committedInterfaces = [];
  List<Map<String, dynamic>> stagedInterfaces = [];
  bool hasPendingNetworkChanges = false;
  DateTime? networkCheckinDeadline;
  Map<String, dynamic> networkGlobalConfig = {};
  final List<Map<String, dynamic>> staticRoutes = [];
  final List<Map<String, dynamic>> cronJobs = [];
  final List<Map<String, dynamic>> initScripts = [];
  final List<Map<String, dynamic>> bootEnvs = [];
  int configUploadCount = 0;

  final List<Map<String, dynamic>> certificates = [];
  final List<Map<String, dynamic>> acmeAuthenticators = [];
  int nextCertId = 10;

  final List<Map<String, dynamic>> lxcContainers = [];
  Map<String, dynamic> lxcConfig = {};
  Map<String, dynamic> webShareConfig = {};
  final List<Map<String, dynamic>> webShares = [];
  Map<String, dynamic> s3Config = {};
  final List<Map<String, dynamic>> s3Buckets = [];
  final List<Map<String, dynamic>> s3AccessKeys = [];

  Map<String, dynamic> mailConfig = {};
  Map<String, dynamic> alertClasses = {};
  Map<String, dynamic> upsConfig = {};
  Map<String, dynamic> sshConfig = {};
  Map<String, dynamic> smbConfig = {};
  Map<String, dynamic> nfsConfig = {};
  Map<String, dynamic> ftpConfig = {};
  Map<String, dynamic> twoFactorConfig = {};
  Map<String, dynamic> systemGeneralConfig = {};

  int nextApiKeyId = 10;
  int nextGid = 3100;
  late DemoCrudTable vmTable;
  late DemoCrudTable vmDeviceTable;
  late List<DemoCrudTable> crudTables;
  late List<DemoConfigSingleton> configSingletons;

  final Set<DemoPeerChannel> clients = {};
  final Map<DemoPeerChannel, Set<String>> subscriptions = {};
  final Map<String, String> subIdToCollection = {};
  int nextSubId = 1;
  int nextJobId = 100;
  int nextPoolId = 10;
  int nextUserId = 40;
  int nextUid = 3000;

  int completeInstantJob(
    String method,
    String description, {
    dynamic result = true,
  }) {
    final jobId = nextJobId++;
    jobs[jobId] = {
      'id': jobId,
      'method': method,
      'state': 'SUCCESS',
      'progress': {'percent': 100, 'description': description},
      'result': result,
      'error': null,
    };
    return jobId;
  }

  static List<Map<String, dynamic>> cloneListOfMaps(
    List<Map<String, dynamic>> src,
  ) =>
      src
          .map((m) => jsonDecode(jsonEncode(m)) as Map<String, dynamic>)
          .toList();

  /// Generates a genuine 240x150 warm teal-sunset landscape PNG purely in Dart
  /// so Demo Mode inline image preview opens a crisp graphic.
  static Uint8List generateDemoLandscapePng({
    required int width,
    required int height,
  }) {
    final raw = BytesBuilder(copy: false);
    for (var y = 0; y < height; y++) {
      raw.addByte(0);
      final ny = y / (height - 1);
      for (var x = 0; x < width; x++) {
        final nx = x / (width - 1);
        int r, g, b;
        if (ny < 0.62) {
          final t = ny / 0.62;
          r = (18 + t * 224).round().clamp(0, 255);
          g = (42 + t * 124).round().clamp(0, 255);
          b = (92 + t * 48).round().clamp(0, 255);
          final dx = (nx - 0.72) * (width / height);
          final dy = ny - 0.34;
          if (dx * dx + dy * dy < 0.015) {
            r = 255;
            g = 232;
            b = 168;
          }
        } else {
          final t = (ny - 0.62) / 0.38;
          r = (14 + (1 - t) * 24).round().clamp(0, 255);
          g = (118 - t * 46).round().clamp(0, 255);
          b = (138 - t * 38).round().clamp(0, 255);
        }
        final ridge1 =
            0.62 - 0.22 * (1 - ((nx - 0.30).abs() * 2.5)).clamp(0.0, 1.0);
        final ridge2 =
            0.62 - 0.16 * (1 - ((nx - 0.65).abs() * 2.2)).clamp(0.0, 1.0);
        if (ny >= ridge1 && ny < 0.63) {
          r = 19;
          g = 56;
          b = 74;
        } else if (ny >= ridge2 && ny < 0.63) {
          r = 28;
          g = 78;
          b = 96;
        }
        raw
          ..addByte(r)
          ..addByte(g)
          ..addByte(b);
      }
    }

    int crc32(List<int> data) {
      var crc = 0xFFFFFFFF;
      for (final byte in data) {
        crc ^= byte;
        for (var i = 0; i < 8; i++) {
          crc = (crc & 1) != 0 ? (crc >>> 1) ^ 0xEDB88320 : (crc >>> 1);
        }
      }
      return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
    }

    Uint8List chunk(String type, List<int> data) {
      final typeBytes = ascii.encode(type);
      final out = BytesBuilder(copy: false);
      final lenBd = ByteData(4)..setUint32(0, data.length);
      out
        ..add(lenBd.buffer.asUint8List())
        ..add(typeBytes)
        ..add(data);
      final crcBd = ByteData(4)..setUint32(0, crc32([...typeBytes, ...data]));
      out.add(crcBd.buffer.asUint8List());
      return out.toBytes();
    }

    final ihdr = ByteData(13)
      ..setUint32(0, width)
      ..setUint32(4, height)
      ..setUint8(8, 8)
      ..setUint8(9, 2);

    return (BytesBuilder(copy: false)
          ..add(const [137, 80, 78, 71, 13, 10, 26, 10])
          ..add(chunk('IHDR', ihdr.buffer.asUint8List()))
          ..add(chunk('IDAT', zlib.encode(raw.toBytes())))
          ..add(chunk('IEND', const [])))
        .toBytes();
  }
}
