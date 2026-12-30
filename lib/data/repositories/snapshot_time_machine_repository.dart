import 'dart:developer' as developer;

import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';

/// Repository owning ZFS Time Machine snapshots, snapshot schedules,
/// safe recovery clones, rollbacks, and snapshot deletion.
class SnapshotTimeMachineRepository {
  SnapshotTimeMachineRepository({
    required this.sessionRepository,
    this.timeMachineUseCase = const SnapshotTimeMachineUseCase(),
  });

  final SessionRepository sessionRepository;
  final SnapshotTimeMachineUseCase timeMachineUseCase;

  TrueNasRpcClient get _rpc => sessionRepository.rpcClient;

  Future<List<SnapshotDto>> fetchSnapshots({
    String? dataset,
    int limit = 100,
  }) async {
    sessionRepository.requireClient();
    final queryFilters = dataset != null
        ? [
            ['dataset', '=', dataset],
          ]
        : const <dynamic>[];
    final queryOptions = <String, dynamic>{
      'extra': const {
        'properties': ['creation', 'used', 'referenced', 'createtxg'],
      },
    };
    final raw = await _rpc.call(
      'pool.snapshot.query',
      [queryFilters, queryOptions],
    );
    if (raw is! List) return const [];
    final list = raw
        .whereType<Map>()
        .map((m) => SnapshotDto.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final sorted = timeMachineUseCase.sortSnapshotsDescending(list);
    if (limit > 0 && sorted.length > limit) {
      return sorted.take(limit).toList(growable: false);
    }
    return sorted;
  }

  Future<List<SnapshotTaskDto>> fetchSnapshotTasks({String? dataset}) async {
    sessionRepository.requireClient();
    final filters = dataset != null
        ? [
            [
              ['dataset', '=', dataset],
            ],
          ]
        : const <dynamic>[];
    final raw = await _rpc.call('pool.snapshottask.query', filters);
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SnapshotTaskDto.fromJson)
        .toList();
  }

  Future<SnapshotTimeMachineState> fetchDatasetTimeMachine(
    String dataset, {
    int snapshotLimit = 100,
  }) async {
    sessionRepository.requireClient();
    final results = await Future.wait<dynamic>([
      fetchSnapshots(dataset: dataset, limit: snapshotLimit),
      fetchSnapshotTasks(),
    ]);
    final snapshots = results[0] as List<SnapshotDto>;
    final allTasks = results[1] as List<SnapshotTaskDto>;
    final resolved = timeMachineUseCase.resolveTasksForDataset(
      dataset: dataset,
      allTasks: allTasks,
    );
    return SnapshotTimeMachineState(
      dataset: dataset,
      snapshots: snapshots,
      tasks: resolved.directTasks,
      inheritedTasks: resolved.inheritedTasks,
      activePreset: timeMachineUseCase.detectActivePreset(
        resolved.directTasks,
        inheritedTasks: resolved.inheritedTasks,
      ),
    );
  }

  Future<SnapshotDto> createManualSnapshot({
    required String dataset,
    required String name,
    bool recursive = false,
  }) async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('pool.snapshot.create', [
      {
        'dataset': dataset,
        'name': name,
        'recursive': recursive,
      },
    ]);
    if (raw is Map<String, dynamic>) {
      return SnapshotDto.fromJson(raw);
    }
    return SnapshotDto(
      id: '$dataset@$name',
      dataset: dataset,
      snapshotName: name,
      createdAt: DateTime.now(),
    );
  }

  Future<void> createScheduledSnapshotTask({
    required String dataset,
    required int lifetimeValue,
    required String lifetimeUnit,
    required Map<String, dynamic> schedule,
    bool recursive = true,
  }) async {
    sessionRepository.requireClient();
    await _rpc.call('pool.snapshottask.create', [
      {
        'dataset': dataset,
        'recursive': recursive,
        'lifetime_value': lifetimeValue,
        'lifetime_unit': lifetimeUnit,
        'naming_schema': 'auto-%Y-%m-%d_%H-%M',
        'schedule': schedule,
        'enabled': true,
      },
    ]);
  }

  Future<void> deleteSnapshotTask(int taskId) async {
    sessionRepository.requireClient();
    await _rpc.call('pool.snapshottask.delete', [taskId]);
  }

  Future<void> applyTimeMachinePreset({
    required String dataset,
    required TimeMachinePreset preset,
    required List<SnapshotTaskDto> existingTasks,
  }) async {
    sessionRepository.requireClient();
    // Atomic ordering: create replacement schedules FIRST before deleting old ones.
    for (final spec in timeMachineUseCase.specsForPreset(preset)) {
      await createScheduledSnapshotTask(
        dataset: dataset,
        lifetimeValue: spec.lifetimeValue,
        lifetimeUnit: spec.lifetimeUnit,
        schedule: spec.schedule,
      );
    }
    for (final task in existingTasks) {
      await deleteSnapshotTask(task.id);
    }
  }

  Future<String> cloneSnapshotToRecoverySpace({
    required SnapshotDto snapshot,
    required String targetDataset,
    String? recoveryShareName,
  }) async {
    sessionRepository.requireClient();
    await _rpc.call('pool.snapshot.clone', [
      {
        'snapshot': snapshot.id,
        'dataset_dst': targetDataset,
      },
    ]);
    if (recoveryShareName != null && recoveryShareName.trim().isNotEmpty) {
      await _rpc.call('sharing.smb.create', [
        {
          'name': recoveryShareName.trim(),
          'path': '/mnt/$targetDataset',
          'comment': '[PoolDeck] Temporary snapshot recovery folder',
          'enabled': true,
          'access_based_share_enumeration': true,
        },
      ]);
      await _rpc.call('service.update', [
        'cifs',
        {'enable': true},
      ]);
      try {
        await TrueNasJobRunner(_rpc).awaitShortJob(
          'service.control',
          const [
            'START',
            'cifs',
            {'silent': false},
          ],
        );
      } catch (e) {
        developer.log('SMB service start idempotency fallback.', name: 'pooldeck.time_machine', error: e);
      }
    }
    return targetDataset;
  }

  Future<void> rollbackSnapshot({
    required String snapshotId,
    bool force = true,
  }) async {
    sessionRepository.requireClient();
    await _rpc.call('pool.snapshot.rollback', [
      snapshotId,
      {
        'force': force,
        'recursive': false,
        'recursive_clones': false,
      },
    ]);
  }

  Future<void> deleteSnapshot(String snapshotId) async {
    sessionRepository.requireClient();
    await _rpc.call('pool.snapshot.delete', [snapshotId]);
  }
}
