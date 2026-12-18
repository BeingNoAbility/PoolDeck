import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';

/// Pure, injection-proof S.M.A.R.T. Self-Test scheduler backed 100% by official
/// TrueNAS `cronjob.*` APIs and TrueNAS's built-in `smartctl` / `lsblk` tools.
///
/// Why this exists:
/// - TrueNAS 25.10 (NAS-134927 / NAS-135020) removed `smart.test.*` from the
///   public API & WebUI and migrated existing SMART tests into standard Cron Jobs.
/// - PoolDeck builds serial-pinned (`lsblk` + `SERIAL`) commands so tests never
///   target the wrong drive after `/dev/sda` <-> `/dev/sdb` reboot letter drift,
///   and automatically skips NVMe/USB drives for `conveyance` / HDD-only runs.
class SmartTestScheduleUseCase {
  const SmartTestScheduleUseCase();

  static const String tagPrefix = '[PoolDeck SMART:';
  static final RegExp _safeSerialRegex = RegExp(r'^[A-Za-z0-9._:-]{1,64}$');
  static final RegExp _poolDeckTagRegex =
      RegExp(r'^\[PoolDeck SMART:(SHORT|LONG|CONVEYANCE)\]\s*(.*)$');
  static final RegExp _serialLoopRegex =
      RegExp(r'(?:^|rc=0;\s*)for s in ([A-Za-z0-9._: -]+); do d=\$\(lsblk');
  static final RegExp _smartctlModeRegex =
      RegExp(r'smartctl\s+-t\s+(short|long|conveyance)\b', caseSensitive: false);
  static final RegExp _midcltModeRegex =
      RegExp(r'disk\.smart_test\s+(SHORT|LONG|CONVEYANCE)\b', caseSensitive: false);

  /// Validates that [serial] contains strictly safe identifier characters and
  /// zero shell metacharacters.
  static bool isValidSerial(String serial) =>
      _safeSerialRegex.hasMatch(serial.trim());

  /// Generates a strictly sanitized, drive-letter-drift-immune shell command
  /// invoking TrueNAS's built-in `smartctl`.
  String buildSmartctlCommand({
    required SmartTestMode mode,
    required SmartTestTargetScope scope,
    List<String> serials = const [],
  }) {
    final cliMode = mode.cliArg; // enum-enforced: short | long | conveyance

    if (scope == SmartTestTargetScope.selectedSerials) {
      final cleanSerials = serials
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList(growable: false);
      if (cleanSerials.isEmpty) {
        throw ArgumentError('At least one drive serial is required.');
      }
      for (final s in cleanSerials) {
        if (!isValidSerial(s)) {
          throw ArgumentError(
            'Refusing unsafe drive serial "$s" containing disallowed characters.',
          );
        }
      }
      final serialList = cleanSerials.join(' ');
      if (mode == SmartTestMode.conveyance) {
        // Conveyance is ATA/SATA HDD-only; use `lsblk -dnPpo` (`-p` full
        // `/dev/...` paths + `-P` key="value" pairs) so empty SERIAL/TRAN
        // columns never shift fields and `smartctl` receives real device paths.
        return 'rc=0; for s in $serialList; do '
            'd=\$(lsblk -dnPpo NAME,TYPE,ROTA,SERIAL,TRAN | awk -v s="\$s" '
            '\'index(\$0,"SERIAL=\\"" s "\\"") && index(\$0,"ROTA=\\"1\\"") && '
            '!index(\$0,"TRAN=\\"nvme\\"") && !index(\$0,"TRAN=\\"usb\\"") '
            '{if (match(\$0,/NAME="[^"]+"/)) {print substr(\$0,RSTART+6,RLENGTH-7); exit}}\'); '
            'if [ -n "\$d" ] && [ -b "\$d" ]; then smartctl -t $cliMode "\$d" || rc=1; else rc=1; fi; done; exit \$rc';
      }
      return 'rc=0; for s in $serialList; do '
          'd=\$(lsblk -dnPpo NAME,SERIAL | awk -v s="\$s" '
          '\'index(\$0,"SERIAL=\\"" s "\\"") '
          '{if (match(\$0,/NAME="[^"]+"/)) {print substr(\$0,RSTART+6,RLENGTH-7); exit}}\'); '
          'if [ -n "\$d" ] && [ -b "\$d" ]; then smartctl -t $cliMode "\$d" || rc=1; else rc=1; fi; done; exit \$rc';
    }

    // Exclude virtual block devices (`/dev/zd*` ZVOLs, `zram*`, `loop*`,
    // `dm-*`, `vd*`) which report `TYPE="disk"` but do not support SMART.
    const excludeVirtualAwk =
        '\$0 !~ /NAME="\\/dev\\/(zd|zram|loop|dm-|vd)/';

    if (scope == SmartTestTargetScope.allHddOnly ||
        mode == SmartTestMode.conveyance) {
      return 'rc=0; for d in \$(lsblk -dnPpo NAME,TYPE,ROTA,TRAN | '
          'awk \'index(\$0,"TYPE=\\"disk\\"") && index(\$0,"ROTA=\\"1\\"") && '
          '!index(\$0,"TRAN=\\"nvme\\"") && !index(\$0,"TRAN=\\"usb\\"") && '
          '$excludeVirtualAwk '
          '{if (match(\$0,/NAME="[^"]+"/)) print substr(\$0,RSTART+6,RLENGTH-7)}\'); '
          'do [ -b "\$d" ] && { smartctl -t $cliMode "\$d" || rc=1; }; done; exit \$rc';
    }

    return 'rc=0; for d in \$(lsblk -dnPpo NAME,TYPE,TRAN | '
        'awk \'index(\$0,"TYPE=\\"disk\\"") && !index(\$0,"TRAN=\\"usb\\"") && '
        '$excludeVirtualAwk '
        '{if (match(\$0,/NAME="[^"]+"/)) print substr(\$0,RSTART+6,RLENGTH-7)}\'); '
        'do [ -b "\$d" ] && { smartctl -t $cliMode "\$d" || rc=1; }; done; exit \$rc';
  }

  /// Plain-language recommended schedules (Long offset from 1st-of-month Scrub).
  CronScheduleDto recommendSchedule(SmartTestMode mode) => switch (mode) {
        SmartTestMode.short => const CronScheduleDto(
            minute: '00',
            hour: '02',
            dom: '*',
            month: '*',
            dow: 'sun',
          ),
        SmartTestMode.long => const CronScheduleDto(
            minute: '00',
            hour: '03',
            dom: '15',
            month: '*',
            dow: '*',
          ),
        SmartTestMode.conveyance => const CronScheduleDto(
            minute: '00',
            hour: '04',
            dom: '1',
            month: '*',
            dow: '*',
          ),
      };

  String buildDescription({
    required SmartTestMode mode,
    String customLabel = '',
  }) {
    final trimmed = customLabel.trim();
    if (trimmed.isEmpty) {
      return '$tagPrefix${mode.tagCode}]';
    }
    return '$tagPrefix${mode.tagCode}] $trimmed';
  }

  /// Builds an official `cronjob.create` / `cronjob.update` payload.
  Map<String, dynamic> buildCronPayload({
    required SmartTestMode mode,
    required SmartTestTargetScope scope,
    List<String> serials = const [],
    required CronScheduleDto schedule,
    String customLabel = '',
    bool enabled = true,
    bool hideStdout = true,
    bool hideStderr = false,
  }) {
    final cmd = buildSmartctlCommand(
      mode: mode,
      scope: scope,
      serials: serials,
    );
    return <String, dynamic>{
      'description': buildDescription(mode: mode, customLabel: customLabel),
      'command': cmd,
      'user': 'root',
      'schedule': schedule.toJson(),
      'stdout': hideStdout,
      'stderr': hideStderr,
      'enabled': enabled,
    };
  }

  /// Detects both PoolDeck-managed S.M.A.R.T. Cron Jobs and legacy S.M.A.R.T.
  /// Cron Jobs auto-migrated by TrueNAS 25.10 during upgrade.
  bool isSmartTestCronJob(CronJobFullDto job) {
    if (job.description.trim().startsWith(tagPrefix)) return true;
    if (_smartctlModeRegex.hasMatch(job.command)) return true;
    if (_midcltModeRegex.hasMatch(job.command)) return true;
    return false;
  }

  SmartTestTaskDto? parseFromCronJob(CronJobFullDto job) {
    if (!isSmartTestCronJob(job)) return null;

    SmartTestMode mode = SmartTestMode.short;
    String customLabel = '';
    var isLegacy = true;

    final tagMatch = _poolDeckTagRegex.firstMatch(job.description.trim());
    if (tagMatch != null) {
      isLegacy = false;
      mode = _parseMode(tagMatch.group(1)!) ?? SmartTestMode.short;
      customLabel = (tagMatch.group(2) ?? '').trim();
    } else {
      customLabel = job.description.trim();
      final m1 = _smartctlModeRegex.firstMatch(job.command);
      final m2 = _midcltModeRegex.firstMatch(job.command);
      final rawMode = m1?.group(1) ?? m2?.group(1);
      if (rawMode != null) {
        mode = _parseMode(rawMode) ?? SmartTestMode.short;
      }
    }

    var scope = SmartTestTargetScope.allDisks;
    var serials = const <String>[];

    final serialMatch = _serialLoopRegex.firstMatch(job.command.trim());
    if (serialMatch != null) {
      scope = SmartTestTargetScope.selectedSerials;
      serials = serialMatch
          .group(1)!
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
    } else if (job.command.contains(r'$3=="1"') ||
        job.command.contains('ROTA=\\"1\\"') ||
        job.command.contains('ROTA="1"') ||
        mode == SmartTestMode.conveyance) {
      scope = SmartTestTargetScope.allHddOnly;
    }

    return SmartTestTaskDto(
      cronJob: job,
      mode: mode,
      scope: scope,
      selectedSerials: serials,
      customLabel: customLabel,
      isLegacyMigrated: isLegacy,
    );
  }

  List<SmartTestTaskDto> extractSmartTasks(List<CronJobFullDto> allCronJobs) {
    final tasks = <SmartTestTaskDto>[];
    for (final job in allCronJobs) {
      final parsed = parseFromCronJob(job);
      if (parsed != null) tasks.add(parsed);
    }
    return List.unmodifiable(tasks);
  }

  SmartTestMode? _parseMode(String raw) => switch (raw.trim().toUpperCase()) {
        'SHORT' => SmartTestMode.short,
        'LONG' => SmartTestMode.long,
        'CONVEYANCE' => SmartTestMode.conveyance,
        _ => null,
      };
}
