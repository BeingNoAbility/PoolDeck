import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

/// Translates domain-layer English [ExecutionPlan] messages, curated app hints,
/// validation errors, job statuses, and connection errors into warm plain Chinese
/// when the active locale is Chinese, while keeping domain models & unit tests
/// language-neutral.
class PoolDeckZhLocalizer {
  const PoolDeckZhLocalizer._();

  static ExecutionPlan localizePlan(
    ExecutionPlan plan, {
    required bool isZh,
  }) {
    if (!isZh) return plan;
    return ExecutionPlan(
      title: _translateTitle(plan.title),
      summary: _translateSummary(plan.summary),
      warnings: plan.warnings.map(_translateWarning).toList(growable: false),
      steps: plan.steps
          .map(
            (s) => ExecutionStep(
              plainTitle: _translateStepTitle(s.plainTitle),
              rpcMethod: s.rpcMethod,
              rpcParamsPreview: s.rpcParamsPreview,
              isDestructive: s.isDestructive,
            ),
          )
          .toList(growable: false),
    );
  }

  static String _translateTitle(String title) {
    final patterns = <(RegExp, String Function(Match))>[
      (
        RegExp(r'^Create Storage Pool "(.+)"$'),
        (m) => '创建存储池「${m[1]}」',
      ),
      (
        RegExp(r'^Create Shared Space "(.+)"$'),
        (m) => '创建共享空间「${m[1]}」',
      ),
      (
        RegExp(r'^Update Permissions for "(.+)"$'),
        (m) => '更新共享空间「${m[1]}」的家人权限',
      ),
      (
        RegExp(r'^Reset Password for "(.+)"$'),
        (m) => '重置家庭成员「${m[1]}」的密码',
      ),
      (
        RegExp(r'^Delete Family Member "(.+)"$'),
        (m) => '删除家庭成员「${m[1]}」',
      ),
      (
        RegExp(r'^Delete Shared Space "(.+)"$'),
        (m) => '永久删除共享空间「${m[1]}」',
      ),
      (
        RegExp(r'^Initialize Docker Apps Engine on "(.+)"$'),
        (m) => '在存储池「${m[1]}」上初始化应用引擎 (Docker)',
      ),
      (
        RegExp(r'^Install Official App (.+) \("(.+)"\)$'),
        (m) => '安装 TrueNAS 官方应用 ${m[1]}（名称：${m[2]}）',
      ),
      (
        RegExp(r'^Roll Back App "(.+)" to (.+)$'),
        (m) => '回滚官方应用「${m[1]}」至版本 ${m[2]}',
      ),
      (
        RegExp(r'^Convert "(.+)" to Custom Compose$'),
        (m) => '将官方应用「${m[1]}」转为自定义 Compose',
      ),
      (
        RegExp(r'^Update Container Images for "(.+)"$'),
        (m) => '拉取最新镜像并重部署「${m[1]}」',
      ),
      (
        RegExp(r'^Deploy Custom Compose "(.+)"$'),
        (m) => '部署自定义 Compose「${m[1]}」',
      ),
      (
        RegExp(r'^Install (.+) \("(.+)"\)$'),
        (m) => '安装 ${m[1]}（应用名：${m[2]}）',
      ),
      (
        RegExp(r'^Start App "(.+)"$'),
        (m) => '启动应用「${m[1]}」',
      ),
      (
        RegExp(r'^Stop App "(.+)"$'),
        (m) => '停止应用「${m[1]}」',
      ),
      (
        RegExp(r'^Restart App "(.+)"$'),
        (m) => '重启应用「${m[1]}」',
      ),
      (
        RegExp(r'^Upgrade App "(.+)"$'),
        (m) => '升级应用「${m[1]}」',
      ),
      (
        RegExp(r'^Remove App "(.+)"$'),
        (m) => '卸载应用「${m[1]}」',
      ),
      (
        RegExp(r'^Safely Offline Faulty Drive \((.+)\)$'),
        (m) => '安全离线故障硬盘（${m[1]}）',
      ),
      (
        RegExp(r'^Replace (.+) → (.+) \((.+)\)$'),
        (m) => '用新盘 ${m[2]} 替换故障盘 ${m[1]}（存储池：${m[3]}）',
      ),
      (
        RegExp(r'^Quick-Wipe Drive (.+)$'),
        (m) => '快速擦除空闲硬盘 ${m[1]}',
      ),
      (
        RegExp(r'^Take Instant Snapshot \((.+)\)$'),
        (m) => '立即创建时光机快照（${m[1]}）',
      ),
      (
        RegExp(r'^Update Time Machine Policy \((.+)\)$'),
        (m) => '更新时光机自动保护策略（${m[1]}）',
      ),
      (
        RegExp(r'^Safe Clone Recovery \((.+)\)$'),
        (m) => '安全克隆恢复历史快照（${m[1]}）',
      ),
      (
        RegExp(r'^In-Place Rollback to "(.+)"$'),
        (m) => '高危原地回滚到快照「${m[1]}」',
      ),
      (
        RegExp(r'^Delete Snapshot "(.+)"$'),
        (m) => '永久删除历史快照「${m[1]}」',
      ),
      (
        RegExp(r'^Pair Encrypted Off-site Backup → (.+)$'),
        (m) => '配对异地加密互备 → ${m[1]}',
      ),
      (
        RegExp(r'^Host Encrypted Vault for (.+)$'),
        (m) => '为好友 ${m[1]} 托管加密盲存库',
      ),
      (
        RegExp(r'^Apply Official TrueNAS Update \((.+)\)$'),
        (m) => '应用 TrueNAS 官方系统升级（${m[1]}）',
      ),
      (
        RegExp(r'^Start Storage Pool Scrub \((.+)\)$'),
        (m) => '立即体检存储池（Scrub：${m[1]}）',
      ),
      (
        RegExp(r'^Reboot TrueNAS Server \((.+)\)$'),
        (m) => '重启 TrueNAS 服务器（${m[1]}）',
      ),
      (
        RegExp(r'^Shut Down TrueNAS Server \((.+)\)$'),
        (m) => '关闭 TrueNAS 服务器（${m[1]}）',
      ),
    ];
    for (final (re, fn) in patterns) {
      final m = re.firstMatch(title);
      if (m != null) return fn(m);
    }
    return title;
  }

  static String _translateSummary(String summary) {
    if (summary.startsWith('Format ')) {
      final m = RegExp(
        r'^Format (\d+) drive\(s\) as ([A-Z0-9_]+) and bring ZFS pool "(.+)" online\.$',
      ).firstMatch(summary);
      if (m != null) {
        return '将所选 ${m[1]} 块硬盘按 ${m[2]} 保护方式格式化，并上线存储池「${m[3]}」。';
      }
    }
    if (summary.startsWith('Creates dataset, sets family permissions')) {
      final hasSnaps = summary.contains('daily snapshots');
      return '一站式创建 ZFS 数据集、配置家庭成员读写权限、发布 SMB 文件共享${hasSnaps ? '并开启每日自动快照保护' : ''}。';
    }
    if (summary.startsWith('Updates family member Read/Write/Hidden access')) {
      return '递归更新家庭成员对该空间的读写/只读/隐藏权限（使用 TrueNAS 原生 NFSv4 ACL，无损保留既有系统与应用权限）。';
    }
    if (summary.startsWith('Updates the SMB & local password')) {
      return '更新该家庭成员的 TrueNAS 本地与 SMB 共享登录密码。';
    }
    if (summary.startsWith('Permanently deletes local SMB account')) {
      return '从 TrueNAS 永久删除该家庭成员账号。该成员之前存放在共享空间里的文件不会被删除。';
    }
    if (summary.startsWith('Unpublishes attached SMB share')) {
      return '先关闭并取消关联的 SMB 文件共享，随后永久删除该 ZFS 数据集及其内部的全部文件！';
    }
    if (summary.startsWith('Configures TrueNAS official Docker Apps storage')) {
      return '在选定存储池上初始化 TrueNAS 官方 Docker 应用引擎（创建 ix-apps 系统数据集）。';
    }
    if (summary.startsWith('Installs "') &&
        summary.contains('official TrueNAS Catalog')) {
      return '直接从 TrueNAS 官方应用商店安装该应用，后续可直接享有官方一键升级、版本回滚与数据库迁移维护。';
    }
    if (summary.startsWith('Rolls back official app ')) {
      return '将该官方应用回滚至选定的历史目录版本。';
    }
    if (summary.startsWith('Converts official app ')) {
      return '将该 TrueNAS 官方应用转为可自由编辑的自定义 Docker Compose 应用，之后可随意修改 YAML 与镜像版本。';
    }
    if (summary.startsWith('Pulls newer Docker images')) {
      return '拉取最新容器镜像并重新部署该应用，你在存储池中的挂载数据保持不变。';
    }
    if (summary.startsWith('Deploys your TrueNAS-adapted Docker Compose stack')) {
      return '通过 TrueNAS 官方接口部署已完成路径/端口适配的自定义 Docker Compose 应用。';
    }
    if (summary.startsWith('Deploys PoolDeck\'s audited')) {
      return '通过 TrueNAS 官方接口部署经 PoolDeck 安全审计且锁定版本号的自定义 Docker Compose 应用，无任何第三方商店依赖。';
    }
    if (summary.startsWith('Starts the Docker containers')) {
      return '启动该应用的 Docker 容器服务。';
    }
    final poolFmtMatch = RegExp(
      r'^Format (\d+) drive\(s\) as ([A-Z0-9]+) and bring ZFS pool "(.+)" online\.$',
    ).firstMatch(summary);
    if (poolFmtMatch != null) {
      final vdevZh = _friendlyVdevZh(poolFmtMatch[2]!);
      return '格式化 ${poolFmtMatch[1]} 块硬盘并按「$vdevZh」模式上线存储池「${poolFmtMatch[3]}」。';
    }
    if (summary.startsWith('Creates dataset, sets family permissions')) {
      final withSnaps = summary.contains('daily snapshots');
      return withSnaps
          ? '一步完成：创建隔离数据集、配置家庭成员权限、发布共享文件夹、启动文件共享服务，并开启每日自动时光机快照。'
          : '一步完成：创建隔离数据集、配置家庭成员权限、发布共享文件夹并启动文件共享服务。';
    }
    if (summary.startsWith('Updates family member Read/Write/Hidden access')) {
      return '递归更新家庭成员的读写/只读/隐藏权限（采用 TrueNAS 原生 NFSv4 ACL，无损保留系统与应用服务权限）。';
    }
    if (summary.startsWith('Recursive NFSv4 ACL update')) {
      return summary
          .replaceFirst('Recursive NFSv4 ACL update', '递归更新 NFSv4 权限')
          .replaceFirst(
            'Existing non-family system/app ACL entries are preserved.',
            '现有非家庭成员的系统与应用服务权限将完整保留。',
          );
    }
    if (summary.startsWith('Updates the SMB & local password')) {
      return '同步更新该家庭成员的本地与 SMB 文件共享登录密码。';
    }
    if (summary.startsWith('Permanently removes the local family member')) {
      return '删除该家庭成员登录账号（已存放在共享空间里的文件不会被删除）。';
    }
    if (summary.startsWith('Removes SMB shares and permanently deletes')) {
      return '取消发布 SMB 共享并永久销毁该托管共享空间数据集及关联快照。';
    }
    if (summary.startsWith('Stops the Docker containers')) {
      return '停止该应用的 Docker 容器服务（不会删除数据文件）。';
    }
    if (summary.startsWith('Redeploys / restarts')) {
      return '重启并重新拉起该应用的容器服务（不会删除个人数据）。';
    }
    if (summary.startsWith('Upgrades ')) {
      return '按 TrueNAS 官方升级流程将该应用更新至最新版本。';
    }
    if (summary.startsWith('Removes the Docker app')) {
      return '卸载该 Docker 应用容器与编排配置（你在数据存储池里的照片、影视等挂载文件不受影响）。';
    }
    if (summary.startsWith('Detaches the failing drive')) {
      return '在物理拔出坏盘前，先在 ZFS 中安全离线该故障硬盘，确保数据完整与机箱热插拔安全。';
    }
    if (summary.startsWith('Formats the spare drive and starts ZFS data rebuild')) {
      return '格式化新替换硬盘并自动启动 ZFS 数据重建（Resilver），恢复存储池完整冗余保护。';
    }
    if (summary.startsWith('Erases existing partition tables')) {
      return '快速清除该空闲硬盘上残留的旧分区表与旧 ZFS 签名，使其可被安全加入存储池。';
    }
    if (summary.startsWith('Capture a zero-copy point-in-time')) {
      return '立即定格当前时刻的零拷贝安全快照，瞬时完成，文件变动前几乎不占额外空间。';
    }
    if (summary.startsWith('Turn off automatic snapshots')) {
      return '关闭该空间的自动定时快照（已保存的历史快照不会被删除）。';
    }
    if (summary.startsWith('Configure TrueNAS automatic ZFS snapshots')) {
      return '配置 TrueNAS 原生定时 ZFS 快照计划，后续误删或覆盖文件时可随时一键找回。';
    }
    if (summary.startsWith('Recommended & non-destructive')) {
      return '推荐方案（零破坏）：将历史快照挂载为独立的临时恢复目录，方便你检查并拷回所需文件，不会覆盖当前任何数据。';
    }
    if (summary.startsWith('Rewinds the entire')) {
      return '将整个共享空间强制倒带回该历史快照时刻，此快照之后产生的所有改动将被永久丢弃！';
    }
    final delSnapSummary = RegExp(
      r'^Permanently deletes historical snapshot "(.+)"\. Current live files are unaffected\.$',
    ).firstMatch(summary);
    if (delSnapSummary != null) {
      return '永久删除历史快照「${delSnapSummary[1]}」（当前最新文件不受影响，该时间点副本将无法恢复）。';
    }
    if (summary.startsWith('Download and stage the official update')) {
      return '直接通过 TrueNAS 官方接口下载并应用系统升级包，PoolDeck 不修改任何系统底层分区。';
    }
    if (summary.startsWith('Permission changes:')) {
      return summary.replaceFirst('Permission changes:', '权限变更明细：');
    }
    return summary;
  }

  static String _translateWarning(String w) {
    final lower = w.toLowerCase();
    if (lower.contains('will be permanently erased') &&
        lower.contains('all existing data on')) {
      return '警告：创建存储池会彻底清空所选硬盘上的全部现有数据，操作不可撤销！';
    }
    if (w.contains('ERASE ALL EXISTING DATA on the selected drives')) {
      return '警告：创建存储池会彻底清空所选硬盘上的全部现有数据，操作不可撤销！';
    }
    if (lower.contains('zero-redundancy stripe') ||
        w.contains('ZERO redundancy')) {
      return '极高风险：无冗余直连（STRIPE）模式没有任何容错保护，任意一块硬盘损坏都会导致整个池数据全丢！';
    }
    if (w.contains('will be formatted and all existing data on it will be erased')) {
      return '注意：新替换硬盘将被格式化并清空原有数据，随后开始重建数据。';
    }
    if (w.contains('PERMANENTLY DESTROYS all changes made AFTER')) {
      return '极高风险：原地回滚会永久销毁该快照之后的所有新增与修改文件，且无法撤销！建议优先使用“安全克隆恢复”。';
    }
    if (w.contains('permanently erases all data inside') ||
        w.contains('will be permanently erased and cannot be undone')) {
      return '极高风险：此操作将永久删除该共享空间数据集内的全部文件与子快照，无法恢复！';
    }
    if (w.contains('Existing files remain intact') ||
        w.contains('files remain in Shared Spaces')) {
      return '提示：仅删除该登录账号，不会删除共享空间中已保存的文件。';
    }
    if (w.contains('QUICK wipe erases partition')) {
      return '高危操作：快速擦除会破坏该硬盘上的分区表与文件系统签名，盘内原有数据将无法访问！';
    }
    if (lower.contains('mixed drive sizes') || lower.contains('smaller drive')) {
      return '混容量提示：阵列按最小盘容量对齐，超出部分的硬盘空间将无法用于该阵列。';
    }
    if (w.contains('This conversion is one-way and cannot be reversed')) {
      return '不可逆提示：转为自定义 Compose 后无法退回官方应用商店管理，后续将不再支持官方目录的一键升级与版本回滚。';
    }
    if (w.contains('Rolling back app snapshots may revert internal app')) {
      return '注意：勾选回滚应用快照时，该版本之后在应用内部修改的设置可能会被还原。';
    }
    if (w.contains('N-way mirror') || w.contains('single-drive usable capacity')) {
      return '多盘镜像提示：3 块及以上硬盘组 Mirror 时所有盘存同一份副本，总可用容量仅等于 1 块盘。';
    }
    if (w.contains('Active SMB transfers may briefly pause')) {
      return '提示：仅先下载并暂存官方更新，不会立即重启；若你稍后选择重启切入新系统，正在进行的 SMB 文件传输会短暂中断。';
    }
    final mountMatch = RegExp(r'^Mounted folder:\s*(.+)$').firstMatch(w);
    if (mountMatch != null) {
      final pathOnly = mountMatch[1]!.split(' (').first.trim();
      return '挂载目录：$pathOnly（现有 ZFS 文件安全无损）';
    }
    final portMatch = RegExp(r'^Access port:\s*(.+)$').firstMatch(w);
    if (portMatch != null) {
      return '访问端口：${portMatch[1]}';
    }
    if (w.contains('cannot be undone') && lower.contains('snapshot')) {
      return '高危操作：删除该历史快照后，该时间点的备份副本将被永久移除且无法撤销（不影响当前最新文件）。';
    }
    return w;
  }

  static String _friendlyVdevZh(String vdev) => switch (vdev.toUpperCase()) {
        'MIRROR' => '镜像互备',
        'RAIDZ1' => '单盘容错保护 (RAIDZ1)',
        'RAIDZ2' => '双盘容错保护 (RAIDZ2)',
        'STRIPE' => '无冗余直连 (STRIPE)',
        _ => vdev,
      };

  static String _translateStepTitle(String step) {
    final poolCreateMatch = RegExp(
      r'^Create ([A-Z0-9]+) storage pool "(.+)" on (.+)$',
    ).firstMatch(step);
    if (poolCreateMatch != null) {
      return '在硬盘 ${poolCreateMatch[3]} 上创建「${_friendlyVdevZh(poolCreateMatch[1]!)}」存储池「${poolCreateMatch[2]}」';
    }
    if (step.startsWith('Create ZFS pool')) {
      return step.replaceFirst('Create ZFS pool', '创建 ZFS 存储池');
    }
    final protectedDsMatch =
        RegExp(r'^Create protected ZFS dataset "(.+)"$').firstMatch(step);
    if (protectedDsMatch != null) {
      return '创建受保护的 ZFS 数据集「${protectedDsMatch[1]}」';
    }
    if (step.startsWith('Create dataset')) {
      return step.replaceFirst('Create dataset', '创建 ZFS 数据集');
    }
    if (step.startsWith('Mark dataset as PoolDeck managed')) {
      return '写入 PoolDeck 托管标记（不侵入系统）';
    }
    if (step.startsWith('Apply Family Permission Matrix')) {
      return '写入家庭成员文件权限矩阵（NFSv4 ACL）';
    }
    if (step.startsWith('Apply updated Family Permission Matrix')) {
      return step.replaceFirst(
        'Apply updated Family Permission Matrix recursively to',
        '递归更新家庭成员权限矩阵至',
      );
    }
    if (step.startsWith('Grant app service account (UID 568)')) {
      return step.replaceFirst(
        'Grant app service account (UID 568) access to',
        '为应用服务账号（apps UID 568）无损追加目录访问权限：',
      );
    }
    if (step.startsWith('Apply family NFSv4 ACL')) {
      return '写入家庭成员 NFSv4 权限（保留系统/应用 ACL）';
    }
    final publishFolderMatch =
        RegExp(r'^Publish SMB network folder "(.+)"$').firstMatch(step);
    if (publishFolderMatch != null) {
      return '发布 SMB 网络共享文件夹「${publishFolderMatch[1]}」';
    }
    if (step.startsWith('Publish SMB share')) {
      return step.replaceFirst('Publish SMB share', '发布 SMB 文件共享');
    }
    if (step.startsWith('Ensure Windows/Mac file sharing service') ||
        step.startsWith('Ensure SMB service')) {
      return '确保 Windows / Mac / 手机文件共享服务（SMB）已启动';
    }
    final snapDaysMatch = RegExp(
      r'^Enable daily Time-Machine snapshots \(keep (\d+) days\)$',
    ).firstMatch(step);
    if (snapDaysMatch != null) {
      return '开启每日自动时光机快照（保留 ${snapDaysMatch[1]} 天）';
    }
    if (step.startsWith('Enable daily ZFS snapshots')) {
      return '开启每日自动 ZFS 时光机快照任务';
    }
    if (step.startsWith('Remove automatic snapshot task')) {
      return step.replaceFirst(
        'Remove automatic snapshot task',
        '清理关联的定时快照计划',
      );
    }
    if (step.startsWith('Remove SMB share')) {
      return step.replaceFirst('Remove SMB share', '取消发布 SMB 共享');
    }
    if (step.startsWith('Permanently delete ZFS dataset')) {
      return step.replaceFirst('Permanently delete ZFS dataset', '永久删除 ZFS 数据集');
    }
    if (step.startsWith('Update password for user') ||
        step.startsWith('Update local user password')) {
      return '更新家庭成员本地与 SMB 密码';
    }
    if (step.startsWith('Delete local user')) {
      return step.replaceFirst('Delete local user', '删除本地家庭成员账号');
    }
    if (step.startsWith('Configure TrueNAS Docker Apps pool')) {
      return '配置 TrueNAS Docker 应用存储池';
    }
    if (step.startsWith('Install official TrueNAS app ')) {
      return step
          .replaceFirst('Install official TrueNAS app ', '安装 TrueNAS 官方应用 ')
          .replaceFirst(' as ', '，实例名 ');
    }
    if (step.startsWith('Roll back official app ')) {
      return step
          .replaceFirst('Roll back official app ', '回滚官方应用 ')
          .replaceFirst(' to ', ' 至版本 ');
    }
    if (step.startsWith('Convert ') && step.endsWith('to Custom Compose')) {
      return step
          .replaceFirst('Convert ', '将应用 ')
          .replaceFirst(' to Custom Compose', ' 转为自定义 Compose');
    }
    if (step.startsWith('Pull latest images and redeploy ')) {
      return step.replaceFirst(
        'Pull latest images and redeploy ',
        '拉取最新容器镜像并重新部署 ',
      );
    }
    if (step.startsWith('Deploy adapted Custom Compose app ')) {
      return step.replaceFirst(
        'Deploy adapted Custom Compose app ',
        '部署已适配的自定义 Compose 应用 ',
      );
    }
    if (step.startsWith('Deploy audited Custom Compose app') ||
        step.startsWith('Deploy ')) {
      return step
          .replaceFirst('Deploy audited Custom Compose app', '部署经审计的 Custom Compose 应用')
          .replaceFirst('Deploy ', '部署应用 ');
    }
    if (step.startsWith('Start app')) {
      return step.replaceFirst('Start app', '启动应用');
    }
    if (step.startsWith('Stop app')) {
      return step.replaceFirst('Stop app', '停止应用');
    }
    if (step.startsWith('Restart app')) {
      return step.replaceFirst('Restart app', '重启应用');
    }
    if (step.startsWith('Upgrade app')) {
      return step.replaceFirst('Upgrade app', '升级应用');
    }
    if (step.startsWith('Remove app')) {
      return step.replaceFirst('Remove app', '卸载应用');
    }
    if (step.startsWith('Offline faulty drive')) {
      return step.replaceFirst('Offline faulty drive', '安全离线故障硬盘');
    }
    if (step.startsWith('Replace faulty drive')) {
      return step.replaceFirst('Replace faulty drive', '替换故障盘并启动重建');
    }
    if (step.startsWith('Quick-wipe drive')) {
      return step.replaceFirst('Quick-wipe drive', '快速擦除硬盘');
    }
    if (step.startsWith('Create ZFS snapshot') ||
        step.startsWith('Create instant ZFS snapshot')) {
      return step
          .replaceFirst('Create ZFS snapshot', '创建即时 ZFS 快照')
          .replaceFirst('Create instant ZFS snapshot', '创建即时 ZFS 快照');
    }
    if (step.startsWith('Clone snapshot')) {
      return step.replaceFirst('Clone snapshot', '克隆历史快照至临时目录');
    }
    if (step.startsWith('Rollback dataset')) {
      return step.replaceFirst('Rollback dataset', '原地回滚数据集');
    }
    if (step.startsWith('Delete ZFS snapshot ')) {
      return step.replaceFirst('Delete ZFS snapshot ', '永久删除 ZFS 快照 ');
    }
    if (step.startsWith('Download and apply official TrueNAS update')) {
      return '下载并应用 TrueNAS 官方更新';
    }
    if (step.startsWith('Start ZFS scrub')) {
      return step.replaceFirst('Start ZFS scrub', '启动存储池数据完整性体检 (Scrub)');
    }
    if (step.startsWith('Reboot TrueNAS') || step.startsWith('Safely reboot')) {
      return '通过官方中间件安全刷盘并重启 TrueNAS';
    }
    if (step.startsWith('Shut down TrueNAS') || step.startsWith('Safely shut down')) {
      return '通过官方中间件安全刷盘并关闭 TrueNAS';
    }
    return step;
  }

  static String localizeCuratedClientHint(
    String templateId,
    String fallbackEn, {
    required bool isZh,
  }) {
    if (!isZh) return fallbackEn;
    return switch (templateId) {
      'tailscale' =>
        '在手机/电脑安装官方 Tailscale 客户端并登录同一账号，即可随时安全直连家中 NAS。',
      'zerotier' =>
        '先在 my.zerotier.com 勾选授权此 NAS 设备，再将其 ZeroTier IP 填入 PoolDeck 远程地址。',
      'immich' =>
        '下载官方 Immich 手机 App，服务器地址填入 http://<NAS地址>:2283 即可自动备份相册。',
      'photoprism' =>
        '浏览器打开 http://<NAS地址>:2342（现有照片目录已按只读安全挂载，不会误改原图）。',
      'jellyfin' =>
        '在电视或手机安装 Infuse / Swiftfin / Findroid / Jellyfin 客户端，连接 http://<NAS地址>:8096。',
      'syncthing' =>
        '可直接在 PoolDeck「好友异地加密互备」中配对，或打开 http://<NAS地址>:8384 管理同步。',
      'filebrowser' =>
        '浏览器打开 http://<NAS地址>:8085，使用安装完成后自动生成的管理员随机密码登录（请及时复制保存）。',
      'qbittorrent' =>
        '浏览器打开 http://<NAS地址>:30024（或你指定的端口），首次登录可在「实时日志」中查看临时密码。',
      'openlist' =>
        '浏览器打开 http://<NAS地址>:5244，首次启动可在「实时日志」查看初始管理员密码。',
      _ => fallbackEn,
    };
  }

  static String localizeValidationError(String raw, {required bool isZh}) {
    if (!isZh) return raw;
    final lower = raw.toLowerCase();
    if (lower.contains('pool name cannot be empty')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.poolNameEmpty,
        isZh: true,
      );
    }
    if (lower.contains('pool name must start with a letter')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.poolNameInvalid,
        isZh: true,
      );
    }
    final poolExistsMatch =
        RegExp(r'^A storage pool named "(.+)" already exists\.$')
            .firstMatch(raw);
    if (poolExistsMatch != null) {
      return '名为「${poolExistsMatch[1]}」的存储池已存在，请换一个名称。';
    }
    final minDriveMatch =
        RegExp(r'^([A-Z0-9]+) requires at least (\d+) drive').firstMatch(raw);
    if (minDriveMatch != null) {
      return '${_friendlyVdevZh(minDriveMatch[1]!)} 至少需要选择 ${minDriveMatch[2]} 块硬盘。';
    }
    if (lower.contains('select at least')) {
      return '请至少选择足够数量的空闲硬盘以创建存储池。';
    }
    if (lower.contains('space name cannot be empty')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.spaceNameEmpty,
        isZh: true,
      );
    }
    if (lower.contains('use letters, numbers, spaces') ||
        lower.contains('space name must contain at least one letter')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.spaceNameInvalid,
        isZh: true,
      );
    }
    final dupSpace =
        RegExp(r'^A shared space named "(.+)" already exists\.$')
            .firstMatch(raw);
    if (dupSpace != null) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.spaceNameDuplicate,
        isZh: true,
        detail: dupSpace[1],
      );
    }
    if (raw.contains('Host port must be between')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.hostPortInvalid,
        isZh: true,
      );
    }
    final portMatch =
        RegExp(r'^Port (\d+) is already used by another TrueNAS app\.$')
            .firstMatch(raw);
    if (portMatch != null) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.hostPortInUse,
        isZh: true,
        detail: portMatch[1],
      );
    }
    if (raw.contains('valid Tailscale Auth Key')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.tailscaleKeyInvalid,
        isZh: true,
      );
    }
    if (raw.contains('16-character ZeroTier Network ID')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.zerotierIdInvalid,
        isZh: true,
      );
    }
    if (lower.contains('app name cannot be empty')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.appNameEmpty,
        isZh: true,
      );
    }
    if (lower.contains('lowercase letters') && lower.contains('hyphens')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.appNameInvalid,
        isZh: true,
      );
    }
    if (raw.contains('must start with /mnt/')) {
      return DomainMessageLocalizer.formatValidationFailure(
        ValidationFailureCode.mountPathInvalid,
        isZh: true,
      );
    }
    if (raw.contains('Blocked automatic ACL mutation on Read-Only Protected dataset')) {
      return '已拦截：所选路径属于「只读安全保护」数据集（含复杂原生 ACL），禁止自动改权。请改选可写空间，或改用只读挂载。';
    }
    if (raw.contains('Container mount path must be an absolute path')) {
      return '容器内挂载路径必须以 / 开头（例如 /media），且不得包含 ".."。';
    }
    final dupMount = RegExp(r'^Duplicate container mount path "(.+)"\.$').firstMatch(raw);
    if (dupMount != null) {
      return '容器内挂载路径「${dupMount[1]}」重复，请使用不同的容器路径。';
    }
    return raw;
  }

  static String localizeJobDescription(String raw, {required bool isZh}) {
    if (!isZh || raw.trim().isEmpty) return raw;
    final readySpace =
        RegExp(r'^Shared space "(.+)" is ready to use!$').firstMatch(raw);
    if (readySpace != null) {
      return '共享空间「${readySpace[1]}」已创建并准备就绪！';
    }
    final granting = RegExp(
      r'^Granting app service account \(UID (\d+)\) access to (.+)\.\.\.$',
    ).firstMatch(raw);
    if (granting != null) {
      return '正在为应用服务账号（UID ${granting[1]}）无损追加访问权限：${granting[2]}…';
    }
    if (raw.startsWith('Creating dataset ')) {
      return raw.replaceFirst('Creating dataset ', '正在创建数据集 ');
    }
    if (raw.startsWith('Applying family permissions')) {
      return '正在写入家庭成员权限矩阵…';
    }
    if (raw.startsWith('Publishing SMB share')) {
      return raw.replaceFirst('Publishing SMB share', '正在发布 SMB 共享');
    }
    if (raw.startsWith('Enabling SMB file sharing service')) {
      return '正在启动 SMB 文件共享服务…';
    }
    if (raw.trim() == 'Requested configuration applied') {
      return '配置已应用完成';
    }
    if (raw.startsWith('Configuring daily Time-Machine snapshots')) {
      return '正在开启每日防误删时光机快照…';
    }
    return raw;
  }

  static String localizeConnectionError(String raw, {required bool isZh}) {
    final classified = DomainMessageLocalizer.classifyErrorString(raw);
    if (classified.code != AuthFailureCode.unknown) {
      return DomainMessageLocalizer.formatAuthFailure(
        classified.code,
        isZh: isZh,
        version: classified.detectedVersion,
        fallbackRaw: raw,
      );
    }
    return raw;
  }

  static String localizeAppState(String state, {required bool isZh}) {
    if (!isZh) return state;
    return switch (state.toUpperCase()) {
      'RUNNING' => '运行中',
      'STOPPED' => '已停止',
      'DEPLOYING' => '部署中',
      'CRASHED' => '异常退出',
      _ => state,
    };
  }

  static String localizeDiskStatus(String status, {required bool isZh}) {
    if (!isZh) return status;
    return switch (status.toUpperCase()) {
      'ONLINE' => '在线健康',
      'DEGRADED' => '降级预警',
      'FAULTED' => '故障',
      'OFFLINE' => '已离线',
      'REMOVED' => '已拔出',
      'UNAVAIL' => '不可用',
      _ => status,
    };
  }

  static String localizeUpsMode(String mode, {required bool isZh}) {
    if (!isZh) return mode.isEmpty ? 'OK' : mode;
    return switch (mode.toUpperCase()) {
      'MASTER' => '主控守护',
      'SLAVE' => '从属监听',
      '' => '正常',
      _ => mode,
    };
  }

  static String localizeJobState(String state, {required bool isZh}) {
    if (!isZh) return state;
    return switch (state.toUpperCase()) {
      'WAITING' => '排队等待中',
      'RUNNING' => '正在执行',
      'SUCCESS' => '已完成',
      'FAILED' => '执行失败',
      'ABORTED' => '已中止',
      _ => state,
    };
  }
}
