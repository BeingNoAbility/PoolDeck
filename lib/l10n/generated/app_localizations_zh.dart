// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'PoolDeck';

  @override
  String get appTagline => '面向 TrueNAS 的开源本地控制台';

  @override
  String get navOverview => '总览';

  @override
  String get onboardingWelcomeTitle => '你好，PoolDeck';

  @override
  String get onboardingWelcomeSubtitle =>
      '清晰、直观地管理你的 TrueNAS 25.10+ —— 本地直连，使用官方接口，轻松驾驭存储、共享与应用。';

  @override
  String get onboardingScanLan => '扫描局域网 NAS';

  @override
  String get onboardingScanning => '正在扫描局域网中的 TrueNAS 设备...';

  @override
  String get onboardingNoDevicesFound => '暂未自动发现设备，你可以直接输入 NAS 的局域网 IP 或主机名连接。';

  @override
  String get onboardingDiscoveredServers => '已发现的局域网设备';

  @override
  String get onboardingManualEntry => '手动连接';

  @override
  String get onboardingHostLabel => '局域网 IP 或主机名';

  @override
  String get onboardingHostHint => '例如 192.168.1.50 或 truenas.local';

  @override
  String get onboardingUseHttps => '使用加密连接 HTTPS / WSS（推荐）';

  @override
  String get onboardingAuthModePassword => '账号密码登录';

  @override
  String get onboardingAuthModeApiKey => 'API Key 登录';

  @override
  String get onboardingUsernameLabel => '管理员用户名';

  @override
  String get onboardingPasswordLabel => '密码';

  @override
  String get onboardingApiKeyLabel => 'TrueNAS API Key';

  @override
  String get onboardingApiKeyHint => '1-xxxxxxxxxxxxxxxx...';

  @override
  String get onboardingPasswordNote =>
      '登录时使用密码向 TrueNAS 申请本设备专属 API Key，密码本身不保存。';

  @override
  String get onboardingConnectButton => '连接我的 NAS';

  @override
  String get onboardingTryDemoButton => '体验内置模拟 TrueNAS';

  @override
  String get onboardingDemoSubtitle => '一键连接内置 TrueNAS 模拟环境，免硬件体验完整界面与向导流程。';

  @override
  String get tofuTitle => '是否信任这台 NAS 的安全证书？';

  @override
  String get tofuMismatchTitle => '警告：NAS 安全证书已变更！';

  @override
  String get tofuBody =>
      'TrueNAS 默认使用本地自签名证书。确认这是你自己的设备后，PoolDeck 会将指纹锁定至系统钥匙串。';

  @override
  String tofuMismatchBody(String host) {
    return '$host 的证书指纹与上次信任记录不一致！仅当你刚刚主动重装了系统或更换了证书时才应继续。';
  }

  @override
  String get tofuFingerprintLabel => 'SHA-256 证书指纹';

  @override
  String get tofuHostLabel => '目标主机';

  @override
  String get tofuTrustAndContinue => '信任并连接';

  @override
  String get tofuCancel => '取消';

  @override
  String get connBadgeLan => '局域网直连';

  @override
  String get connBadgeRemote => '远程加密连接';

  @override
  String get connBadgeDemo => '本地模拟沙盒';

  @override
  String get healthAllGoodTitle => '一切健康，数据安心';

  @override
  String get healthAllGoodSubtitle => '所有存储池与硬盘状态正常，没有需要操心的告警。';

  @override
  String get healthAttentionTitle => '有事项需要留意';

  @override
  String healthAttentionSubtitle(int count) {
    return '当前有 $count 条提醒建议查看。';
  }

  @override
  String get healthCriticalTitle => '发现严重异常，请立即处理';

  @override
  String get healthCriticalSubtitle => '检测到存储池降级或硬盘异常，拔插硬盘前请务必先核对盘位与序列号。';

  @override
  String get dashboardSystemCardTitle => '系统脉搏';

  @override
  String get dashboardUptimeLabel => '连续运行';

  @override
  String get dashboardAdapterLabel => '协议适配层';

  @override
  String get dashboardPoolsTitle => '存储池概览';

  @override
  String get dashboardNoPoolsTitle => '尚未创建存储池';

  @override
  String dashboardNoPoolsBody(int count) {
    return '检测到 $count 块空闲硬盘就绪。可直接使用 PoolDeck 傻瓜建池向导或前往原生界面创建你的第一个受保护存储池。';
  }

  @override
  String get dashboardAlertsTitle => '健康提醒';

  @override
  String get dashboardNoAlerts => '当前无任何异常提醒，NAS 运行平稳安静。';

  @override
  String get dashboardRefresh => '刷新状态';

  @override
  String get dashboardOpenNativeUi => '打开原版 TrueNAS 界面';

  @override
  String get dashboardDisconnect => '切换 / 断开连接';

  @override
  String get poolStatusHealthy => '健康安全';

  @override
  String get poolStatusDegraded => '降级保护中（有盘异常）';

  @override
  String get poolStatusFaulted => '离线 / 故障';

  @override
  String poolUsedOfTotal(String used, String total) {
    return '已用 $used / 共 $total';
  }

  @override
  String get driveStatusUnused => '空闲可用';

  @override
  String get guardrailManagedLabel => 'PoolDeck 托管';

  @override
  String get guardrailEditableLabel => '标准可编辑';

  @override
  String get guardrailReadOnlyLabel => '只读安全保护';

  @override
  String get guardrailReadOnlyTooltip =>
      '检测到原生高级配置（如复杂 ACL 或异构拓扑），PoolDeck 已自动开启只读保护，防止误覆盖。';

  @override
  String get dryRunTitle => '执行前预览底层操作';

  @override
  String get dryRunSubtitle => '执行前可逐条确认即将发送给 TrueNAS 的操作。';

  @override
  String dryRunStepCount(int count) {
    return '共 $count 条 TrueNAS 操作';
  }

  @override
  String get dryRunConfirm => '确认执行';

  @override
  String get settingsAppearance => '外观与主题';

  @override
  String get settingsThemeSystem => '跟随系统';

  @override
  String get settingsThemeLight => '浅色';

  @override
  String get settingsThemeDark => '深色';

  @override
  String get settingsLanguage => '显示语言';

  @override
  String get settingsBiometricLock => '生物识别应用锁';

  @override
  String get settingsSavedServers => '已保存的 NAS 档案';

  @override
  String get settingsAbout => '关于 PoolDeck';

  @override
  String get settingsAboutBody => '基于 Apache-2.0 协议的开源本地 TrueNAS 客户端。';

  @override
  String get settingsPrivacyPolicy => '隐私政策';

  @override
  String get settingsPrivacyPolicySubtitle => '纯本地直连、零追踪，查看完整隐私说明';

  @override
  String get alertDismiss => '忽略';

  @override
  String get actionOpenNative => '前往原生 WebUI 编辑';

  @override
  String get poolCreateAction => '新建存储池';

  @override
  String get poolWizardTitle => '创建存储池向导';

  @override
  String get poolWizardNameLabel => '存储池名称';

  @override
  String get poolWizardNameHint => '例如 tank 或 family-data';

  @override
  String get poolWizardSelectDrives => '选择要加入的空闲硬盘';

  @override
  String get poolWizardProtectionTitle => '数据安全保护等级';

  @override
  String get poolProfileMirrorTitle => '双盘互备（允许坏 1 块，扩容最省心）';

  @override
  String get poolProfileMirrorDesc => '适合 2 块硬盘。两块盘互为镜像，读取快且后期扩容最灵活。';

  @override
  String get poolProfileRaidz1Title => '均衡防护（允许坏 1 块盘）';

  @override
  String get poolProfileRaidz1Desc => '适合 3–5 块硬盘。兼顾高容量利用率与单盘故障保护。';

  @override
  String get poolProfileRaidz2Title => '双保险防护（允许同时坏 2 块盘）';

  @override
  String get poolProfileRaidz2Desc => '适合 4 块及以上大容量硬盘，同时坏两块也能保住数据。';

  @override
  String get poolProfileStripeTitle => '无冗余直连（高危：STRIPE）';

  @override
  String get poolProfileStripeDesc => '无任何容错保护！任意一块硬盘损坏都会导致整个池数据全丢。';

  @override
  String get poolShowDangerOptions => '展开极客高危选项（无冗余模式）';

  @override
  String poolMixedDriveWarning(String wasted, String smallest) {
    return '检测到混容量硬盘：ZFS 会按最小盘（$smallest）对齐计算，约 $wasted 超出容量将暂时无法利用。';
  }

  @override
  String poolUsableCapacity(String usable) {
    return '预计可用空间：$usable';
  }

  @override
  String poolRedundancyCapacity(String overhead) {
    return '容错保护开销：$overhead';
  }

  @override
  String get poolPreviewAndCreate => '预览并创建存储池';

  @override
  String get spaceCreateAction => '新建共享空间';

  @override
  String get spaceWizardTitle => '新建共享空间（四步合一）';

  @override
  String get spacePoolLabel => '所属存储池';

  @override
  String get spaceNameLabel => '共享文件夹名称';

  @override
  String get spaceNameHint => '例如 FamilyPhotos 或 Movies';

  @override
  String get spaceDescLabel => '大白话备注（可选）';

  @override
  String get spaceDailySnapshotsToggle => '自动开启每日“防误删时光机”';

  @override
  String get spaceDailySnapshotsHint => '每天凌晨自动留档并保留 14 天，误删文件也能轻松找回。';

  @override
  String get spacePreviewAndCreate => '预览并创建空间';

  @override
  String get familyMembersTitle => '家庭成员访问权限';

  @override
  String get familyAddMemberAction => '添加家庭成员';

  @override
  String get familyAddMemberTitle => '新建家庭共享账号';

  @override
  String get familyUsernameLabel => '登录用户名（英文/数字）';

  @override
  String get familyFullNameLabel => '称呼 / 昵称（如 妈妈、Alice）';

  @override
  String get familyPasswordLabel => '登录密码';

  @override
  String get familyNoMembersHint => '还没有家庭成员账号，点击上方添加后即可分配文件夹读写权限。';

  @override
  String get accessHidden => '不可见';

  @override
  String get accessReadOnly => '只读';

  @override
  String get accessReadWrite => '可读写';

  @override
  String get spaceSavePermissions => '预览并保存权限';

  @override
  String get familyCardAction => '家人连接卡片';

  @override
  String get familyCardTitle => '发给家人的连接卡片';

  @override
  String get familyCardCopyAction => '一键复制连接说明';

  @override
  String get familyCardCopied => '连接说明已复制到剪贴板';

  @override
  String get mountSmbAction => '一键挂载为本地磁盘';

  @override
  String get editPermissionsAction => '调整权限';

  @override
  String get timeMachineAction => '文件版本历史';

  @override
  String timeMachineTitle(String space) {
    return '文件版本历史 / 防误删快照 — $space';
  }

  @override
  String get timeMachinePolicyTitle => '自动留档保护策略';

  @override
  String get timeMachinePresetLight => '轻量 7 天';

  @override
  String get timeMachinePresetDaily14 => '家庭推荐 (14天)';

  @override
  String get timeMachinePresetHourly => '高频 (每小时+30天)';

  @override
  String get timeMachinePresetCustom => '自定义（来自 TrueNAS 原生）';

  @override
  String get timeMachineTakeNowAction => '立即拍一张快照';

  @override
  String get timeMachineLabelHint => '可选备注（例如 整理前备份）';

  @override
  String timeMachineSnapshotsTitle(int count) {
    return '历史恢复点（$count）';
  }

  @override
  String get timeMachineNoSnapshots => '暂无历史快照。点击“立即拍一张快照”或开启自动留档策略。';

  @override
  String get timeMachineSafeCloneAction => '安全克隆恢复（推荐）';

  @override
  String timeMachineSafeCloneSuccess(String dataset) {
    return '已安全克隆至临时恢复目录“$dataset”，原文件夹完全不受影响。';
  }

  @override
  String get timeMachineRollbackAction => '原地回滚（高危）';

  @override
  String timeMachineRollbackSuccess(String dataset) {
    return '已将“$dataset”原地回滚至所选快照点。';
  }

  @override
  String get timeMachineShareRecoveryToggle => '同时发布为临时 SMB 共享文件夹方便直接打开';

  @override
  String faultyDriveBannerTitle(String pool) {
    return '存储池“$pool”检测到故障/缺失硬盘';
  }

  @override
  String faultyDriveBannerBody(String disk, String serial, String status) {
    return '硬盘 $disk（序列号尾号 …$serial）状态为 $status。当前容错已降级，请尽快更换新盘以恢复数据安全。';
  }

  @override
  String get faultyDriveReplaceAction => '引导换盘修复';

  @override
  String get replaceWizardTitle => '引导式换盘修复向导（4 步）';

  @override
  String get replaceStep1Title => '1. 核对故障盘身份证（防拔错好盘）';

  @override
  String get replaceStep1Body =>
      '在拔出任何硬盘前，请务必对照机箱硬盘标签上的序列号（S/N）最后 6 位，确认完全一致后再操作：';

  @override
  String get replaceSerialLast6Label => '序列号后 6 位（核对标识）';

  @override
  String get replaceStep2Title => '2. 安全离线与物理更换硬盘';

  @override
  String replaceAlreadyOfflineHint(String status) {
    return 'TrueNAS 已标记该硬盘为 $status，无需再执行软件离线。装入新硬盘后直接进入第 3 步。';
  }

  @override
  String get replaceOfflineNowAction => '先将故障盘安全离线';

  @override
  String get replaceStep3Title => '3. 选择用于顶替的空闲新硬盘';

  @override
  String replaceMinSizeHint(String minSize) {
    return '新硬盘最低容量要求：$minSize';
  }

  @override
  String replaceNoEligibleDrives(String minSize) {
    return '当前没有满足最低容量（$minSize）的空闲硬盘。插入新盘后请点击刷新。';
  }

  @override
  String get replaceEligibleBadge => '容量匹配可用';

  @override
  String get replaceIneligibleBadge => '容量不足';

  @override
  String get replaceStep4Title => '4. 预览并开始重建数据（Resilver）';

  @override
  String get replaceStartAction => '预览并开始换盘重建';

  @override
  String replaceSuccessBanner(String pool) {
    return '换盘重建已完成！存储池“$pool”正在恢复或已恢复健康。';
  }

  @override
  String get appsPoolUnconfiguredTitle => '尚未启用 Docker 应用引擎';

  @override
  String get appsPoolUnconfiguredBody =>
      '请选择用于存放容器应用数据的存储池（TrueNAS 会自动创建隐藏的系统目录「ix-apps」）。';

  @override
  String get appsPoolSelectLabel => '应用存放存储池';

  @override
  String get appsPoolEnableAction => '一键启用应用引擎';

  @override
  String appsEngineRunningBadge(String pool) {
    return '应用引擎已就绪（$pool）';
  }

  @override
  String appsRemoteConfiguredBadge(String host) {
    return '已绑定远程地址：$host';
  }

  @override
  String get appsRemoteManageAction => '修改远程地址';

  @override
  String get appsInstalledEmpty => '尚未安装任何 Docker 应用，可从下方挑选安全审计过的精选应用一键部署。';

  @override
  String get appsInstallAction => '一键安装';

  @override
  String get appsStartAction => '启动';

  @override
  String get appsStopAction => '停止';

  @override
  String get appsOpenWebUiAction => '打开应用';

  @override
  String get appsRemoveAction => '卸载';

  @override
  String get appsDescTailscale => '无需公网 IP，点对点加密组网随时连回家中 NAS。';

  @override
  String get appsDescImmich =>
      '私有化家庭 AI 相册与视频自动备份，本地替代 iCloud 与 Google Photos。';

  @override
  String get appsDescJellyfin => '私有家庭影院海报墙与多端串流播放，支持 Intel/AMD 核显硬件解码。';

  @override
  String get appsDescFilebrowser => '轻量级网页文件管理器，随时用浏览器上传下载与分享 NAS 文件夹。';

  @override
  String appWizardTitle(String appName) {
    return '安装 $appName';
  }

  @override
  String get appWizardNameLabel => '应用实例名称（小写英文/数字）';

  @override
  String get appWizardFolderLabel => '挂载的共享空间文件夹';

  @override
  String get appWizardNoSpacesHint => '请先在「共享空间」中创建一个文件夹，再挂载给该应用使用。';

  @override
  String get appWizardPortLabel => '网页访问端口';

  @override
  String get appWizardHwTranscodeToggle => '开启核显硬件转码加速（挂载 /dev/dri）';

  @override
  String get appWizardDeployAction => '预览并部署';

  @override
  String get tailscaleWizardTitle => 'Tailscale 一键远程回家向导';

  @override
  String get tailscaleStep1Title => '1. 在 TrueNAS 上部署 Tailscale 容器（已安装可跳过）';

  @override
  String get tailscaleAuthKeyLabel => 'Tailscale 授权密钥（Auth Key）';

  @override
  String get tailscaleAuthKeyHint =>
      'tskey-auth-...（在 Tailscale 后台 Settings → Keys 生成）';

  @override
  String get tailscaleHostnameLabel => 'NAS 在 Tailscale 网络中的名称';

  @override
  String get tailscaleExitNodeToggle => '同时开启出口节点（出差时借用家中网络出口）';

  @override
  String get tailscaleDeployBtn => '预览并部署 Tailscale';

  @override
  String get tailscaleStep2Title => '2. 绑定 Tailscale 地址到 PoolDeck';

  @override
  String get tailscaleRemoteHostLabel => 'Tailscale MagicDNS 域名或 100.x IP';

  @override
  String get tailscaleRemoteHostHint =>
      '例如 truenas.tail1234.ts.net 或 100.88.42.10';

  @override
  String get tailscaleSaveRemoteBtn => '保存远程地址';

  @override
  String tailscaleSavedNotice(String host) {
    return '远程地址已保存！离开家庭 Wi-Fi 后 PoolDeck 将自动加密连接至 $host。';
  }

  @override
  String get loginModeFullAdminTitle => '完整管理模式';

  @override
  String get readOnlyBadgeClient => '安全只读中';

  @override
  String get readOnlyBadgeServer => 'TrueNAS 服务端只读账号';

  @override
  String get readOnlyUnlockAction => '解锁管理';

  @override
  String get readOnlyLockAction => '切回只读';

  @override
  String get readOnlyUnlockDialogTitle => '切换为完整管理模式？';

  @override
  String get readOnlyUnlockDialogBody =>
      '当前处于只读巡检保护状态。解锁后将开放引导式写入操作（所有高影响变更仍会先经执行前操作预览确认）。';

  @override
  String get navConfigVault => '配置保险箱';

  @override
  String get configVaultBackupCardTitle => '官方整机配置加密备份';

  @override
  String get configVaultBackupCardBody =>
      '通过 TrueNAS 官方接口（core.download）下载完整系统配置归档，便于灾备与迁移恢复。';

  @override
  String get configVaultIncludeSecrets =>
      '包含密码种子（secretseed）与加密池密钥（强烈建议勾选并妥善保管）';

  @override
  String get configVaultDownloadAction => '立即下载官方配置备份';

  @override
  String configVaultBackupsListTitle(int count) {
    return '已保存的官方整机备份（$count）';
  }

  @override
  String get configVaultNoBackups => '本机尚未保存官方配置备份，建议在系统升级或大改配置前先一键留档。';

  @override
  String get configVaultAuditTitle => '声明式配置审计快照与对比';

  @override
  String get configVaultCaptureAction => '拍一张配置审计快照';

  @override
  String get configVaultTabTimeline => '历史变更 Diff';

  @override
  String get configVaultTabBaseline => '家用安全基线';

  @override
  String get configVaultNoChanges => '与上次配置审计快照相比，未发现任何配置变更。';

  @override
  String get configVaultNeedSnapshotHint =>
      '先拍一张配置审计快照，之后每次改动都能像 Git Diff 一样清晰对比差异。';

  @override
  String configVaultNotesTitle(int count) {
    return '我的本地配置备忘录（$count）';
  }

  @override
  String get configVaultAddNoteAction => '添加 / 编辑注释';

  @override
  String get configVaultNoteHint => '例如：父母电视机专用影库，切勿删除！';

  @override
  String get configVaultFixSafelyAction => '去安全向导修改';

  @override
  String get catRemoteAccess => '远程回家';

  @override
  String get catPhotoLibrary => '家庭相册';

  @override
  String get catMediaCenter => '影音与下载';

  @override
  String get catPeerBackup => '好友加密互备';

  @override
  String get catWebFiles => '文件与网盘';

  @override
  String appsDetectedExistingBadge(String source) {
    return '已识别现有安装（$source）';
  }

  @override
  String get appsDescZerotier => '灵活虚拟局域网组网，支持自建 Moon 节点，适合国内复杂宽带环境。';

  @override
  String get appsDescSyncthing => '与好友 NAS 异地互助容灾：客户端端到端内容加密并混淆文件名，对方磁盘仅存密文。';

  @override
  String get appWizardZeroTierNetLabel => 'ZeroTier 16 位网络 ID';

  @override
  String get appWizardClientCardTitle => '官方客户端连接说明';

  @override
  String get syncthingPairAction => '好友加密互备配对';

  @override
  String get syncthingDialogTitle => '好友异地加密互备保险箱（Syncthing）';

  @override
  String get syncthingMyDeviceIdLabel => '本机设备码（发给好友配对）';

  @override
  String get syncthingApiKeyLabel => 'Syncthing REST API 密钥';

  @override
  String get syncthingConnectBtn => '连接 Syncthing';

  @override
  String get syncthingRoleSender => '把我的文件加密存到好友家（对方看不见文件名）';

  @override
  String get syncthingRoleReceiver => '腾出空间帮好友加密托管（Receive Encrypted）';

  @override
  String get syncthingPeerIdLabel => '好友 NAS 的 Syncthing 设备码';

  @override
  String get syncthingPeerNameLabel => '好友备注名（如 老张家 NAS）';

  @override
  String get syncthingFolderLabel => '互备保险箱名称';

  @override
  String get syncthingPassphraseLabel => '端到端加密口令（同时加密内容与混淆文件名）';

  @override
  String get syncthingGenPassBtn => '生成强口令';

  @override
  String get syncthingPairSubmitBtn => '预览并完成加密配对';

  @override
  String get syncthingPairSuccess => '加密互备配对已完成！对方磁盘仅存储混淆密文块，隐私完全安全。';

  @override
  String get otpDialogTitle => '两步验证（2FA 动态口令）';

  @override
  String otpDialogBody(String username) {
    return '账号「$username」已开启两步验证，请输入验证器 App 上的 6 位数字动态码完成登录。';
  }

  @override
  String get otpCodeLabel => '6 位动态验证码';

  @override
  String get otpSubmitAction => '验证并登录';

  @override
  String get otpUseApiKeyHint =>
      '提示：也可以在 TrueNAS 网页端签发 API Key 直接粘贴登录，跳过每次输入 2FA 动态码。';

  @override
  String get configVaultServerRoDisabledHint =>
      'TrueNAS 服务端只读账号无权导出官方原始配置包（因归档可包含密钥种子）；你仍可正常使用下方的 7 域声明式配置审计、Diff 对比与本地备忘本。';

  @override
  String get storageZvolsTitle => '块存储卷（ZVOL，供虚拟机 / iSCSI 使用）';

  @override
  String storageScrubScheduled(String schedule) {
    return '定时数据校验：$schedule';
  }

  @override
  String get storageAutoTrimBadge => 'Auto-TRIM 已开启';

  @override
  String get spacesViewSharedFirst => '共享空间';

  @override
  String get spacesViewAllTree => '全部数据集';

  @override
  String get spacesHiddenShareBadge => '隐藏共享';

  @override
  String get tmInheritedBannerTitle => '已受存储池递归快照策略保护';

  @override
  String tmInheritedBannerBody(int count, String summary) {
    return '当前已继承 $count 条父级/存储池递归计划：$summary';
  }

  @override
  String get catOpsAndSecurity => '运维与反代';

  @override
  String get appBindCustomUrlAction => '绑定自定义网址';

  @override
  String appCustomUrlDialogTitle(String appName) {
    return '为 $appName 绑定访问网址';
  }

  @override
  String get appCustomUrlInputHint =>
      '如 https://photos.home.arpa 或 http://192.168.1.50:2283（留空则清除）';

  @override
  String appCustomUrlSavedNotice(String appName) {
    return '已在本机保存 $appName 的快捷访问网址。';
  }

  @override
  String get appUpdateAvailableBadge => '镜像有更新';

  @override
  String get sidebarCollapseTooltip => '收起侧边栏';

  @override
  String get sidebarExpandTooltip => '展开侧边栏';

  @override
  String unusedBaysTitle(int count) {
    return '可用空闲盘位（$count）';
  }

  @override
  String get unusedBaysSubtitle => '未分配的空盘，可用于新建存储池或坏盘热更换。';

  @override
  String get bayRoleData => '数据盘';

  @override
  String get bayRoleCache => 'L2ARC 缓存';

  @override
  String get bayRoleLog => 'SLOG 日志';

  @override
  String get bayRoleSpare => '热备盘';

  @override
  String get bayRoleSpecial => '元数据盘';

  @override
  String get onboardingPillZeroMod => '官方接口';

  @override
  String get onboardingPillLocalFirst => '本地直连';

  @override
  String get onboardingPillReadOnlySafe => '支持只读模式';

  @override
  String get opsTabNotifications => '通知与警报';

  @override
  String get opsTabServices => '系统服务';

  @override
  String get opsTabSecurity => '安全与 2FA';

  @override
  String get opsTabGeneral => '常规与密钥';

  @override
  String get storageTabPools => '存储池与盘位';

  @override
  String get storageTabProtection => '数据保护 (3-2-1)';

  @override
  String get spacesTabSmb => 'SMB 共享';

  @override
  String get spacesTabNfs => 'NFS 与块存储';

  @override
  String get spacesTabAccounts => '用户与用户组';

  @override
  String get opsTabNetwork => '网络管理';

  @override
  String get opsTabAutomation => '自动化与启动';

  @override
  String get opsPlanSaveSystemOutboundEmailSmtp => '保存系统发信邮箱 (SMTP) 配置';

  @override
  String opsPlanBindAlertRecipientEmailFor(Object p0) {
    return '为管理员「$p0」绑定警报收件邮箱';
  }

  @override
  String get opsPlanCreateEnableEmailAlertNotification =>
      '自动创建并启用 Email 故障警报推送通道';

  @override
  String get opsPlanSaveEmailAlertNotificationSetup => '保存邮件与告警通知链路';

  @override
  String get opsPlanUpdatesTruenasOutboundSmtpSettings =>
      '将更新 TrueNAS 系统发信邮箱配置，确保硬件与存储池异常能及时推送到您的收件箱。';

  @override
  String get opsPlanSendTestEmail => '发送测试邮件';

  @override
  String get opsPlanSendsATestEmailUsing => '通过当前已保存的 SMTP 配置发送一封测试邮件以验证连通性。';

  @override
  String get opsPlanSendTestMessageViaMail => '触发 TrueNAS 邮件发送任务';

  @override
  String opsPlanCreateAlertService(Object p0) {
    return '新建告警通道「$p0」';
  }

  @override
  String opsPlanUpdateAlertService(Object p0) {
    return '更新告警通道「$p0」';
  }

  @override
  String opsPlanConfiguresExternalTruenasAlertChannel(Object p0, Object p1) {
    return '配置 TrueNAS 外部推送通道（$p0，最低告警级别：$p1）。';
  }

  @override
  String opsPlanDeleteAlertService(Object p0) {
    return '删除告警通道「$p0」';
  }

  @override
  String get opsPlanTruenasWillStopSendingAlert =>
      '删除后 TrueNAS 将不再通过该通道发送告警通知。';

  @override
  String opsPlanTestAlertService(Object p0) {
    return '测试告警通道「$p0」';
  }

  @override
  String get opsPlanSendsATestAlertTo => '向该通道发送一条测试告警消息以确认接收正常。';

  @override
  String get opsPlanTriggerAlertserviceTest => '发送测试告警';

  @override
  String get opsPlanUpdateAlertClassPolicies => '更新告警类别策略';

  @override
  String opsPlanSavesCustomAlertLevelFrequency(Object p0) {
    return '自定义指定告警类型的推送频率或静音规则（共 $p0 条自定义规则）。';
  }

  @override
  String get opsPlanSaveAlertclassesUpdate => '保存告警类别策略';

  @override
  String opsPlanCreateScrubScheduleFor(Object p0) {
    return '为「$p0」创建定期 Scrub 校验';
  }

  @override
  String opsPlanUpdateScrubScheduleFor(Object p0) {
    return '更新「$p0」定期 Scrub 校验';
  }

  @override
  String opsPlanSchedulesPeriodicZfsIntegrityVerificati(Object p0) {
    return '定期校验 ZFS 数据块校验和并静默修复位翻转（最小间隔 $p0 天）。';
  }

  @override
  String get opsPlanCreatePeriodicScrubTask => '创建定期 Scrub 任务';

  @override
  String get opsPlanUpdatePeriodicScrubTask => '更新定期 Scrub 任务';

  @override
  String opsPlanDeleteScrubScheduleFor(Object p0) {
    return '删除「$p0」定期 Scrub 计划';
  }

  @override
  String get opsPlanRemovesTheAutomaticScrubSchedule =>
      '删除后该存储池将不再自动执行定期校验，您仍可随时手动触发。';

  @override
  String get opsPlanDeleteScrubTask => '删除定期 Scrub 任务';

  @override
  String opsPlanSetsZfsPoolPropertyAutotrim(Object p0) {
    return '将 ZFS 存储池属性 autotrim 设为 $p0，帮助 SSD/NVMe 在后台回收闲置闪存块以维持写入性能。';
  }

  @override
  String get opsPlanUpdatePoolAutotrimProperty => '更新存储池 autotrim 属性';

  @override
  String opsPlanUpdateDrivePowerNotes(Object p0) {
    return '更新硬盘 $p0 电源与备注';
  }

  @override
  String opsPlanStandbyApm(Object p0, Object p1) {
    return '休眠策略：$p0 · APM：$p1';
  }

  @override
  String get opsPlanUpdateDiskAttributes => '写入硬盘配置参数';

  @override
  String opsPlanUpdateDatasetProperties(Object p0) {
    return '修改数据集「$p0」属性';
  }

  @override
  String get opsPlanUpdatesZfsDatasetQuotaCompression =>
      '在线调整数据集配额、压缩算法、块大小或备注，不影响现有数据。';

  @override
  String get opsPlanUpdateZfsDatasetProperties => '更新 ZFS 数据集属性';

  @override
  String opsPlanUnlockEncryptedDataset(Object p0) {
    return '解锁加密数据集「$p0」';
  }

  @override
  String get opsPlanUnlockMountEncryptedZfsDataset => '解锁并挂载 ZFS 加密卷';

  @override
  String opsPlanLockEncryptedDataset(Object p0) {
    return '锁定加密数据集「$p0」';
  }

  @override
  String get opsPlanUnmountsTheDatasetAndUnloads =>
      '将卸载该数据集并从内存中清除 ZFS 加密密钥。正在访问该目录的共享或应用会立即中断。';

  @override
  String get opsPlanUnmountLockEncryptedDataset => '卸载并锁定加密卷';

  @override
  String opsPlanStartsTheDaemonImmediately(Object p0) {
    return '立即启动 $p0 后台服务。';
  }

  @override
  String opsPlanStopsImmediatelyActiveClientsWill(Object p0) {
    return '立即停止 $p0 服务，依赖该服务的客户端连接将中断。';
  }

  @override
  String get opsPlanStartDaemon => '启动服务';

  @override
  String get opsPlanStopDaemon => '停止服务';

  @override
  String opsPlanRestartService(Object p0) {
    return '重启系统服务「$p0」';
  }

  @override
  String opsPlanReloadsConfigurationAndRestarts(Object p0) {
    return '重新加载配置并重启 $p0 服务。';
  }

  @override
  String get opsPlanRestartDaemon => '重启系统服务';

  @override
  String get opsPlanSaveUpsPowerProtectionSettings => '保存 UPS 断电保护配置';

  @override
  String get opsPlanConfiguresAutomatedCleanShutdownOn =>
      '配置市电断电时的自动关机策略，保护 ZFS 阵列元数据与未落盘缓存。';

  @override
  String get opsPlanUpdateUpsConfiguration => '更新 UPS 参数';

  @override
  String get opsPlanEnableUpsServiceAtBoot => '开启 UPS 开机自启';

  @override
  String get opsPlanStartUpsMonitoringService => '立即启动 UPS 监控服务';

  @override
  String get opsPlanSaveSshSecuritySettings => '保存 SSH 服务安全配置';

  @override
  String get opsPlanUpdateSshDaemonSettings => '更新 SSH 守护进程配置';

  @override
  String get opsPlanSaveGlobalSmbSettings => '保存 SMB 全局服务配置';

  @override
  String get opsPlanUpdatesGlobalSmbProtocolOptions =>
      '更新局域网文件共享全局特性（工作组、macOS 扩展、多通道加速与协议版本）。';

  @override
  String get opsPlanSecurityWarningSmb1HasKnown =>
      '安全警告：SMB1 存在已知高危漏洞（如永恒之蓝），仅建议为极老旧无法升级的硬件临时开启。';

  @override
  String get opsPlanCompatibilityNoticeRequiringSmb3Minimum =>
      '兼容性提示：强制最低 SMB3 可能使部分老旧电视盒子、打印机或嵌入式设备无法挂载。';

  @override
  String get opsPlanUpdateSmbGlobalConfig => '写入 SMB 全局配置';

  @override
  String get opsPlanSaveGlobalNfsSettings => '保存 NFS 全局服务配置';

  @override
  String get opsPlanUpdatesNfsProtocolVersionsAnd =>
      '更新 NFSv3/v4 协议支持与非 root 挂载选项。';

  @override
  String get opsPlanUpdateNfsGlobalConfig => '写入 NFS 全局配置';

  @override
  String get opsPlanSaveFtpServiceSettings => '保存 FTP 服务配置';

  @override
  String get opsPlanUpdatesFtpPortConnectionLimits =>
      '更新 FTP 端口、并发连接数与 TLS 加密设置。';

  @override
  String get opsPlanUpdateFtpGlobalConfig => '写入 FTP 全局配置';

  @override
  String opsPlanGenerate2faTotpSecretFor(Object p0) {
    return '为「$p0」生成动态口令 (2FA) 密钥';
  }

  @override
  String get opsPlanGeneratesAFreshTotpSecret =>
      '将在 TrueNAS 中生成新的 TOTP 动态口令密钥并展示离线二维码，供身份验证器 App 扫描绑定。';

  @override
  String get opsPlanGenerateUser2faTotpSecret => '签发/刷新个人 2FA TOTP 密钥';

  @override
  String opsPlanClear2faSecretFor(Object p0) {
    return '清除「$p0」的 2FA 密钥';
  }

  @override
  String get opsPlanRemovesTheTotpSecretAssociated => '将清除该账号已绑定的 TOTP 动态口令密钥。';

  @override
  String get opsPlanUnsetUser2faSecret => '清除用户 2FA 密钥';

  @override
  String get opsPlanEnableGlobalTruenasTwoFactor => '开启 TrueNAS 全局双因素认证 (2FA)';

  @override
  String get opsPlanDisableGlobalTruenasTwoFactor => '关闭 TrueNAS 全局双因素认证 (2FA)';

  @override
  String get opsPlanPasswordLoginsWillRequireA =>
      '开启后，使用密码登录 WebUI 或 PoolDeck 时均需输入 6 位动态验证码（API Key 不受影响）。';

  @override
  String get opsPlanPasswordLoginsWillNoLonger => '关闭后将不再强制要求密码登录提供动态验证码。';

  @override
  String get opsPlanUpdateGlobal2faPolicy => '更新全局 2FA 策略';

  @override
  String get opsPlanSaveTruenasSystemGeneralSettings => '保存 TrueNAS 系统常规设置';

  @override
  String get opsPlanUpdatesSystemTimezoneHttpsRedirect =>
      '更新系统时区、HTTPS 自动跳转或 WebUI 监听端口。';

  @override
  String get opsPlanYouModifiedWebuiPortsRestarting =>
      '您修改了 WebUI 端口，重启 WebUI 服务后连接地址将随之变化，请记牢新端口号。';

  @override
  String get opsPlanUpdateSystemGeneralConfig => '更新系统常规配置';

  @override
  String opsPlanAddNtpServer(Object p0) {
    return '添加 NTP 时间服务器「$p0」';
  }

  @override
  String opsPlanUpdateNtpServer(Object p0) {
    return '编辑 NTP 时间服务器「$p0」';
  }

  @override
  String get opsPlanKeepsTruenasSystemClockAccurate =>
      '保持 NAS 系统时钟精准，避免 2FA 动态码与 TLS 证书因时间偏差校验失败。';

  @override
  String get opsPlanCreateNtpServer => '添加 NTP 服务器';

  @override
  String opsPlanDeleteNtpServer(Object p0) {
    return '删除 NTP 服务器「$p0」';
  }

  @override
  String get opsPlanRemovesThisNtpServerFrom => '从系统时间同步列表中移除该 NTP 服务器。';

  @override
  String opsPlanCreateApiKey(Object p0) {
    return '签发新 API 密钥「$p0」';
  }

  @override
  String opsPlanIssuesANewTruenasApi(Object p0) {
    return '为账号「$p0」签发一个新的 TrueNAS API Key。密钥明文仅展示一次，请妥善保存。';
  }

  @override
  String get opsPlanIssueTruenasApiKey => '签发 TrueNAS API Key';

  @override
  String opsPlanRevokeApiKey(Object p0) {
    return '撤销 API 密钥「$p0」';
  }

  @override
  String get opsPlanImmediatelyRevokesAccessForAny =>
      '撤销后使用该密钥的设备或第三方服务将立即失去访问权限。';

  @override
  String get opsPlanRevokeDeleteApiKey => '撤销并删除 API Key';

  @override
  String opsPlanGenerateImportSelfSignedTls(Object p0) {
    return '生成并导入自签名 TLS 证书「$p0」';
  }

  @override
  String opsPlanImportSelfSignedCert(Object p0) {
    return '导入自签名证书「$p0」';
  }

  @override
  String get opsPlanActivateForTruenasWebui => '绑定为 WebUI 活动证书';

  @override
  String opsPlanSwitchWebuiCertificateTo(Object p0) {
    return '切换 WebUI 证书为「$p0」';
  }

  @override
  String opsPlanSetsAsTheActiveTruenas(Object p0) {
    return '将 TrueNAS 管理界面的 HTTPS 证书切换为「$p0」。切换后重新连接时 PoolDeck 会提醒您核对新证书的 SHA-256 指纹。';
  }

  @override
  String get opsPlanUpdateActiveWebuiCertificate => '切换 WebUI 活动证书';

  @override
  String opsPlanDeleteUnusedTlsCertificate(Object p0) {
    return '删除未使用的 TLS 证书「$p0」';
  }

  @override
  String opsPlanPermanentlyDeletesUnusedCertificate(Object p0) {
    return '永久删除证书「$p0」（严禁删除当前正在使用的 WebUI 活动证书）。';
  }

  @override
  String opsPlanDeleteCertificate(Object p0) {
    return '删除证书 #$p0';
  }

  @override
  String opsPlanUpdateAcmeAuthenticator(Object p0) {
    return '更新 ACME DNS 认证器「$p0」';
  }

  @override
  String opsPlanAddAcmeAuthenticator(Object p0) {
    return '新增 ACME DNS 认证器「$p0」';
  }

  @override
  String get opsPlanConfiguresDns01AuthenticatorFor =>
      '配置自动续签 Let\'s Encrypt 通配符/内网域名的 DNS-01 认证器（API 令牌已自动脱敏）。';

  @override
  String opsPlanUpdateAuthenticator(Object p0) {
    return '更新认证器 #$p0';
  }

  @override
  String opsPlanCreateAuthenticator(Object p0) {
    return '新建认证器「$p0」';
  }

  @override
  String opsPlanDeleteAcmeAuthenticator(Object p0) {
    return '删除 ACME DNS 认证器「$p0」';
  }

  @override
  String opsPlanRemovesDns01Authenticator(String p0) {
    return '删除 DNS-01 认证器「$p0」。删除后依赖该认证器的 ACME 证书将无法自动续签。';
  }

  @override
  String opsPlanDeleteAuthenticator(Object p0) {
    return '删除认证器 #$p0';
  }

  @override
  String netPlanStageChangesFor(Object p0) {
    return '暂存网卡「$p0」修改';
  }

  @override
  String netPlanStageNewInterface(Object p0) {
    return '暂存新建接口「$p0」';
  }

  @override
  String get netPlanStagesConfigurationChangesSafelyWithout =>
      '本次仅将配置写入 TrueNAS 待提交草稿队列，不会立即中断网络；保存后请点击顶部「测试应用更改（60 秒自动回滚）」使之生效。';

  @override
  String netPlanNoticeCarriesYourActivePooldeck(Object p0) {
    return '提示：您正在编辑当前管理连接所在的网卡「$p0」。下一步测试应用时若失联，TrueNAS 将在 60 秒后自动回滚恢复原网络！';
  }

  @override
  String netPlanStageUpdateFor(Object p0) {
    return '暂存更新接口「$p0」';
  }

  @override
  String netPlanStageCreate(Object p0) {
    return '暂存创建接口「$p0」';
  }

  @override
  String netPlanVmBridgeWizardStaged(Object p0) {
    return '虚拟机网桥「$p0」一键向导（暂存）';
  }

  @override
  String netPlanMigratesFromOntoNewBridge(String p0, String p1, String p2) {
    return '将物理网卡 $p1 的 IP（$p0）无损迁移至新建网桥 $p2，并把 $p1 设为无 IP 的网桥成员。此步骤先进入暂存队列，随后点击顶部「测试应用更改（60 秒自动回滚）」即可生效。';
  }

  @override
  String get netPlanAfterStagingClickTestChanges =>
      '务必在暂存完成后点击顶部「测试应用更改（60 秒自动回滚）」，确认连通后再点击「保持更改」固化。';

  @override
  String netPlanClearIpDhcpOn(Object p0) {
    return '清空物理网卡 $p0 的 IP 与 DHCP';
  }

  @override
  String netPlanCreateBridgeWithMember(Object p0, Object p1, Object p2) {
    return '新建网桥 $p0 ($p1) 并挂载 $p2';
  }

  @override
  String netPlanStageDeleteInterface(Object p0) {
    return '暂存删除虚拟接口「$p0」';
  }

  @override
  String netPlanStagesRemovalOfInterfaceApplied(Object p0) {
    return '将删除接口「$p0」写入待提交队列（需随后测试应用并确认）。';
  }

  @override
  String netPlanDeleteInterface(Object p0) {
    return '删除接口 $p0';
  }

  @override
  String netPlanTestNetworkChangesSAuto(Object p0) {
    return '测试应用网络更改（$p0 秒防失联保护）';
  }

  @override
  String netPlanAppliesStagedInterfaceChangesImmediatel(Object p0) {
    return '立即应用所有已暂存的网卡与网桥修改。如果新网络导致您失联，TrueNAS 将在 $p0 秒后自动回滚到原先可用的网络配置！';
  }

  @override
  String netPlanCommitWithSRollbackTimer(Object p0) {
    return '提交测试并开启 $p0 秒回滚倒计时';
  }

  @override
  String get netPlanSaveGlobalNetworkSettings => '保存全局网络配置 (主机名 / DNS / 网关)';

  @override
  String get netPlanUpdatesTruenasHostnameDnsNameservers =>
      '更新 TrueNAS 主机名、DNS 解析服务器及默认网关。';

  @override
  String get netPlanUpdateGlobalNetworkConfiguration => '更新全局网络配置';

  @override
  String get netPlanUpdateStaticRoute => '更新静态路由';

  @override
  String get netPlanCreateStaticRoute => '新建静态路由';

  @override
  String netPlanConfiguresStaticRouteForDestination(Object p0) {
    return '配置目标网段 $p0 的静态路由转发规则。';
  }

  @override
  String netPlanUpdateRoute(Object p0) {
    return '更新静态路由 #$p0';
  }

  @override
  String netPlanCreateRoute(Object p0) {
    return '新建静态路由 $p0';
  }

  @override
  String get netPlanDeleteStaticRoute => '删除静态路由';

  @override
  String netPlanRemovesStaticRouteToVia(Object p0, Object p1) {
    return '移除前往 $p0（网关 $p1）的静态路由。';
  }

  @override
  String netPlanDeleteRoute(Object p0) {
    return '删除静态路由 #$p0';
  }

  @override
  String get netPlanUpdateCronJob => '更新定时任务';

  @override
  String get netPlanCreateCronJob => '新建定时任务';

  @override
  String netPlanSavesScheduledCronJob(Object p0) {
    return '保存定时任务「$p0」，按设定周期自动在 TrueNAS 上运行。';
  }

  @override
  String get netPlanRunCronJobNow => '立即运行定时任务';

  @override
  String netPlanImmediatelyRunsAs(Object p0, Object p1) {
    return '以用户 $p0 立即执行命令：$p1';
  }

  @override
  String netPlanRunCronJob(Object p0) {
    return '运行定时任务 #$p0';
  }

  @override
  String get netPlanDeleteCronJob => '删除定时任务';

  @override
  String netPlanRemovesCronJob(Object p0) {
    return '移除定时任务「$p0」。';
  }

  @override
  String get netPlanUpdateInitShutdownScript => '更新开关机脚本';

  @override
  String get netPlanCreateInitShutdownScript => '新建开关机脚本';

  @override
  String netPlanRunsAutomaticallyDuringTruenasPhase(Object p0) {
    return '在系统阶段 $p0 自动执行指定命令或脚本。';
  }

  @override
  String netPlanUpdateInitScript(Object p0) {
    return '更新启停脚本 #$p0';
  }

  @override
  String netPlanCreateInitScript(Object p0) {
    return '新建启停脚本 ($p0)';
  }

  @override
  String get netPlanDeleteInitShutdownScript => '删除开关机脚本';

  @override
  String netPlanRemoves(Object p0, Object p1) {
    return '移除「$p0」($p1)。';
  }

  @override
  String netPlanDeleteInitScript(Object p0) {
    return '删除启停脚本 #$p0';
  }

  @override
  String netPlanActivateBootEnvironment(Object p0) {
    return '设为下次启动环境「$p0」';
  }

  @override
  String netPlanSetsAsActiveOnNext(Object p0) {
    return '下次重启 TrueNAS 时将从系统快照「$p0」启动（可用于系统更新异常回滚）。';
  }

  @override
  String netPlanActivateBootEnv(Object p0) {
    return '激活启动环境 $p0';
  }

  @override
  String netPlanKeepProtect(Object p0) {
    return '锁定保护启动环境「$p0」';
  }

  @override
  String netPlanUnlock(Object p0) {
    return '解除锁定启动环境「$p0」';
  }

  @override
  String get netPlanPreventsAutomaticPruningOrAccidental =>
      '锁定后该启动环境不会被自动清理或误删。';

  @override
  String get netPlanRemovesKeepProtection => '解除锁定保护后该启动环境可被正常清理。';

  @override
  String netPlanSetKeep(Object p0) {
    return '设置 keep=$p0';
  }

  @override
  String netPlanCloneBootEnvironment(Object p0) {
    return '克隆启动环境 → $p0';
  }

  @override
  String netPlanClonesInto(Object p0, Object p1) {
    return '基于「$p0」创建一个新的系统启动快照「$p1」。';
  }

  @override
  String netPlanDestroyBootEnvironment(Object p0) {
    return '销毁历史启动环境「$p0」';
  }

  @override
  String netPlanPermanentlyDeletesInactiveBootEnvironme(Object p0) {
    return '永久删除未激活的历史启动环境「$p0」以释放系统启动盘空间。';
  }

  @override
  String netPlanDestroyBootEnv(Object p0) {
    return '销毁启动环境 $p0';
  }

  @override
  String get netPlanScrubOsBootPool => '校验系统启动盘 (Boot Pool Scrub)';

  @override
  String get netPlanRunsAnOnlineZfsChecksum =>
      '对 TrueNAS 系统启动盘（boot-pool）执行在线完整性校验。';

  @override
  String get netPlanStartBootPoolScrub => '启动 boot-pool Scrub';

  @override
  String get nasPlanUploadRestoreTruenasConfiguration => '上传并恢复 TrueNAS 整机配置';

  @override
  String nasPlanUploadsKbToReplacingAll(Object p0, Object p1, Object p2) {
    return '将配置归档「$p0」($p1 KB) 上传至 TrueNAS「$p2」并覆盖当前全部系统配置。上传完成后 TrueNAS 将自动重启生效！';
  }

  @override
  String get nasPlanCriticalConfigRestoreOverwritesUsers =>
      '极高危：整机配置恢复会覆盖当前用户、共享、网络、服务与任务配置并立即重启 TrueNAS，请确认备份文件来自匹配版本且已完成二次核对。';

  @override
  String nasPlanUploadConfigArchiveViaTofu(Object p0) {
    return '经 TOFU HTTPS 上传配置归档 ($p0)';
  }

  @override
  String get protPlanUpdatePeriodicSnapshotTask => '更新定期快照计划';

  @override
  String get protPlanCreatePeriodicSnapshotTask => '创建定期快照计划';

  @override
  String protPlanConfiguresAutomaticZfsSnapshotRetentio(Object p0) {
    return '为数据集 $p0 配置自动 ZFS 快照保留与调度策略，防止误删与勒索软件。';
  }

  @override
  String protPlanUpdateSnapshotTask(Object p0) {
    return '更新定期快照 #$p0';
  }

  @override
  String get protPlanCreateSnapshotTask => '新建定期快照计划';

  @override
  String get protPlanRunPeriodicSnapshotNow => '立即执行定期快照任务';

  @override
  String protPlanImmediatelyTriggersSnapshotTaskOn(Object p0, Object p1) {
    return '将立即按任务 #$p0 规则对 $p1 拍摄一次瞬时快照（零停机、秒级完成）。';
  }

  @override
  String protPlanTriggerSnapshotTask(Object p0) {
    return '手动触发快照任务 #$p0';
  }

  @override
  String get protPlanDeletePeriodicSnapshotTask => '删除定期快照任务';

  @override
  String protPlanStopsAutomatedSnapshotSchedulingFor(Object p0) {
    return '停止 $p0 的自动快照调度（已拍摄的历史快照不会被立即删除）。';
  }

  @override
  String protPlanDeleteSnapshotTask(Object p0) {
    return '删除快照任务 #$p0';
  }

  @override
  String get protPlanUpdateCloudStorageCredential => '更新云存储凭证';

  @override
  String get protPlanAddCloudStorageCredential => '新增云存储凭证';

  @override
  String protPlanSavesCloudCredentialSecretKeys(Object p0) {
    return '保存云端对象存储/网盘连接凭证「$p0」，密钥字段仅由 TrueNAS 服务端安全加密保存。';
  }

  @override
  String protPlanUpdateCloudCredential(Object p0) {
    return '更新云凭证 #$p0';
  }

  @override
  String protPlanCreateCloudCredential(Object p0) {
    return '创建云凭证「$p0」';
  }

  @override
  String get protPlanDeleteCloudCredential => '删除云存储凭证';

  @override
  String protPlanRemovesCloudCredentialEnsureNo(Object p0) {
    return '删除云凭证「$p0」（请确保没有云同步或云备份任务仍在引用它）。';
  }

  @override
  String get protPlanUpdateCloudSyncTask => '更新云同步任务';

  @override
  String get protPlanCreateCloudSyncTask => '创建云同步任务';

  @override
  String protPlanConfiguresToSyncLocalFolders(Object p0) {
    return '配置「$p0」将本地目录与云端对象存储/网盘保持定时异地同步。';
  }

  @override
  String protPlanUpdateCloudSync(Object p0) {
    return '更新云同步任务 #$p0';
  }

  @override
  String protPlanCreateCloudSync(Object p0) {
    return '新建云同步任务「$p0」';
  }

  @override
  String get protPlanRunCloudSyncNow => '立即执行云同步';

  @override
  String protPlanImmediatelyTriggers(Object p0, Object p1, Object p2) {
    return '立即运行「$p0」（$p1 / $p2）。';
  }

  @override
  String protPlanStartCloudSync(Object p0) {
    return '启动云同步任务 #$p0';
  }

  @override
  String get protPlanAbortCloudSyncTask => '中止云同步任务';

  @override
  String protPlanSendsAnAbortRequestTo(Object p0) {
    return '发送中止指令停止正在运行的「$p0」。';
  }

  @override
  String protPlanAbortCloudSync(Object p0) {
    return '中止云同步 #$p0';
  }

  @override
  String get protPlanDeleteCloudSyncTask => '删除云同步任务';

  @override
  String protPlanDeletesCloudSyncTaskLocal(Object p0) {
    return '删除云同步任务「$p0」（不会删除本地或云端已有文件）。';
  }

  @override
  String protPlanDeleteCloudSync(Object p0) {
    return '删除云同步任务 #$p0';
  }

  @override
  String get protPlanUpdateEncryptedCloudBackup => '更新加密云备份 (Restic)';

  @override
  String get protPlanCreateEncryptedCloudBackup => '创建加密云备份 (Restic)';

  @override
  String protPlanConfiguresDeduplicatedEncryptedResticS(Object p0) {
    return '使用 Restic 对「$p0」执行去重端到端加密云端版本备份，请务必妥善离线保管备份加密密码。';
  }

  @override
  String protPlanUpdateCloudBackup(Object p0) {
    return '更新加密云备份 #$p0';
  }

  @override
  String protPlanCreateCloudBackup(Object p0) {
    return '新建加密云备份「$p0」';
  }

  @override
  String get protPlanRunEncryptedCloudBackupNow => '立即执行加密云备份';

  @override
  String protPlanImmediatelyRunsEncryptedIncrementalBac(Object p0) {
    return '立即将「$p0」增量加密上传至云端仓库。';
  }

  @override
  String protPlanStartCloudBackup(Object p0) {
    return '启动加密云备份 #$p0';
  }

  @override
  String get protPlanAbortEncryptedCloudBackup => '中止加密云备份';

  @override
  String protPlanAbortsRunningEncryptedCloudBackup(Object p0) {
    return '中止正在进行的加密云备份「$p0」。';
  }

  @override
  String protPlanAbortCloudBackup(Object p0) {
    return '中止加密云备份 #$p0';
  }

  @override
  String get protPlanDeleteCloudBackupTask => '删除加密云备份任务';

  @override
  String protPlanDeletesTaskCloudResticRepository(Object p0) {
    return '删除任务「$p0」（云端已上传的加密快照仓库数据不会被删除）。';
  }

  @override
  String protPlanDeleteCloudBackup(Object p0) {
    return '删除加密云备份 #$p0';
  }

  @override
  String get protPlanUpdateSshKeychainCredential => '更新 SSH 密钥链凭证';

  @override
  String get protPlanCreateSshKeychainCredential => '创建 SSH 密钥链凭证';

  @override
  String protPlanSavesForZfsReplicationAnd(Object p0) {
    return '保存「$p0」供 ZFS 异地复制与 Rsync SSH 免密通道使用（私钥已在预览中自动脱敏）。';
  }

  @override
  String protPlanUpdateKeychain(Object p0) {
    return '更新密钥链 #$p0';
  }

  @override
  String protPlanCreateKeychain(Object p0) {
    return '新建密钥链「$p0」';
  }

  @override
  String get protPlanDeleteSshKeychainCredential => '删除 SSH 密钥链凭证';

  @override
  String protPlanRemovesEnsureNoReplicationOr(Object p0) {
    return '移除「$p0」（请先解除依赖它的复制或 Rsync 任务）。';
  }

  @override
  String protPlanDeleteKeychainCredential(Object p0) {
    return '删除密钥链凭证 #$p0';
  }

  @override
  String get protPlanUpdateZfsReplicationTask => '更新 ZFS 复制任务';

  @override
  String get protPlanCreateZfsReplicationTask => '创建 ZFS 复制任务';

  @override
  String protPlanConfiguresForIncrementalZfsSnapshot(Object p0) {
    return '配置「$p0」执行 ZFS 块级增量快照复制（支持本机跨池或 SSH 异地 TrueNAS 容灾）。';
  }

  @override
  String protPlanUpdateReplication(Object p0) {
    return '更新 ZFS 复制 #$p0';
  }

  @override
  String protPlanCreateReplication(Object p0) {
    return '新建 ZFS 复制「$p0」';
  }

  @override
  String get protPlanRunZfsReplicationNow => '立即运行 ZFS 复制';

  @override
  String protPlanImmediatelyRunsReplicatingSnapshotsTo(Object p0, Object p1) {
    return '立即触发「$p0」向目标 $p1 推送增量快照。';
  }

  @override
  String protPlanRunReplication(Object p0) {
    return '运行 ZFS 复制 #$p0';
  }

  @override
  String get protPlanDeleteZfsReplicationTask => '删除 ZFS 复制任务';

  @override
  String protPlanDeletesReplicationTaskSourceAnd(Object p0) {
    return '删除复制任务「$p0」（源与目标数据集及已复制快照保持不变）。';
  }

  @override
  String protPlanDeleteReplication(Object p0) {
    return '删除 ZFS 复制 #$p0';
  }

  @override
  String get protPlanUpdateRsyncTask => '更新 Rsync 同步任务';

  @override
  String get protPlanCreateRsyncTask => '创建 Rsync 同步任务';

  @override
  String protPlanConfiguresFileLevelIncrementalRsync(Object p0) {
    return '配置 Rsync 文件级增量同步「$p0」（兼容其他 NAS 与 Linux 服务器）。';
  }

  @override
  String get protPlanRunRsyncTaskNow => '立即执行 Rsync 同步';

  @override
  String protPlanImmediatelyRunsRsyncTask(Object p0) {
    return '立即运行 Rsync「$p0」。';
  }

  @override
  String protPlanRunRsyncTask(Object p0) {
    return '运行 Rsync 任务 #$p0';
  }

  @override
  String get protPlanDeleteRsyncTask => '删除 Rsync 任务';

  @override
  String protPlanDeletesRsyncTaskSyncedFiles(Object p0) {
    return '删除 Rsync 同步任务「$p0」（已同步的文件保留不变）。';
  }

  @override
  String sharePlanUpdateSmbShare(Object p0) {
    return '更新 SMB 共享「$p0」';
  }

  @override
  String get sharePlanUpdatesSmbShareStatusPurpose =>
      '调整 SMB 共享启停、用途预设、匿名访问与浏览可见性参数。';

  @override
  String get sharePlanUpdateSmbShareAcl => '更新 SMB 共享级权限 (Share ACL)';

  @override
  String sharePlanUpdatesShareLevelSmbAcl(Object p0) {
    return '更新共享「$p0」的 SMB 入口访问控制列表（不改动底层 ZFS 文件系统 ACL）。';
  }

  @override
  String sharePlanSaveShareAcl(Object p0) {
    return '保存「$p0」Share ACL';
  }

  @override
  String get sharePlanUpdateNfsShareExport => '更新 NFS 共享导出';

  @override
  String get sharePlanCreateNfsShareExport => '新建 NFS 共享导出';

  @override
  String sharePlanConfiguresNfsExportAndClient(Object p0) {
    return '配置路径 $p0 的 NFS 网络导出与访问白名单。';
  }

  @override
  String get sharePlanNoAuthorizedNetworksOrHosts =>
      '当前未设置允许网段或主机白名单，同一网络内的所有设备均可挂载此 NFS 目录！强烈建议限定局域网网段（如 192.168.1.0/24）。';

  @override
  String sharePlanUpdateNfsShare(Object p0) {
    return '更新 NFS 共享 #$p0';
  }

  @override
  String sharePlanCreateNfsShare(Object p0) {
    return '新建 NFS 共享 $p0';
  }

  @override
  String get sharePlanDeleteNfsShare => '删除 NFS 共享';

  @override
  String sharePlanStopsExportingUnderlyingDatasetAnd(Object p0) {
    return '停止导出 $p0（底层数据集和文件不受影响）。';
  }

  @override
  String sharePlanDeleteNfsExport(Object p0) {
    return '删除 NFS 导出 #$p0';
  }

  @override
  String sharePlanUpdateUser(Object p0) {
    return '更新用户「$p0」配置';
  }

  @override
  String sharePlanUpdateGroup(Object p0) {
    return '更新用户组「$p0」';
  }

  @override
  String sharePlanCreateGroup(Object p0) {
    return '新建用户组「$p0」';
  }

  @override
  String get sharePlanConfiguresGroupGidSmbSupport =>
      '配置用户组 GID、SMB 权限开关及成员归属（支持自定义 GID 对齐 Docker PGID）。';

  @override
  String sharePlanDeleteGroup(Object p0) {
    return '删除用户组「$p0」';
  }

  @override
  String sharePlanDeletesLocalGroupGidMember(Object p0, Object p1) {
    return '删除本地用户组「$p0」(GID $p1)，成员账号本身不会被删除。';
  }

  @override
  String sharePlanImportExistingPool(Object p0) {
    return '导入已有 ZFS 存储池「$p0」';
  }

  @override
  String sharePlanImportsExistingZfsPoolGuid(Object p0, Object p1) {
    return '将机箱内检测到的存量 ZFS 池「$p0」(GUID: $p1) 挂载上线，不格式化任何已有数据。';
  }

  @override
  String sharePlanImportPool(Object p0) {
    return '执行池导入任务「$p0」';
  }

  @override
  String sharePlanExpandPool(Object p0) {
    return '在线扩展存储池「$p0」容量';
  }

  @override
  String sharePlanExpandsZfsPoolOnlineTo(String p0) {
    return '在线扩展存储池「$p0」，释放替换大容量硬盘后的新增空间（不中断共享服务）。';
  }

  @override
  String sharePlanAttachMirrorDiskTo(Object p0) {
    return '为「$p0」加盘构建/扩展镜像';
  }

  @override
  String sharePlanAttachesUnusedDriveToVdev(
    String p0,
    String p1,
    String p2,
    String p3,
  ) {
    return '将空闲硬盘 $p0（$p1）附加至 $p2 Vdev（$p3），升级为冗余镜像保护。';
  }

  @override
  String sharePlanDestructiveWarningAllExistingData(Object p0) {
    return '高危提示：新选中的硬盘 $p0 上的所有旧数据将被彻底清空并开始同步（Resilver）。';
  }

  @override
  String sharePlanAttachToVdev(Object p0, Object p1) {
    return '附加 $p0 至 Vdev $p1';
  }

  @override
  String sharePlanUpgradeZfsFeatureFlagsOn(Object p0) {
    return '升级存储池「$p0」ZFS 特性版本';
  }

  @override
  String get sharePlanEnablesTheLatestOpenzfsFeature =>
      '启用当前 TrueNAS 版本支持的最新 OpenZFS 特性标志。';

  @override
  String get sharePlanIrreversibleOneWayOperationAfter =>
      '单向不可逆警示：升级后存储池无法回退，旧版本 TrueNAS 或其他较老 ZFS 系统将无法导入该池！';

  @override
  String sharePlanUpgradeZfsFlagsOn(Object p0) {
    return '执行 ZFS 特性升级「$p0」';
  }

  @override
  String sharePlanDestroyExportPool(Object p0) {
    return '销毁并导出存储池「$p0」';
  }

  @override
  String sharePlanExportDisconnectPool(Object p0) {
    return '安全导出 / 断开存储池「$p0」';
  }

  @override
  String sharePlanWarningPermanentlyWipesAllData(Object p0) {
    return '警告：将永久抹除存储池「$p0」上的全部数据并解除挂载！';
  }

  @override
  String sharePlanSafelyUnmountsWhilePreservingOn(Object p0) {
    return '安全卸载存储池「$p0」并保留盘上数据（可随时在当前或新主机重新导入）。';
  }

  @override
  String get sharePlanCriticalDestroyTrueIsChecked =>
      '极高危：已勾选 destroy=true，所有数据集、快照与共享文件将被永久摧毁且无法找回！';

  @override
  String get sharePlanOnDiskDataIsPreserved =>
      '盘上数据将被保留（destroy=false），但在重新导入前依赖该池的共享与应用将暂时不可用。';

  @override
  String sharePlanExportPool(Object p0) {
    return '导出存储池「$p0」';
  }

  @override
  String get sharePlanUpdateGlobalWebshareSettings => '更新 WebShare 全局设置';

  @override
  String get sharePlanUpdatesWebshareSearchIndexingPasskey =>
      '配置浏览器文件共享的 TrueSearch 索引、Passkey 无密码策略与 AI MCP 助手接入开关。';

  @override
  String get sharePlanSecurityNoticeAiMcpWrite =>
      '安全提示：已开启 AI MCP 写入权限，AI 助手将能在允许组内创建新文件/目录（无法覆盖或删除已有文件）。';

  @override
  String get sharePlanUpdateWebshareServiceConfig => '保存 WebShare 服务配置';

  @override
  String sharePlanUpdateWebshare(Object p0) {
    return '更新 WebShare 共享「$p0」';
  }

  @override
  String sharePlanCreateWebshare(Object p0) {
    return '新建 WebShare 网页共享「$p0」';
  }

  @override
  String sharePlanPublishesOverTruenas270(Object p0) {
    return '通过 TrueNAS 27.0 原生 WebShare 协议发布目录 $p0，可直接在浏览器访问并参与 TrueSearch 索引。';
  }

  @override
  String get sharePlanUpdateWebshareShare => '更新 WebShare 共享';

  @override
  String get sharePlanCreateWebshareShare => '创建 WebShare 共享';

  @override
  String sharePlanDeleteWebshare(Object p0) {
    return '删除 WebShare 共享「$p0」';
  }

  @override
  String sharePlanRemovesWebsharePublicationForAnd(Object p0) {
    return '停止通过网页共享发布目录 $p0，并断开当前访问该共享的浏览器会话（底层 ZFS 文件完好保留）。';
  }

  @override
  String get sharePlanDeleteWebshareEntry => '移除 WebShare 共享条目';

  @override
  String get sharePlanUpdateNativeS3ServiceConfig => '更新原生 S3 服务配置';

  @override
  String get sharePlanUpdatesTruenas270Native =>
      '调整 TrueNAS 27.0 原生 S3 监听端口、TLS、区域与托管根数据集设置。';

  @override
  String get sharePlanNoticeChangingListenersReactorThreads =>
      '提示：修改监听地址/端口、线程数或区域将短暂重启 S3 服务。';

  @override
  String get sharePlanUpdateS3GlobalConfig => '保存 S3 全局配置';

  @override
  String sharePlanUpdateS3Bucket(Object p0) {
    return '更新 S3 存储桶「$p0」';
  }

  @override
  String sharePlanCreateS3Bucket(Object p0) {
    return '创建 S3 存储桶「$p0」';
  }

  @override
  String get sharePlanUpdatesS3BucketEnabledState => '更新 S3 存储桶启用状态与归属账号配置。';

  @override
  String sharePlanExposesExistingDatasetAsA(Object p0) {
    return '以只读叠加模式（DATASET 布局）将现有数据集 $p0 暴露为 S3 存储桶，不破坏现有 SMB/NFS 文件。';
  }

  @override
  String sharePlanCreatesANativeReadWrite(Object p0) {
    return '新建标准读写 ZFS 原生 S3 存储桶「$p0」（支持 ZFS 快照与配额）。';
  }

  @override
  String sharePlanDeregisterS3Bucket(Object p0) {
    return '注销 S3 存储桶「$p0」';
  }

  @override
  String sharePlanStopsServingS3BucketIts(Object p0, Object p1) {
    return '停止通过 S3 协议提供存储桶「$p0」。底层 ZFS 数据集（$p1）与已存入对象将完好保留在硬盘上。';
  }

  @override
  String sharePlanCreateS3AccessKey(Object p0) {
    return '签发 S3 访问密钥「$p0」';
  }

  @override
  String sharePlanIssuesASigv4S3Credential(Object p0) {
    return '为账号 $p0 生成一组仅用于 S3 SigV4 签名的 Access Key / Secret（无法登录 TrueNAS 管理后台）。Secret 仅在创建成功时展示一次。';
  }

  @override
  String get sharePlanIssueS3Sigv4AccessKey => '签发 S3 SigV4 密钥';

  @override
  String sharePlanDeleteS3AccessKey(Object p0) {
    return '吊销 S3 访问密钥「$p0」';
  }

  @override
  String sharePlanRevokesKeyBackupClientsSigning(Object p0) {
    return '吊销密钥 $p0 后，使用该密钥签名的备份工具或应用将立即失去 S3 访问权限。';
  }

  @override
  String vmPlanImmediatelyCutsPowerToUnsaved(String p0) {
    return '强行切断虚拟机「$p0」电源（相当于直接拔插头），可能导致客户机内未落盘数据损坏。';
  }

  @override
  String vmPlanSendsCommandTo(Object p0, Object p1) {
    return '向虚拟机「$p1」发送 $p0 指令。';
  }

  @override
  String get vmPlanWarningPreferGracefulShutdownAcpi =>
      '高危：优先建议使用「优雅关机 (ACPI)」，仅在系统卡死无响应时使用强行断电。';

  @override
  String vmPlanUpdateVm(Object p0) {
    return '更新虚拟机「$p0」配置';
  }

  @override
  String vmPlanCreateVm(Object p0) {
    return '创建虚拟机「$p0」';
  }

  @override
  String vmPlanAttachVirtualDevice(Object p0) {
    return '挂载虚拟设备 ($p0)';
  }

  @override
  String vmPlanCloneVm(Object p0) {
    return '克隆虚拟机「$p0」';
  }

  @override
  String vmPlanClonesIntoNewVm(String p0, String p1) {
    return '将虚拟机「$p0」的配置与磁盘快照完整克隆为新虚拟机「$p1」。';
  }

  @override
  String vmPlanDeleteVm(Object p0) {
    return '删除虚拟机「$p0」';
  }

  @override
  String vmPlanDangerDeletesAndPermanentlyDestroys(Object p0) {
    return '高危：删除虚拟机「$p0」并永久销毁关联的 ZVOL 虚拟磁盘！';
  }

  @override
  String vmPlanDeletesVmDefinitionSafeDefault(Object p0) {
    return '删除虚拟机定义「$p0」（安全默认：保留底层 ZVOL 虚拟磁盘以防误丢数据）。';
  }

  @override
  String get vmPlanZvolsTrueIsEnabledAll =>
      '已勾选 zvols=true：关联的虚拟磁盘数据将被永久摧毁且无法找回！';

  @override
  String vmPlanUpdateVmDevice(Object p0) {
    return '更新虚拟设备 ($p0)';
  }

  @override
  String vmPlanAddVmDevice(Object p0) {
    return '挂载新虚拟设备 ($p0)';
  }

  @override
  String get vmPlanConfiguresVmVirtualHardwareTakes =>
      '配置虚拟机的硬件设备（更改通常在虚拟机下次启动后生效）。';

  @override
  String vmPlanUpdateDevice(Object p0) {
    return '更新设备 #$p0';
  }

  @override
  String vmPlanCreateDevice(Object p0) {
    return '创建 $p0 设备';
  }

  @override
  String vmPlanRemoveVmDevice(Object p0) {
    return '移除虚拟设备 ($p0)';
  }

  @override
  String vmPlanDetachesFromTheVmUnderlying(Object p0) {
    return '从虚拟机解除挂载 $p0（不销毁底层 ZVOL 数据）。';
  }

  @override
  String vmPlanDeleteDevice(Object p0) {
    return '移除设备 #$p0';
  }

  @override
  String vmPlanStartLxcContainer(Object p0) {
    return '启动 LXC 容器「$p0」';
  }

  @override
  String vmPlanStartsLxcSystemContainerRoot(Object p0, Object p1) {
    return '启动生产级系统容器「$p0」（根数据集：$p1）。';
  }

  @override
  String vmPlanStartContainer(Object p0) {
    return '启动容器 #$p0';
  }

  @override
  String vmPlanForceKillContainer(Object p0) {
    return '强制终止容器「$p0」';
  }

  @override
  String vmPlanGracefullyStopContainer(Object p0) {
    return '优雅停止容器「$p0」';
  }

  @override
  String get vmPlanImmediatelyKillsContainerProcessesUnsave =>
      '立即强杀容器进程，可能导致容器内未落盘写入损坏。';

  @override
  String vmPlanSendsCleanShutdownSignalFalls(String p0) {
    return '向容器发送关机信号，等待最多 $p0 秒后如未退出再强停。';
  }

  @override
  String get vmPlanCautionForceKillTerminatesImmediately =>
      '高危操作：强杀相当于直接断电，请仅在容器无响应时使用。';

  @override
  String vmPlanUpdateLxcContainer(Object p0) {
    return '修改 LXC 容器配置「$p0」';
  }

  @override
  String get vmPlanUpdatesDescriptionMemoryCapCpu =>
      '更新容器的描述、内存上限、CPU 绑定、开机自启与关机超时（资源上限将在下次启动时生效）。';

  @override
  String get vmPlanUpdateContainerParameters => '更新容器参数';

  @override
  String vmPlanDeleteLxcContainer(Object p0) {
    return '删除 LXC 容器「$p0」';
  }

  @override
  String get vmPlanWarningPermanentlyDestroysTheContainer =>
      '警告：将永久销毁容器及其根数据集下的所有子数据集、快照与克隆！';

  @override
  String vmPlanDeletesContainerSafeDefaultRecursive(Object p0) {
    return '删除容器「$p0」（安全默认 recursive=false：若存在子数据集或快照将拒绝销毁）。';
  }

  @override
  String get vmPlanCriticalRecursiveTruePermanentlyDestroys =>
      '极高危：recursive=true 将不可逆地清除容器关联的子数据集与全部快照，且可能中断依赖这些快照的复制任务！';

  @override
  String get vmPlanForceTrueEnabledRunningContainer =>
      '已开启 force=true：如容器仍在运行将被先强行停止。';

  @override
  String vmPlanDeleteContainer(Object p0) {
    return '销毁容器 #$p0';
  }

  @override
  String get vmPlanUpdateGlobalLxcSettings => '更新全局 LXC 容器环境设置';

  @override
  String get vmPlanUpdatesDefaultLxcContainerPool =>
      '配置 LXC 容器默认存储池、网络网桥及默认 IPv4/IPv6 子网。';

  @override
  String get vmPlanUpdateGlobalLxcConfig => '保存全局 LXC 配置';

  @override
  String get auditCheckTruenasOsVersion => 'TrueNAS 系统版本';

  @override
  String get auditCheckDockerAppsPool => 'Docker 应用存储池';

  @override
  String get auditCheckEncryptedRemoteEndpoint => '加密远程访问地址';

  @override
  String get auditCheckStoragePoolRedundancy => '存储池数据冗余保护';

  @override
  String get auditCheckNoPools => '未建池';

  @override
  String get auditCheckStripePool => '存在 STRIPE';

  @override
  String auditCheckProtected(Object p0) {
    return '$p0 池达标';
  }

  @override
  String get auditCheckRecommendedMirrorRaidz1Raidz2Redunda =>
      '建议：使用镜像 / RAIDZ1 / RAIDZ2 阵列防止单盘故障丢数据';

  @override
  String get auditCheckNoStoragePoolCreatedYet => '尚未创建任何存储池';

  @override
  String get auditCheckZeroRedundancyStripePoolDetected =>
      '检测到无冗余直连 (STRIPE) 存储池';

  @override
  String auditCheckPoolSProtected(Object p0) {
    return '$p0 个存储池均已开启冗余保护';
  }

  @override
  String get auditCheckZfsPoolCapacityHeadroom80 => 'ZFS 存储池水位线 (< 80%)';

  @override
  String get auditCheckHealthy => '水位健康';

  @override
  String get auditCheckRecommendedKeepZfsPoolUsage =>
      '建议：ZFS 使用率超过 80% 会显著加剧碎片化并拖慢写入，超过 90% 属高危';

  @override
  String auditCheckPoolsOver80(String p0) {
    return '以下存储池已超 80% 警戒线：$p0';
  }

  @override
  String get auditCheckAllStoragePoolsHaveHealthy => '全部存储池剩余空间充裕（< 80%）';

  @override
  String get auditCheckScheduledZfsPoolScrub => 'ZFS 定期校验 (Scrub)';

  @override
  String auditCheckPools(Object p0, Object p1) {
    return '$p0/$p1 池已启';
  }

  @override
  String get auditCheckRecommendedPeriodicScrubEnabledOn =>
      '建议：每个存储池均开启定期 Scrub 校验，及时修复静默位翻转';

  @override
  String auditCheckEnabledOnAllPoolS(Object p0) {
    return '已在全部 $p0 个存储池启用';
  }

  @override
  String auditCheckOnlyPoolSHaveA(Object p0, Object p1) {
    return '仅 $p0/$p1 个存储池配置了 Scrub 任务';
  }

  @override
  String get auditCheckDriveThermalsZfsIO => '硬盘温控与 ZFS I/O 错误计数';

  @override
  String get auditCheck0Issues => '0 异常';

  @override
  String auditCheckIssueS(Object p0) {
    return '$p0 项异常';
  }

  @override
  String get auditCheckRecommendedDriveTemperatures50C =>
      '建议：硬盘运行温度 < 50°C，且 ZFS 读/写/校验错误计数为 0';

  @override
  String get auditCheckAllDrivesCoolWith0 => '所有硬盘温度正常且 0 I/O 错误';

  @override
  String get auditCheckEncryptedDatasetKeyBackup => 'ZFS 加密数据集密钥灾备';

  @override
  String auditCheckEncrypted(Object p0) {
    return '$p0 个加密卷';
  }

  @override
  String get auditCheckReminderExportStoreZfsEncryption =>
      '提示：检测到 ZFS 加密数据集，务必通过配置保险箱定期导出并离线保管加密密钥';

  @override
  String auditCheckDetectedEncryptedDatasetSKeep(Object p0) {
    return '已识别 $p0 个加密数据集，建议导出含密钥的官方备份至离线 U 盘';
  }

  @override
  String get auditCheckSharedSpaceAutoSnapshotCoverage => '核心共享空间自动快照覆盖';

  @override
  String auditCheckUncovered(Object p0) {
    return '$p0 个未覆盖';
  }

  @override
  String auditCheckActive(Object p0) {
    return '$p0 个计划';
  }

  @override
  String get auditCheckRecommendedEverySmbBackedDataset =>
      '建议：每个承载 SMB 数据的共享数据集都应被定时快照（含递归任务）覆盖，防勒索或误删';

  @override
  String auditCheckSharedDatasetsWithoutSnapshotSchedul(String p0) {
    return '以下共享数据集尚未被定时快照覆盖：$p0';
  }

  @override
  String auditCheckAllSharedDatasetsCoveredSchedule(Object p0) {
    return '全部共享数据集均已覆盖（共 $p0 个计划）';
  }

  @override
  String get auditCheckNoAutomaticSnapshotSchedulesConfigur => '尚未配置自动定时快照';

  @override
  String get auditCheckZfsReplicationCloudSyncJobs => '异地复制 / 云同步任务状态';

  @override
  String auditCheckFailed(Object p0) {
    return '$p0 项失败';
  }

  @override
  String get auditCheckRecommendedKeepOffsiteReplicationClo =>
      '建议：定期核对 3-2-1 异地同步任务日志，确保灾备链路可用';

  @override
  String get auditCheckUpsBatteryPowerProtection => 'UPS 不间断电源断电保护';

  @override
  String get auditCheckNotSet => '未配置';

  @override
  String get auditCheckRecommendedConfigureUpsForClean =>
      '建议：配置 UPS 防意外断电损毁 ZFS 写入缓存或阵列元数据';

  @override
  String get auditCheckUpsConfiguredActive => 'UPS 已配置并启用';

  @override
  String get auditCheckNoUpsConfigured =>
      '未检测到 UPS 配置（若有市电波动风险建议接入 USB/网络 UPS）';

  @override
  String get auditCheckWebuiTlsCertificateValidity => 'WebUI TLS 证书有效期';

  @override
  String auditCheckExpiredDAgo(Object p0) {
    return '已过期 $p0 天';
  }

  @override
  String auditCheckDLeft(Object p0) {
    return '剩余 $p0 天';
  }

  @override
  String get auditCheckRecommendedRenewTlsCertificateAt =>
      '建议：TrueNAS 默认内置自签名证书到期后不会自动续签，建议到期前 30 天内续签或接入 ACME';

  @override
  String auditCheckCertificateExpiredDaysAgo(Object p0, Object p1) {
    return '证书「$p0」已过期 $p1 天，请在 TrueNAS 后台续签';
  }

  @override
  String auditCheckCertificateValidForMoreDays(Object p0, Object p1) {
    return '证书「$p0」剩余有效 $p1 天';
  }

  @override
  String get auditCheckWebuiForceHttpHttpsRedirect => '管理后台强制 HTTPS 跳转';

  @override
  String get auditCheckOff => '未强制';

  @override
  String get auditCheckRecommendedEnableHttpHttpsRedirect =>
      '建议：开启 HTTP 自动跳转 HTTPS，避免局域网明文暴露管理凭据';

  @override
  String get auditCheckHttpsRedirectEnabled => '已启用强制 HTTPS 跳转';

  @override
  String get auditCheckHttpHttpsRedirectIsDisabled => '未开启 HTTP→HTTPS 自动跳转';

  @override
  String get auditCheckAlertNotificationChannels => '故障告警通知推送通道';

  @override
  String get auditCheckNone => '无';

  @override
  String get auditCheckRecommendedEnable1AlertService =>
      '建议：至少启用 1 个告警推送（邮件 / Telegram / Webhook），防止坏盘后浑然不知';

  @override
  String auditCheckAlertNotificationServiceSActive(Object p0) {
    return '已启用 $p0 个告警通知服务';
  }

  @override
  String get auditCheckNoExternalAlertNotificationService => '未启用任何外部告警推送通道';

  @override
  String get auditCheckSmbAnonymousGuestExposure => 'SMB 匿名访客暴露检查';

  @override
  String auditCheckGuestOpen(Object p0) {
    return '$p0 个允许匿名';
  }

  @override
  String get auditCheckLocked => '无匿名共享';

  @override
  String get auditCheckRecommendedDisableGuestAccessOn =>
      '建议：除只读公共目录外，关闭 SMB 的「Allow Guest Access」防止局域网任意设备无密读写';

  @override
  String auditCheckGuestAccessibleSmbShares(String p0) {
    return '检测到允许匿名访客的 SMB 共享：$p0';
  }

  @override
  String get auditCheckAllSmbSharesRequireAuthentication => '所有 SMB 共享均需账号认证访问';

  @override
  String get auditCheckUnrestrictedNfsExports => 'NFS 无网段白名单导出检查';

  @override
  String auditCheckUnrestricted(Object p0) {
    return '$p0 处无限制';
  }

  @override
  String get auditCheckRecommendedRestrictNfsExportsBy =>
      '建议：为 NFS 共享指定允许的局域网段或主机 IP 白名单';

  @override
  String auditCheckNfsExportsWithNoNetwork(String p0) {
    return '以下 NFS 共享未限制客户端网段/主机：$p0';
  }

  @override
  String get auditCheckAdminTwoFactorAuth2fa => '管理员双因素验证 (2FA)';

  @override
  String get auditCheckDisabled => '未开启';

  @override
  String get auditCheckRecommendedEnableGlobal2faTotp =>
      '建议：为管理员开启全局 2FA 动态口令保护';

  @override
  String get auditCheckEnabledGloballyOnTruenas => '已在 TrueNAS 全局开启';

  @override
  String get auditCheckDisabledEnableInSystemOps =>
      '尚未开启（可前往「系统 → 2FA 与证书」扫码开启）';

  @override
  String get auditCheckSshKeyOnlyNoRoot => 'SSH 仅密钥与禁 Root 加固';

  @override
  String auditCheckNeedsHardening(String p0) {
    return '$p0 项待加固';
  }

  @override
  String get auditCheckHardened => '已加固';

  @override
  String get auditCheckRecommendedDisableSshPasswordAuth =>
      '建议：关闭 SSH 密码登录与 root 直连，仅允许普通管理员 SSH 公钥';

  @override
  String get auditCheckSshPasswordAuthRootLogin => '已禁用 SSH 密码登录与 root 直连';

  @override
  String get auditCheckOfficialTruenasUpdates => 'TrueNAS 官方安全更新';

  @override
  String get auditCheckChecking => '检查中…';

  @override
  String get auditCheckUpToDate => '已是最新';

  @override
  String get auditCheckRecommendedKeepTruenasOnThe => '建议：保持 TrueNAS 为官方最新稳定版本';

  @override
  String auditCheckUpdateAvailable(Object p0) {
    return '发现官方新版本：$p0';
  }

  @override
  String get auditCheckCheckingForOfficialUpdates => '正在联网检查 TrueNAS 官方更新…';

  @override
  String get auditCheckDockerAppsHealthImagePinning => 'Docker 应用健康与镜像版本锁定';

  @override
  String auditCheckCrashed(Object p0) {
    return '$p0 个崩溃';
  }

  @override
  String auditCheckLatest(Object p0) {
    return '$p0 个用 :latest';
  }

  @override
  String get auditCheckRecommendedZeroCrashedContainersAnd =>
      '建议：确保容器无 CRASHED 状态，且生产自定义 Compose 尽量锁定具体镜像版本号避免 :latest 突发破坏性更新';

  @override
  String auditCheckAllAppsHealthyWithPinned(Object p0) {
    return '全部 $p0 个应用运行稳定且版本明确';
  }

  @override
  String auditCheckAppRuntimeImagePinningFinding(Object p0) {
    return '共发现 $p0 项应用运行/镜像版本建议';
  }

  @override
  String get auditCheckKvmVirtualMachinesHealth => 'KVM 虚拟机状态健康度';

  @override
  String auditCheckError(Object p0) {
    return '$p0 台异常';
  }

  @override
  String get auditCheckRecommendedReviewVmsReportingError =>
      '建议：排查处于 ERROR 态的虚拟机（常见于已关机直通 PCIe/USB 设备变动）';

  @override
  String auditCheckVmsReportingError(String p0) {
    return 'TrueNAS 报告异常虚拟机：$p0';
  }

  @override
  String auditCheckAllVmsNormal(Object p0) {
    return '全部 $p0 台虚拟机状态正常';
  }

  @override
  String get auditCheckPhysicalNicLinkSpeed => '物理网卡链路速率检查';

  @override
  String get auditCheckFullSpeed => '链路正常';

  @override
  String get auditCheckRecommendedEnsurePhysicalNicsAre =>
      '建议：确保千兆/万兆物理网口未因网线接触不良意外降速至 100Mbps';

  @override
  String auditCheckPotentialLinkSpeedDowngrade(String p0) {
    return '检测到疑似降速网口：$p0';
  }

  @override
  String get auditCheckActivePhysicalInterfacesNegotiatingN =>
      '活动物理网卡均处于正常高速协商状态';

  @override
  String get auditCheckEncryptedRemoteAccessEndpoint => '加密远程回家通道';

  @override
  String get auditCheckBound => '已绑定';

  @override
  String get auditCheckDetected => '待绑定地址';

  @override
  String get auditCheckRecommendedBindAVpnIp =>
      '建议：配置 Tailscale / ZeroTier / WireGuard / 自有域名，外出无缝加密访问';

  @override
  String auditCheckDetectedOnNasBindRemote(String p0) {
    return '已在 NAS 检测到 $p0 — 建议在 PoolDeck 绑定远程地址';
  }

  @override
  String get auditCheckNotConfiguredYet => '尚未配置';

  @override
  String get auditCheckSmbFileSharingService => 'SMB 文件共享服务状态';

  @override
  String get auditCheckStopped => '已停止';

  @override
  String get auditCheckRunning => '运行中';

  @override
  String get auditCheckRecommendedRunningWhenSmbShares =>
      '建议：存在共享空间时保持 SMB 服务正常运行';

  @override
  String get auditCheckUnknown => '未知';

  @override
  String opsPlanEnableAutoTrim(Object p0) {
    return '开启「$p0」SSD 自动 TRIM';
  }

  @override
  String opsPlanDisableAutoTrim(Object p0) {
    return '关闭「$p0」SSD 自动 TRIM';
  }

  @override
  String get opsPlanUnlockSummaryPassphrase =>
      '使用您提供的口令在 TrueNAS 内存中加载加密密钥并重新挂载目录。口令不会落盘保存。';

  @override
  String get opsPlanUnlockSummaryHexKey =>
      '使用您提供的十六进制密钥在 TrueNAS 内存中加载加密密钥并重新挂载目录。密钥不会落盘保存。';

  @override
  String get opsPlanLockDatasetWarning =>
      '请先确认没有容器或设备正在读写此目录，锁定后需重新输入口令/密钥才可访问。';

  @override
  String opsPlanStartServiceTitle(Object p0) {
    return '启动系统服务「$p0」';
  }

  @override
  String opsPlanStopServiceTitle(Object p0) {
    return '停止系统服务「$p0」';
  }

  @override
  String get sharePlanProtectedDatasetAclWarning =>
      '底层数据集受复杂 ACL 保护：本次仅更新 SMB 共享层参数，严禁且不会修改底层文件系统 ACL。';

  @override
  String get sharePlanGuestOkWarning =>
      '注意：开启匿名访客访问（guestok）会允许局域网免密读写，建议仅用于只读公共目录。';

  @override
  String get sharePlanUpdateUserSummaryWithSsh =>
      '更新账号资料、邮箱、SSH 公钥、Shell、SMB 开关及所属用户组。（保存 SSH 公钥后可直接满足 SSH 免密登录与防锁死要求）';

  @override
  String get sharePlanUpdateUserSummaryBasic =>
      '更新账号资料、邮箱、SSH 公钥、Shell、SMB 开关及所属用户组。';

  @override
  String vmPlanActionStartTitle(Object p0) {
    return '启动虚拟机「$p0」';
  }

  @override
  String vmPlanActionStopTitle(Object p0) {
    return '优雅关机 (ACPI)「$p0」';
  }

  @override
  String vmPlanActionRestartTitle(Object p0) {
    return '重启虚拟机「$p0」';
  }

  @override
  String vmPlanActionPoweroffTitle(Object p0) {
    return '强行断电 (Power Off)「$p0」';
  }

  @override
  String vmPlanActionGenericTitle(Object p0, Object p1) {
    return '$p0「$p1」';
  }

  @override
  String vmPlanActionStartStep(Object p0) {
    return '启动虚拟机 #$p0';
  }

  @override
  String vmPlanActionStopStep(Object p0) {
    return '优雅关机 (ACPI) #$p0';
  }

  @override
  String vmPlanActionRestartStep(Object p0) {
    return '重启虚拟机 #$p0';
  }

  @override
  String vmPlanActionPoweroffStep(Object p0) {
    return '强行断电 (Power Off) #$p0';
  }

  @override
  String vmPlanActionGenericStep(Object p0, Object p1) {
    return '$p0 #$p1';
  }

  @override
  String vmPlanActionStartSummary(Object p0) {
    return '向虚拟机「$p0」发送启动虚拟机指令。';
  }

  @override
  String vmPlanActionStopSummary(Object p0) {
    return '向虚拟机「$p0」发送优雅关机 (ACPI) 指令。';
  }

  @override
  String vmPlanActionRestartSummary(Object p0) {
    return '向虚拟机「$p0」发送重启虚拟机指令。';
  }

  @override
  String get vmPlanUpdateSummary => '更新虚拟机 CPU、内存、引导模式与开机自启设置（部分硬件更改需重启生效）。';

  @override
  String vmPlanCreateSummaryWithDevs(Object p0, Object p1) {
    return '创建 KVM 虚拟机「$p0」并附加 $p1 个虚拟设备。';
  }

  @override
  String vmPlanCreateSummaryNoDevs(Object p0) {
    return '创建 KVM 虚拟机「$p0」。';
  }

  @override
  String get auditCheckUnconfigured => '未配置';

  @override
  String get auditCheckCleared => '已清除';

  @override
  String get auditCheckSshWeakPasswordOnly => '允许 SSH 密码登录';

  @override
  String get auditCheckSshWeakRootOnly => '允许 root 直接 SSH 登录';

  @override
  String get auditCheckSshWeakBoth => '允许 SSH 密码登录；允许 root 直接 SSH 登录';

  @override
  String get opsPlanSshAntiLockoutWarning =>
      '高危防锁死提醒：当前管理员账号尚未配置 SSH 公钥，关闭密码登录后您将无法通过 SSH 登录！';

  @override
  String opsPlanSshSummaryPwdOnFwdOn(Object p0) {
    return '端口 $p0 · 密码登录：允许 · 端口转发：允许';
  }

  @override
  String opsPlanSshSummaryPwdOnFwdOff(Object p0) {
    return '端口 $p0 · 密码登录：允许 · 端口转发：禁用';
  }

  @override
  String opsPlanSshSummaryPwdOffFwdOn(Object p0) {
    return '端口 $p0 · 密码登录：禁用 · 端口转发：允许';
  }

  @override
  String opsPlanSshSummaryPwdOffFwdOff(Object p0) {
    return '端口 $p0 · 密码登录：禁用 · 端口转发：禁用';
  }

  @override
  String opsPlanSelfSignedCertSummaryActivate(Object p0) {
    return '在本地安全生成有效期 $p0 天的 ECDSA P-256 自签名 HTTPS 证书并经官方导入接口写入 TrueNAS，同时切换为当前 WebUI 活动证书（新证书生效后首次连接需在 PoolDeck 中核对一次新 TOFU 指纹）。';
  }

  @override
  String opsPlanSelfSignedCertSummaryImportOnly(Object p0) {
    return '在本地安全生成有效期 $p0 天的 ECDSA P-256 自签名 HTTPS 证书并经官方导入接口写入 TrueNAS。';
  }

  @override
  String auditCheckAppCrashedDetail(Object p0) {
    return '异常崩溃：$p0';
  }

  @override
  String auditCheckAppLatestDetail(Object p0) {
    return '未锁定版本 (:latest)：$p0';
  }

  @override
  String get guardrailReasonSpecialVdev =>
      '包含 ZFS SPECIAL 专用元数据盘（高关键度拓扑，需在原生 TrueNAS 管理）';

  @override
  String get guardrailReasonDedupVdev =>
      '包含 ZFS DEDUP 去重元数据盘（高关键度拓扑，需在原生 TrueNAS 管理）';

  @override
  String guardrailReasonDraidTopology(Object p0) {
    return '使用高阶 dRAID 拓扑（$p0），请前往原生 TrueNAS 界面管理';
  }

  @override
  String guardrailReasonMixedDataVdevs(Object p0) {
    return '包含混合数据阵列类型（$p0），已启用只读保护';
  }

  @override
  String get guardrailReasonBlockZvol => '块存储卷（ZVOL），请在存储或虚拟机设置中管理';

  @override
  String get guardrailReasonSystemInternal =>
      'TrueNAS 系统内部数据集（如 ix-apps / .system），只读保护以防误操作破坏应用引擎';

  @override
  String get guardrailReasonEncryptedLocked => '加密数据集当前处于锁定状态，请先在原生 TrueNAS 解锁';

  @override
  String get guardrailReasonPosixAcl =>
      '使用 POSIX/Linux 权限模式（常用于系统或应用数据），请在原生 TrueNAS 界面管理';

  @override
  String guardrailReasonComplexAceCount(Object p0) {
    return '包含 $p0 条自定义 ACL 规则（超出简化权限矩阵），已锁定防误覆盖';
  }

  @override
  String get guardrailReasonDenyAce => '包含显式拒绝（DENY）权限规则，已启用只读保护防误删';

  @override
  String get guardrailReasonCustomInheritance => '包含自定义 NFSv4 权限继承标记，已启用只读保护';

  @override
  String guardrailReasonExternalDirIdentity(Object p0) {
    return '引用外部 AD/LDAP 域账号（$p0），请在原生 TrueNAS 管理';
  }

  @override
  String guardrailReasonDirServiceUid(Object p0) {
    return '引用域目录服务 UID/GID（$p0），已锁定防误覆盖';
  }

  @override
  String get guardrailReasonExternalServiceGroupApps =>
      '包含自定义/应用服务组权限（apps （GID 568）），已锁定防误破坏应用或共享';

  @override
  String guardrailReasonExternalServiceGroupGid(Object p0) {
    return '包含自定义/应用服务组权限（GID $p0），已锁定防误破坏应用或共享';
  }

  @override
  String get guardrailReasonExternalServiceUserApps =>
      '包含服务或非家庭成员账号权限（apps （UID 568）），已锁定防误破坏应用';

  @override
  String guardrailReasonExternalServiceUserUid(Object p0) {
    return '包含服务或非家庭成员账号权限（UID $p0），已锁定防误破坏应用';
  }

  @override
  String get guardrailReasonInvalidMntPath =>
      '宿主机挂载路径必须位于 /mnt/<存储池>/... 下且不得包含 .. 路径穿越。';

  @override
  String get authErrInvalidCredentials => '账号或密码不正确，请检查管理员用户名与密码后重试。';

  @override
  String get authErrApiKeyRejected => 'API Key 认证被 TrueNAS 拒绝，请确认密钥未吊销且复制完整。';

  @override
  String authErrUnsupportedVersion(Object p0) {
    return '当前 TrueNAS 版本（$p0）未提供兼容的 /api/current 接口，建议升级至 TrueNAS 25.10 及以上版本。';
  }

  @override
  String get authErrUnsupportedNoEndpoint =>
      '未检测到 TrueNAS 标准接口（/api/current），请确认地址正确或升级至 TrueNAS 25.10 及以上版本。';

  @override
  String get authErrPermissionDenied => '当前账号权限不足，操作被 TrueNAS 拒绝。';

  @override
  String get authErrConnectionRefused =>
      '无法连接到 TrueNAS（端口拒绝连接），请确认 IP、端口及是否开启 HTTPS。';

  @override
  String get authErrNetworkTimeout => '连接 TrueNAS 超时，请检查设备是否在同一局域网或远程通道是否已连通。';

  @override
  String get authErrHostLookupFailed => '无法解析主机名，请改用 NAS 的局域网 IP 地址或检查 DNS 设置。';

  @override
  String get authErrTlsHandshakeFailed =>
      'TLS 加密握手失败：如果该端口未开启 HTTPS，请尝试关闭「使用加密连接 (HTTPS / WSS)」。';

  @override
  String get authErrNoSavedApiKey => '该服务器未保存持久密钥（例如只读巡检密码会话），请在下方重新输入密码连接。';

  @override
  String get authErrUnknownFallback => '连接失败，请检查网络或凭据后重试。';

  @override
  String get valErrPoolNameEmpty => '存储池名称不能为空。';

  @override
  String get valErrPoolNameInvalid =>
      '存储池名称须以英文字母开头，仅支持英文字母、数字、下划线（_）、短横线（-）或点号（.）（暂不支持中文）。';

  @override
  String get valErrPoolDisksInsufficient => '当前保护模式需要选择更多硬盘。';

  @override
  String valErrPoolDisksInsufficientDetail(Object p0) {
    return '当前保护模式需要选择更多硬盘（$p0）。';
  }

  @override
  String get valErrSpaceNameEmpty => '共享空间名称不能为空。';

  @override
  String get valErrSpaceNameInvalid =>
      '共享空间名称仅支持英文字母、数字、空格、短横线（-）、下划线（_）或点号（.），且需以字母或数字开头（暂不支持中文）。';

  @override
  String valErrSpaceNameDuplicate(Object p0) {
    return '名为「$p0」的共享空间已存在，请换一个名称。';
  }

  @override
  String get valErrAppNameEmpty => '应用实例名称不能为空。';

  @override
  String get valErrAppNameInvalid =>
      '应用名称只能包含小写英文字母、数字和短横线（-），且必须以小写字母开头（暂不支持中文）。';

  @override
  String get valErrHostPortInvalid => '宿主机端口必须在 1024 到 65535 之间。';

  @override
  String valErrHostPortInUse(Object p0) {
    return '端口 $p0 已被其他 TrueNAS 应用占用，请更换端口。';
  }

  @override
  String get valErrMountPathInvalid => '存储路径必须位于 TrueNAS 有效挂载点 /mnt/ 目录下。';

  @override
  String get valErrTailscaleKeyInvalid =>
      '请粘贴有效的 Tailscale Auth Key（以 tskey-auth- 开头）。';

  @override
  String get valErrZerotierIdInvalid => '请输入 16 位十六进制 ZeroTier Network ID。';

  @override
  String get valErrUsernameInvalid =>
      '登录用户名仅支持小写英文字母、数字、下划线（_）或短横线（-）（真实姓名可填中文）。';

  @override
  String get valErrPasswordTooShort => '密码长度至少需要 8 位。';

  @override
  String get valErrPasswordMismatch => '两次输入的密码不一致。';

  @override
  String get valErrInvalidUrl => '网址必须以 http:// 或 https:// 开头。';

  @override
  String get poolTopoDefault => 'ZFS 存储池';

  @override
  String poolTopoMultiMirror(Object p0) {
    return '多盘全镜像（$p0 盘）';
  }

  @override
  String poolTopoDualMirror(Object p0) {
    return '双盘互备（$p0 盘）';
  }

  @override
  String poolTopoRaidz1(Object p0) {
    return '单盘容错保护（$p0 盘）';
  }

  @override
  String poolTopoRaidz2(Object p0) {
    return '双盘容错保护（$p0 盘）';
  }

  @override
  String poolTopoRaidz3(Object p0) {
    return '三盘容错保护（$p0 盘）';
  }

  @override
  String poolTopoStripe(Object p0) {
    return '无冗余直连（$p0 盘）';
  }

  @override
  String poolTopoMixed(Object p0) {
    return '混合存储阵列（$p0 盘）';
  }

  @override
  String poolTopoExtraSpecial(Object p0) {
    return '+ $p0 块元数据盘（关键）';
  }

  @override
  String poolTopoExtraDedup(Object p0) {
    return '+ $p0 块去重盘（关键）';
  }

  @override
  String poolTopoExtraCache(Object p0) {
    return '+ $p0 块读缓存盘 (L2ARC)';
  }

  @override
  String poolTopoExtraLog(Object p0) {
    return '+ $p0 块写日志盘 (SLOG)';
  }

  @override
  String poolTopoExtraSpare(Object p0) {
    return '+ $p0 块热备盘';
  }

  @override
  String get smartModeShortTitle => '短检 (Short)';

  @override
  String get smartModeLongTitle => '长检 (Long)';

  @override
  String get smartModeConveyanceTitle => '运输检测 (Conveyance)';

  @override
  String get smartModeShortBadge => '短检 SHORT';

  @override
  String get smartModeLongBadge => '长检 LONG';

  @override
  String get smartModeConveyanceBadge => '运输 CONVEYANCE';

  @override
  String get smartModeShortDesc => '耗时约 2~5 分钟，快速检测电路、磁头与关键扇区，推荐每周自动执行。';

  @override
  String get smartModeLongDesc => '耗时数小时，逐扇区全盘深度扫描潜伏坏道，推荐每月执行（建议错开 Scrub 日期）。';

  @override
  String get smartModeConveyanceDesc =>
      '耗时约 5~15 分钟，专用于新购或快递到手的 ATA/SATA 机械硬盘开箱验盘（自动跳过 NVMe/USB）。';

  @override
  String get smartScopeAllDisks => '全部兼容硬盘（排除 USB）';

  @override
  String get smartScopeAllHddOnly => '仅机械硬盘 (HDD，自动跳过 SSD/NVMe)';

  @override
  String get smartScopeSelectedSerials => '按序列号精准指定盘位（无视盘符漂移）';

  @override
  String get smartTargetAllShort => '全部兼容盘';

  @override
  String get smartTargetHddShort => '仅机械硬盘 (HDD)';

  @override
  String get smartTargetSelectedEmpty => '指定盘位';

  @override
  String smartTargetSelectedCount(Object p0, Object p1) {
    return '$p0 块盘 ($p1)';
  }

  @override
  String get diskHealthBadgeFaulted => '盘位故障';

  @override
  String get diskHealthBadgeSmartAlert => 'SMART 告警';

  @override
  String get diskHealthBadgeOverheat => '高温过载';

  @override
  String get diskHealthBadgeDriveAlert => '硬件告警';

  @override
  String get diskHealthBadgeIoErrors => '校验异常';

  @override
  String get diskHealthBadgeAlert => '系统关注';

  @override
  String get diskHealthBadgeWarm => '温度偏高';

  @override
  String get diskHealthBadgeHealthy => '原生健康';

  @override
  String get diskHealthHeadlineCritical => '检测到严重磁盘异常（建议尽快核查并备份）';

  @override
  String get diskHealthHeadlineAttention => '存在需关注的硬盘遥测信号';

  @override
  String get diskHealthHeadlineHealthy => '原生健康遥测正常（无 ZFS 错误、过温或 SMART 系统告警）';

  @override
  String get composeRiskPrivilegedTitle => '高危：容器开启特权模式 (privileged)';

  @override
  String get composeRiskCapsTitle => '高危：容器请求危险内核权限 (cap_add)';

  @override
  String get composeRiskHostNsTitle => '高危：共享宿主机命名空间 (pid/ipc/uts: host)';

  @override
  String get composeRiskSecOptTitle =>
      '高危：关闭内核安全隔离 (seccomp/apparmor/systempaths: unconfined)';

  @override
  String get composeRiskDevicesTitle => '高危：直接透传宿主机敏感设备 (devices)';

  @override
  String get composeRiskDockerSockTitle => '高危：挂载宿主机 Docker 套接字';

  @override
  String get composeRiskHostMountTitle => '高危：挂载宿主机敏感系统目录';

  @override
  String get composeRiskHostNetTitle => '提示：使用宿主机网络 (network_mode: host)';

  @override
  String get composeRiskLatestTagTitle => '提示：镜像使用浮动标签 (:latest)';

  @override
  String get composeRiskRootUserTitle => '提示：容器以 root (UID 0) 运行';

  @override
  String get composeRiskWeakPwdTitle => '提示：环境变量包含常见弱默认密码';

  @override
  String get composeRiskReservedPortTitle =>
      '提示：端口为特权端口 (<1024) 或 TrueNAS 保留端口';

  @override
  String composeRiskPrivilegedDesc(Object p0) {
    return '服务「$p0」请求特权容器权限，等同于近乎完整的宿主机内核权限，仅对完全信任的工具勾选确认。';
  }

  @override
  String composeRiskCapsDesc(Object p0, Object p1) {
    return '服务「$p0」申请了高危 Linux 内核能力$p1，可能实现容器逃逸或绕过宿主机文件权限。';
  }

  @override
  String composeRiskHostNsDesc(Object p0, Object p1) {
    return '服务「$p0」共享宿主机命名空间$p1，容器进程可直接窥探或干预宿主机进程与共享内存。';
  }

  @override
  String composeRiskSecOptDesc(Object p0, Object p1) {
    return '服务「$p0」禁用了安全隔离策略$p1，显著放大内核漏洞利用与容器逃逸风险。';
  }

  @override
  String composeRiskDevicesDesc(Object p0, Object p1) {
    return '服务「$p0」直接透传了宿主机底层硬件/磁盘设备$p1，可能绕过 ZFS 直接读写物理介质或内存。';
  }

  @override
  String composeRiskDockerSockDesc(Object p0) {
    return '服务「$p0」挂载了 /var/run/docker.sock，容器内进程可接管全部 Docker 容器与宿主机，请确认来源可信。';
  }

  @override
  String composeRiskHostMountDesc(Object p0, Object p1) {
    return '服务「$p0」挂载了宿主机系统路径$p1，可能意外读取或篡改 TrueNAS 系统文件。';
  }

  @override
  String composeRiskHostNetDesc(Object p0) {
    return '服务「$p0」共享 NAS 宿主机网络栈，直接监听宿主机端口。';
  }

  @override
  String composeRiskLatestTagDesc(Object p0, Object p1) {
    return '服务「$p0」使用未锁定版本的镜像$p1，重新拉取时可能发生跨版本行为变化。';
  }

  @override
  String composeRiskRootUserDesc(Object p0, Object p1) {
    return '服务「$p0」显式声明以 root 身份运行$p1，若挂载共享空间建议改用 TrueNAS apps (568:568)。';
  }

  @override
  String composeRiskWeakPwdDesc(Object p0, Object p1) {
    return '服务「$p0」的环境变量$p1 使用了常见弱默认密码，部署后请立即修改。';
  }

  @override
  String composeRiskReservedPortDesc(Object p0, Object p1) {
    return '服务「$p0」映射了低位特权端口 (<1024) 或 TrueNAS 系统保留端口$p1（可能与 WebUI / SSH / SMB 冲突或受限），已为你自动建议高位避让端口。';
  }

  @override
  String get curatedBestForImmich =>
      '最像手机原生相册与 Google Photos，底层走 TrueNAS 官方目录，省心享受官方升级与回滚';

  @override
  String get curatedBestForJellyfin =>
      '开源核显硬解家庭影院，基于 TrueNAS 官方目录，适配 Infuse 与智能电视';

  @override
  String get curatedBestForQbittorrent =>
      '干净省心的 BT/PT 下载引擎，直挂共享空间，底层走 TrueNAS 官方目录';

  @override
  String get curatedBestForTailscale => '开箱省心、手机端体验顺滑（点对点直连）';

  @override
  String get curatedBestForZerotier => '支持自建 Moon 加速节点与虚拟二层局域网，适合复杂网络';

  @override
  String get curatedBestForSyncthing => '零云费好友异地互助容灾：端到端内容加密 + 文件名混淆，对方完全看不见';

  @override
  String get curatedBestForFilebrowser => '超轻量网页文件管理与临时分享，不占内存开箱即用';

  @override
  String get curatedBestForOpenlist =>
      '多网盘聚合与 WebDAV 挂载（中文高频刚需），将本地 NAS 与云盘统一呈现';

  @override
  String get mailPresetQqLabel => 'QQ 邮箱';

  @override
  String get mailPresetQqHint =>
      '请填写 QQ 邮箱「设置 → 账号 → POP3/SMTP」生成的 16 位授权码（非 QQ 登录密码）。';

  @override
  String get mailPreset163Label => '网易 163 邮箱';

  @override
  String get mailPreset163Hint => '请填写网易邮箱开启 SMTP 服务后生成的客户端授权码。';

  @override
  String get mailPresetGmailLabel => 'Gmail（应用专用密码）';

  @override
  String get mailPresetGmailHint => '请使用 Google 账号安全中心生成的 16 位「应用专用密码」。';

  @override
  String get mailPresetOutlookLabel => 'Outlook / Office 365';

  @override
  String get mailPresetOutlookHint => '使用 587 端口 STARTTLS 加密与 SMTP 认证。';

  @override
  String get mailPresetCustomLabel => '自定义 SMTP 服务器';

  @override
  String get mailPresetCustomHint =>
      '手动填写发信服务器域名、端口与加密方式（推荐 SSL/465 或 TLS/587）。';

  @override
  String cronSummaryHourly(Object p0) {
    return '每小时 (:$p0)';
  }

  @override
  String cronSummaryDaily(Object p0, Object p1) {
    return '每天 $p0:$p1';
  }

  @override
  String cronSummaryWeekly(Object p0, Object p1, Object p2) {
    return '每周($p0) $p1:$p2';
  }

  @override
  String cronSummaryMonthly(Object p0, Object p1, Object p2) {
    return '每月 $p0 日 $p1:$p2';
  }

  @override
  String get scrutinyAttrReallocated => 'SMART 05 重映射扇区';

  @override
  String get scrutinyAttrSpinRetry => 'SMART 0A 主轴重试次数';

  @override
  String get scrutinyAttrEndToEnd => 'SMART B8 端到端校验错误';

  @override
  String get scrutinyAttrUncorrectable => 'SMART BB 不可纠错扇区';

  @override
  String get scrutinyAttrCmdTimeout => 'SMART BC 指令超时';

  @override
  String get scrutinyAttrReallocEvent => 'SMART C4 重映射事件数';

  @override
  String get scrutinyAttrPending => 'SMART C5 待映射扇区';

  @override
  String get scrutinyAttrOfflineUnc => 'SMART C6 脱机不可纠错';

  @override
  String get scrutinyAttrUdmaCrc => 'SMART C7 线缆/背板 CRC 错误 (199)';

  @override
  String get scrutinyAttrNvmeSpare => 'NVMe 可用冗余块';

  @override
  String get scrutinyAttrNvmeUsed => 'NVMe 已用寿命';

  @override
  String get scrutinyAttrNvmeMediaErr => 'NVMe 介质错误';

  @override
  String get scrutinyAttrNvmeCritWarn => 'NVMe 严重警告位';

  @override
  String scrutinyAttrGeneric(Object p0) {
    return 'SMART 属性 $p0';
  }

  @override
  String scrutinyPowerOnYears(Object p0, Object p1) {
    return '${p0}h（约 $p1 年）';
  }

  @override
  String scrutinyPowerOnDays(Object p0, Object p1) {
    return '${p0}h（$p1 天）';
  }

  @override
  String get extStoreCasaOsDesc =>
      'CasaOS 官方社区应用库（约 180 款常见家用应用，轻量发行版 ZIP 约 1.5 MB）。';

  @override
  String get extStoreLinuxServerDesc =>
      '240+ 款 LinuxServer.io 精选镜像应用库（持续维护，约 2.9 MB）。';

  @override
  String get extStoreBigBearDesc =>
      '高人气中英双语社区应用库（约 150 款应用，轻量发行版 ZIP 仅 0.2 MB）。';

  @override
  String get extStoreWisdomSkyDesc =>
      'WisdomSky 维护的精选自托管第三方应用库（约 60 款应用，约 1.3 MB）。';

  @override
  String get carePackTzTitle => '时区校时与 HTTPS 强制加密';

  @override
  String carePackTzDone(Object p0) {
    return '已配置时区 $p0、NTP 校时与强制 HTTPS 跳转';
  }

  @override
  String carePackTzPending(Object p0, Object p1) {
    return '自动同步时区（$p0）、校时服务器（$p1）并开启管理端强制 HTTPS 加密';
  }

  @override
  String get carePackScrubTitle => '存储池月度数据健康校验';

  @override
  String get carePackScrubDone => '全部存储池均已开启定期自动校验';

  @override
  String carePackScrubPending(Object p0) {
    return '为 $p0 开启每月 1 日凌晨自动静默校验，防静默数据损坏';
  }

  @override
  String get carePackTrimTitle => '全固态存储池自动性能优化（Auto-TRIM）';

  @override
  String get carePackTrimDone => '全固态存储池已就绪（或当前为机械盘池无需开启）';

  @override
  String carePackTrimPending(Object p0) {
    return '为全固态池 $p0 开启 Auto-TRIM 延长闪存寿命';
  }

  @override
  String get carePackSmartTitle => '硬盘定期体检（每周快检 + 每月深检）';

  @override
  String carePackSmartDone(Object p0) {
    return '已配置 $p0 项定时硬盘体检计划';
  }

  @override
  String get carePackSmartPending =>
      '通过官方定时任务与 smartctl 按序列号每周日快检、每月 15 日错峰深检，提前发现坏道';

  @override
  String ucPlanWipeTitle(Object p0) {
    return '快速擦除空闲硬盘 $p0';
  }

  @override
  String ucPlanWipeSummary(Object p0) {
    return '快速清除空闲硬盘「$p0」上残留的旧分区表与旧 ZFS 签名，使其可被安全加入存储池。';
  }

  @override
  String ucPlanWipeStep(Object p0) {
    return '快速擦除硬盘 $p0（QUICK 模式）';
  }

  @override
  String ucPlanWipeWarn(Object p0) {
    return '高危操作：快速擦除会破坏硬盘 $p0 上的分区表与文件系统签名，盘内原有数据将无法访问！';
  }

  @override
  String ucPlanCreatePoolTitle(Object p0) {
    return '创建存储池「$p0」';
  }

  @override
  String ucPlanCreatePoolSummary(Object p0, Object p1, Object p2) {
    return '格式化 $p0 块硬盘并按 $p1 模式上线存储池「$p2」。';
  }

  @override
  String ucPlanCreatePoolStep(Object p0, Object p1, Object p2) {
    return '在硬盘 $p2 上创建 $p0 存储池「$p1」';
  }

  @override
  String get ucPlanCreatePoolWarnErase => '警告：创建存储池会彻底清空所选硬盘上的全部现有数据，操作不可撤销！';

  @override
  String get ucPlanCreatePoolWarnStripe =>
      '极高风险：无冗余直连（STRIPE）模式没有任何容错保护，任意一块硬盘损坏都会导致整个池数据全丢！';

  @override
  String get ucPlanCreatePoolWarnMixedSize =>
      '混容量提示：阵列按最小盘容量对齐，超出部分的硬盘空间将无法用于该阵列。';

  @override
  String get ucPlanCreatePoolWarnNwayMirror =>
      '多盘镜像提示：3 块及以上硬盘组 Mirror 时所有盘存同一份副本，总可用容量仅等于 1 块盘。';

  @override
  String ucPlanCreateSpaceTitle(Object p0) {
    return '创建共享空间「$p0」';
  }

  @override
  String get ucPlanCreateSpaceSummarySnaps =>
      '一步完成：创建隔离数据集、配置家庭成员权限、发布共享文件夹、启动文件共享服务，并开启每日自动时光机快照。';

  @override
  String get ucPlanCreateSpaceSummaryBasic =>
      '一步完成：创建隔离数据集、配置家庭成员权限、发布共享文件夹并启动文件共享服务。';

  @override
  String ucPlanCreateSpaceStepDataset(Object p0) {
    return '创建受保护的 ZFS 数据集「$p0」';
  }

  @override
  String get ucPlanCreateSpaceStepAcl => '写入家庭成员文件权限矩阵（NFSv4 ACL）';

  @override
  String ucPlanCreateSpaceStepSmb(Object p0) {
    return '发布 SMB 网络共享文件夹「$p0」';
  }

  @override
  String get ucPlanCreateSpaceStepSmbSvc =>
      '确保 Windows / Mac / 手机文件共享服务（SMB）已启动';

  @override
  String ucPlanCreateSpaceStepSnaps(Object p0) {
    return '开启每日自动时光机快照（保留 $p0 天）';
  }

  @override
  String ucPlanUpdatePermTitle(Object p0) {
    return '更新共享空间「$p0」的家人权限';
  }

  @override
  String get ucPlanUpdatePermSummary =>
      '递归更新家庭成员对该空间的读写/只读/隐藏权限（使用 TrueNAS 原生 NFSv4 ACL，无损保留既有系统与应用权限）。';

  @override
  String ucPlanUpdatePermSummaryDiff(Object p0) {
    return '权限变更明细：$p0';
  }

  @override
  String ucPlanUpdatePermStep(Object p0) {
    return '递归更新家庭成员权限矩阵至 $p0';
  }

  @override
  String ucPlanResetPwdTitle(Object p0) {
    return '重置家庭成员「$p0」的密码';
  }

  @override
  String ucPlanResetPwdSummary(Object p0) {
    return '同步更新家庭成员「$p0」的本地与 SMB 文件共享登录密码。';
  }

  @override
  String ucPlanResetPwdStep(Object p0) {
    return '更新家庭成员「$p0」的本地与 SMB 密码';
  }

  @override
  String ucPlanDeleteMemberTitle(Object p0) {
    return '删除家庭成员「$p0」';
  }

  @override
  String ucPlanDeleteMemberSummary(Object p0) {
    return '从 TrueNAS 永久删除家庭成员账号「$p0」。该成员之前存放在共享空间里的文件不会被删除。';
  }

  @override
  String ucPlanDeleteMemberStep(Object p0, Object p1) {
    return '删除本地家庭成员账号「$p0」(UID $p1)';
  }

  @override
  String get ucPlanDeleteMemberWarn => '提示：仅删除该登录账号，不会删除共享空间中已保存的文件。';

  @override
  String ucPlanDeleteSpaceTitle(Object p0) {
    return '永久删除共享空间「$p0」';
  }

  @override
  String ucPlanDeleteSpaceSummary(Object p0) {
    return '取消发布 SMB 共享并永久销毁托管共享空间数据集「$p0」及其内部的全部文件与子快照！';
  }

  @override
  String ucPlanDeleteSpaceStepSnap(Object p0) {
    return '清理关联的定时快照计划「$p0」';
  }

  @override
  String ucPlanDeleteSpaceStepSmb(Object p0) {
    return '取消发布 SMB 共享「$p0」';
  }

  @override
  String ucPlanDeleteSpaceStepDs(Object p0) {
    return '永久删除 ZFS 数据集「$p0」';
  }

  @override
  String ucPlanDeleteSpaceWarn(Object p0) {
    return '极高风险：此操作将永久删除共享空间「$p0」内的全部文件与子快照，无法恢复！';
  }

  @override
  String ucPlanInitDockerTitle(Object p0) {
    return '在存储池「$p0」上初始化应用引擎 (Docker)';
  }

  @override
  String get ucPlanInitDockerSummary =>
      '在选定存储池上初始化 TrueNAS 官方 Docker 应用引擎（创建 ix-apps 系统数据集）。';

  @override
  String ucPlanInitDockerStep(Object p0) {
    return '配置 TrueNAS Docker 应用存储池「$p0」';
  }

  @override
  String ucPlanInstallOfficialTitle(Object p0, Object p1) {
    return '安装 TrueNAS 官方应用 $p0（名称：$p1）';
  }

  @override
  String ucPlanInstallOfficialSummary(Object p0) {
    return '直接从 TrueNAS 官方应用商店安装「$p0」，后续可直接享有官方一键升级、版本回滚与数据库迁移维护。';
  }

  @override
  String ucPlanInstallOfficialStep(Object p0, Object p1) {
    return '安装 TrueNAS 官方应用 $p0，实例名「$p1」';
  }

  @override
  String ucPlanGrantAppAclStep(Object p0) {
    return '为应用服务账号（apps UID 568）无损追加目录访问权限：$p0';
  }

  @override
  String ucPlanRollbackAppTitle(Object p0, Object p1) {
    return '回滚官方应用「$p0」至版本 $p1';
  }

  @override
  String ucPlanRollbackAppSummary(Object p0, Object p1) {
    return '将官方应用「$p0」回滚至历史目录版本 $p1。';
  }

  @override
  String ucPlanRollbackAppStep(Object p0, Object p1) {
    return '回滚官方应用「$p0」至版本 $p1';
  }

  @override
  String get ucPlanRollbackAppWarn => '注意：勾选回滚应用快照时，该版本之后在应用内部修改的设置可能会被还原。';

  @override
  String ucPlanConvertCustomTitle(Object p0) {
    return '将官方应用「$p0」转为自定义 Compose';
  }

  @override
  String ucPlanConvertCustomSummary(Object p0) {
    return '将 TrueNAS 官方应用「$p0」转为可自由编辑的自定义 Docker Compose 应用，之后可随意修改 YAML 与镜像版本。';
  }

  @override
  String ucPlanConvertCustomStep(Object p0) {
    return '将应用「$p0」转为自定义 Compose';
  }

  @override
  String get ucPlanConvertCustomWarn =>
      '不可逆提示：转为自定义 Compose 后无法退回官方应用商店管理，后续将不再支持官方目录的一键升级与版本回滚。';

  @override
  String ucPlanPullImagesTitle(Object p0) {
    return '拉取最新镜像并重部署「$p0」';
  }

  @override
  String ucPlanPullImagesSummary(Object p0) {
    return '拉取最新容器镜像并重新部署「$p0」，你在存储池中的挂载数据保持不变。';
  }

  @override
  String ucPlanPullImagesStep(Object p0) {
    return '拉取最新容器镜像并重新部署「$p0」';
  }

  @override
  String ucPlanDeployComposeTitle(Object p0) {
    return '部署自定义 Compose「$p0」';
  }

  @override
  String get ucPlanDeployComposeSummary =>
      '通过 TrueNAS 官方接口部署已完成路径/端口适配的自定义 Docker Compose 应用。';

  @override
  String ucPlanDeployComposeStep(Object p0) {
    return '部署已适配的自定义 Compose 应用「$p0」';
  }

  @override
  String ucPlanUpdateComposeTitle(Object p0) {
    return '更新自定义 Compose：$p0';
  }

  @override
  String ucPlanUpdateComposeSummary(Object p0) {
    return '通过 TrueNAS 官方接口向「$p0」应用修改后的 Docker Compose 配置并重新部署。';
  }

  @override
  String ucPlanUpdateComposeStep(Object p0) {
    return '更新 Docker Compose 配置并重新部署「$p0」';
  }

  @override
  String ucPlanInstallCuratedTitle(Object p0, Object p1) {
    return '安装 $p0（应用名：$p1）';
  }

  @override
  String get ucPlanInstallCuratedSummary =>
      '通过 TrueNAS 官方接口部署经 PoolDeck 安全审计且锁定版本号的自定义 Docker Compose 应用，无任何第三方商店依赖。';

  @override
  String ucPlanInstallCuratedStep(Object p0) {
    return '部署经审计的 Custom Compose 应用「$p0」';
  }

  @override
  String ucPlanStartAppTitle(Object p0) {
    return '启动应用「$p0」';
  }

  @override
  String ucPlanStopAppTitle(Object p0) {
    return '停止应用「$p0」';
  }

  @override
  String ucPlanStartAppSummary(Object p0) {
    return '启动应用「$p0」的 Docker 容器服务。';
  }

  @override
  String ucPlanStopAppSummary(Object p0) {
    return '停止应用「$p0」的 Docker 容器服务（不会删除数据文件）。';
  }

  @override
  String ucPlanStartAppStep(Object p0) {
    return '启动应用「$p0」';
  }

  @override
  String ucPlanStopAppStep(Object p0) {
    return '停止应用「$p0」';
  }

  @override
  String ucPlanRestartAppTitle(Object p0) {
    return '重启应用「$p0」';
  }

  @override
  String ucPlanRestartAppSummary(Object p0) {
    return '重启并重新拉起应用「$p0」的容器服务（不会删除个人数据）。';
  }

  @override
  String ucPlanRestartAppStep(Object p0) {
    return '重启应用「$p0」';
  }

  @override
  String ucPlanUpgradeAppTitle(Object p0) {
    return '升级应用「$p0」';
  }

  @override
  String ucPlanUpgradeAppSummary(Object p0) {
    return '按 TrueNAS 官方升级流程将应用「$p0」更新至最新版本。';
  }

  @override
  String ucPlanUpgradeAppStep(Object p0) {
    return '升级应用「$p0」';
  }

  @override
  String ucPlanRemoveAppTitle(Object p0) {
    return '卸载应用「$p0」';
  }

  @override
  String ucPlanRemoveAppSummary(Object p0) {
    return '卸载 Docker 应用「$p0」的容器与编排配置（你在数据存储池里的照片、影视等挂载文件不受影响）。';
  }

  @override
  String ucPlanRemoveAppStep(Object p0) {
    return '卸载应用「$p0」';
  }

  @override
  String ucPlanMountedFolderWarn(Object p0) {
    return '挂载目录：$p0（现有 ZFS 文件安全无损）';
  }

  @override
  String ucPlanAccessPortWarn(Object p0) {
    return '访问端口：$p0';
  }

  @override
  String ucPlanOfflineDriveTitle(Object p0) {
    return '安全离线故障硬盘（$p0）';
  }

  @override
  String ucPlanOfflineDriveSummary(Object p0) {
    return '在物理拔出坏盘前，先在 ZFS 中安全离线故障硬盘「$p0」，确保数据完整与机箱热插拔安全。';
  }

  @override
  String ucPlanOfflineDriveStep(Object p0, Object p1) {
    return '在存储池「$p1」中安全离线故障硬盘 $p0';
  }

  @override
  String ucPlanReplaceDriveTitle(Object p0, Object p1, Object p2) {
    return '用新盘 $p1 替换故障盘 $p0（存储池：$p2）';
  }

  @override
  String ucPlanReplaceDriveSummary(Object p0) {
    return '格式化新替换硬盘「$p0」并自动启动 ZFS 数据重建（Resilver），恢复存储池完整冗余保护。';
  }

  @override
  String ucPlanReplaceDriveStep(Object p0, Object p1) {
    return '用 $p1 替换故障盘 $p0 并启动 ZFS 数据重建';
  }

  @override
  String ucPlanReplaceDriveWarn(Object p0) {
    return '注意：新替换硬盘「$p0」将被格式化并清空原有数据，随后开始重建数据。';
  }

  @override
  String ucPlanDeleteSnapTitle(Object p0) {
    return '永久删除历史快照「$p0」';
  }

  @override
  String ucPlanDeleteSnapSummary(Object p0) {
    return '永久删除历史快照「$p0」（当前最新文件不受影响，该时间点副本将无法恢复）。';
  }

  @override
  String ucPlanDeleteSnapStep(Object p0) {
    return '永久删除 ZFS 快照「$p0」';
  }

  @override
  String get ucPlanDeleteSnapWarn =>
      '高危操作：删除该历史快照后，该时间点的备份副本将被永久移除且无法撤销（不影响当前最新文件）。';

  @override
  String ucPlanTakeSnapTitle(Object p0) {
    return '立即创建时光机快照（$p0）';
  }

  @override
  String ucPlanTakeSnapSummary(Object p0) {
    return '立即定格「$p0」当前时刻的零拷贝安全快照，瞬时完成，文件变动前几乎不占额外空间。';
  }

  @override
  String ucPlanTakeSnapStep(Object p0) {
    return '创建即时 ZFS 快照「$p0」';
  }

  @override
  String ucPlanTimeMachinePolicyTitle(Object p0) {
    return '更新时光机自动保护策略（$p0）';
  }

  @override
  String ucPlanTimeMachineOffSummary(Object p0) {
    return '关闭「$p0」的自动定时快照（已保存的历史快照不会被删除）。';
  }

  @override
  String ucPlanTimeMachineOnSummary(Object p0) {
    return '为「$p0」配置 TrueNAS 原生定时 ZFS 快照计划，后续误删或覆盖文件时可随时一键找回。';
  }

  @override
  String ucPlanTimeMachineOffStep(Object p0) {
    return '移除「$p0」的自动定时快照计划';
  }

  @override
  String ucPlanTimeMachineOnStep(Object p0) {
    return '配置「$p0」的自动 ZFS 快照计划';
  }

  @override
  String ucPlanSafeCloneTitle(Object p0) {
    return '安全克隆恢复历史快照（$p0）';
  }

  @override
  String ucPlanSafeCloneSummary(Object p0) {
    return '推荐方案（零破坏）：将历史快照「$p0」挂载为独立的临时恢复目录，方便你检查并拷回所需文件，不会覆盖当前任何数据。';
  }

  @override
  String ucPlanSafeCloneStep(Object p0, Object p1) {
    return '克隆历史快照「$p0」至临时目录「$p1」';
  }

  @override
  String ucPlanRollbackSnapTitle(Object p0) {
    return '高危原地回滚到快照「$p0」';
  }

  @override
  String ucPlanRollbackSnapSummary(Object p0) {
    return '将整个共享空间强制倒带回快照「$p0」时刻，此快照之后产生的所有改动将被永久丢弃！';
  }

  @override
  String ucPlanRollbackSnapStep(Object p0, Object p1) {
    return '原地回滚数据集「$p0」至 $p1';
  }

  @override
  String get ucPlanRollbackSnapWarn =>
      '极高风险：原地回滚会永久销毁该快照之后的所有新增与修改文件，且无法撤销！建议优先使用“安全克隆恢复”。';

  @override
  String get ucPlanRollbackSnapNewerWarn =>
      '在此快照之后创建的较新快照可能会阻止回滚，必要时需先删除较新快照后再执行。';

  @override
  String ucPlanSyncthingPairTitle(Object p0) {
    return '配对异地加密互备 → $p0';
  }

  @override
  String ucPlanSyncthingHostTitle(Object p0) {
    return '为好友 $p0 托管加密盲存库';
  }

  @override
  String ucPlanSyncthingPairSummary(Object p0) {
    return '与好友「$p0」配对端到端加密互备（内容与文件名双重混淆，对方完全无法查看明文）。';
  }

  @override
  String ucPlanSyncthingHostSummary(Object p0) {
    return '为好友「$p0」托管端到端加密的只接收盲存库。';
  }

  @override
  String ucPlanSyncthingAddDeviceStep(Object p0) {
    return '添加 Syncthing 互备节点「$p0」';
  }

  @override
  String ucPlanSyncthingShareFolderStep(Object p0) {
    return '配置加密 Syncthing 同步目录「$p0」';
  }

  @override
  String get ucPlanCarePackTitle => '一键开启推荐系统护航包';

  @override
  String ucPlanCarePackSummary(Object p0) {
    return '将一次性配置 $p0 项低频自动养护策略（配完后静默自动运行，日常无需手动操心）。';
  }

  @override
  String ucPlanCarePackStepTz(Object p0) {
    return '同步系统时区（$p0）并强制管理端 HTTPS 加密';
  }

  @override
  String ucPlanCarePackStepNtp(Object p0) {
    return '添加推荐 NTP 自动校时服务器：$p0';
  }

  @override
  String ucPlanCarePackStepScrub(Object p0) {
    return '为存储池「$p0」开启每月 1 日 02:00 自动数据健康校验';
  }

  @override
  String ucPlanCarePackStepTrim(Object p0) {
    return '为全固态池「$p0」开启自动 TRIM 优化';
  }

  @override
  String get ucPlanCarePackStepSmartShort =>
      '创建每周日 02:00 硬盘快速自检（S.M.A.R.T. Short）';

  @override
  String get ucPlanCarePackStepSmartLong =>
      '创建每月 15 日 03:00 硬盘深度全检（S.M.A.R.T. Long，避开月初校验）';

  @override
  String ucPlanUpdateTitle(Object p0) {
    return '应用 TrueNAS 官方系统升级（$p0）';
  }

  @override
  String get ucPlanUpdateSummary =>
      '直接通过 TrueNAS 官方接口下载并应用系统升级包，PoolDeck 不修改任何系统底层分区。';

  @override
  String get ucPlanUpdateStep => '下载并应用 TrueNAS 官方更新';

  @override
  String get ucPlanUpdateWarn =>
      '提示：仅先下载并暂存官方更新，不会立即重启；若你稍后选择重启切入新系统，正在进行的 SMB 文件传输会短暂中断。';

  @override
  String ucPlanBulkUpgradeTitle(Object p0) {
    return '一键批量升级 $p0 个 TrueNAS 应用';
  }

  @override
  String ucPlanBulkUpgradeSummary(Object p0) {
    return '通过 TrueNAS 27.0+ 官方批量升级接口依次升级 $p0。';
  }

  @override
  String ucPlanBulkUpgradeStep(Object p0, Object p1) {
    return '批量升级 $p0 个应用：$p1';
  }

  @override
  String ucPlanPoolScrubTitle(Object p0) {
    return '立即校验存储池（Scrub：$p0）';
  }

  @override
  String ucPlanPoolScrubSummary(Object p0) {
    return '在存储池「$p0」上启动在线 ZFS 数据校验（Scrub），逐块验证校验和并自动修复静默位翻转。';
  }

  @override
  String ucPlanPoolScrubStep(Object p0) {
    return '启动存储池「$p0」数据完整性校验 (Scrub)';
  }

  @override
  String get ucPlanPoolScrubWarn => '校验在后台安全运行，不会中断共享服务，但期间硬盘读写负载会略有上升。';

  @override
  String ucPlanRebootTitle(Object p0) {
    return '重启 TrueNAS 服务器（$p0）';
  }

  @override
  String ucPlanRebootSummary(Object p0) {
    return '安全停止共享与 Docker 应用、刷新 ZFS 缓存并重启「$p0」。';
  }

  @override
  String get ucPlanRebootStep => '通过官方中间件安全刷盘并重启 TrueNAS';

  @override
  String get ucPlanRebootWarn => '重启期间所有 SMB 共享、应用与活动连接将中断约 1–3 分钟。';

  @override
  String ucPlanShutdownTitle(Object p0) {
    return '关闭 TrueNAS 服务器（$p0）';
  }

  @override
  String ucPlanShutdownSummary(Object p0) {
    return '安全停止所有服务并关闭「$p0」电源。关机后需要物理开机或通过 Wake-on-LAN / IPMI 唤醒。';
  }

  @override
  String get ucPlanShutdownStep => '通过官方中间件安全刷盘并关闭 TrueNAS';

  @override
  String get ucPlanShutdownWarn =>
      '关机后 PoolDeck 无法远程开机，除非你的主板支持 IPMI 或局域网 Wake-on-LAN。';

  @override
  String get wireAppStateRunning => '运行中';

  @override
  String get wireAppStateStopped => '已停止';

  @override
  String get wireAppStateDeploying => '部署中';

  @override
  String get wireAppStateCrashed => '异常退出';

  @override
  String get wireDiskStatusOnline => '在线健康';

  @override
  String get wireDiskStatusDegraded => '降级预警';

  @override
  String get wireDiskStatusFaulted => '故障';

  @override
  String get wireDiskStatusOffline => '已离线';

  @override
  String get wireDiskStatusRemoved => '已拔出';

  @override
  String get wireDiskStatusUnavail => '不可用';

  @override
  String get wireUpsModeMaster => '主控守护';

  @override
  String get wireUpsModeSlave => '从属监听';

  @override
  String get wireUpsModeOk => '正常';

  @override
  String get wireJobStateWaiting => '排队等待中';

  @override
  String get wireJobStateRunning => '正在执行';

  @override
  String get wireJobStateSuccess => '已完成';

  @override
  String get wireJobStateFailed => '执行失败';

  @override
  String get wireJobStateAborted => '已中止';

  @override
  String wireJobDescSpaceReady(Object p0) {
    return '共享空间「$p0」已创建并准备就绪！';
  }

  @override
  String wireJobDescGrantingAcl(Object p0, Object p1) {
    return '正在为应用服务账号（UID $p0）无损追加访问权限：$p1…';
  }

  @override
  String wireJobDescCreatingDataset(Object p0) {
    return '正在创建数据集 $p0';
  }

  @override
  String get wireJobDescApplyingPerms => '正在写入家庭成员权限矩阵…';

  @override
  String wireJobDescPublishingSmb(Object p0) {
    return '正在发布 SMB 共享 $p0';
  }

  @override
  String get wireJobDescEnablingSmb => '正在启动 SMB 文件共享服务…';

  @override
  String get wireJobDescConfigApplied => '配置已应用完成';

  @override
  String get wireJobDescConfiguringSnaps => '正在开启每日防误删时光机快照…';

  @override
  String wireValPoolExists(Object p0) {
    return '名为「$p0」的存储池已存在，请换一个名称。';
  }

  @override
  String wireValMinDrives(Object p0, Object p1) {
    return '$p0 至少需要选择 $p1 块硬盘。';
  }

  @override
  String get wireValSelectAtLeast => '请至少选择足够数量的空闲硬盘以创建存储池。';

  @override
  String get wireValBlockedProtectedAcl =>
      '已拦截：所选路径属于「只读安全保护」数据集（含复杂原生 ACL），禁止自动改权。请改选可写空间，或改用只读挂载。';

  @override
  String get wireValContainerPathAbsolute =>
      '容器内挂载路径必须以 / 开头（例如 /media），且不得包含 \"..\"。';

  @override
  String wireValDuplicateContainerMount(Object p0) {
    return '容器内挂载路径「$p0」重复，请使用不同的容器路径。';
  }

  @override
  String get wireClientHintTailscale =>
      '在手机/电脑安装官方 Tailscale 客户端并登录同一账号，即可随时安全直连家中 NAS。';

  @override
  String get wireClientHintZerotier =>
      '先在 my.zerotier.com 勾选授权此 NAS 设备，再将其 ZeroTier IP 填入 PoolDeck 远程地址。';

  @override
  String get wireClientHintImmich =>
      '下载官方 Immich 手机 App，服务器地址填入 http://<NAS地址>:2283 即可自动备份相册。';

  @override
  String get wireClientHintJellyfin =>
      '在电视或手机安装 Infuse / Swiftfin / Findroid / Jellyfin 客户端，连接 http://<NAS地址>:8096。';

  @override
  String get wireClientHintSyncthing =>
      '可直接在 PoolDeck「好友异地加密互备」中配对，或打开 http://<NAS地址>:8384 管理同步。';

  @override
  String get wireClientHintFilebrowser =>
      '浏览器打开 http://<NAS地址>:8085，使用安装完成后自动生成的管理员随机密码登录（请及时复制保存）。';

  @override
  String get wireClientHintQbittorrent =>
      '浏览器打开 http://<NAS地址>:30024（或你指定的端口），首次登录可在「实时日志」中查看临时密码。';

  @override
  String get wireClientHintOpenlist =>
      '浏览器打开 http://<NAS地址>:5244，首次启动可在「实时日志」查看初始管理员密码。';

  @override
  String wireScrubMonthly(Object p0, Object p1) {
    return '每月 $p0 日 $p1';
  }

  @override
  String wireScrubDaily(Object p0) {
    return '每天 $p0';
  }

  @override
  String wireScrubWeekly(Object p0, Object p1) {
    return '每$p0 $p1';
  }

  @override
  String get weekdaySun => '周日';

  @override
  String get weekdayMon => '周一';

  @override
  String get weekdayTue => '周二';

  @override
  String get weekdayWed => '周三';

  @override
  String get weekdayThu => '周四';

  @override
  String get weekdayFri => '周五';

  @override
  String get weekdaySat => '周六';

  @override
  String get vdevFriendlyMirror => '镜像互备';

  @override
  String get vdevFriendlyRaidz1 => '单盘容错保护 (RAIDZ1)';

  @override
  String get vdevFriendlyRaidz2 => '双盘容错保护 (RAIDZ2)';

  @override
  String get vdevFriendlyStripe => '无冗余直连 (STRIPE)';

  @override
  String get familyCardDefaultUserHint => '你的家庭专属账号';

  @override
  String familyCardHeaderShare(Object p0) {
    return '📁 家庭共享空间：$p0';
  }

  @override
  String familyCardHeaderAccount(Object p0) {
    return '👤 登录账号：$p0';
  }

  @override
  String get familyCardSectionLan => '🏠 在家连 Wi-Fi 时：';

  @override
  String familyCardLineWinLan(Object p0) {
    return '• Windows 文件资源管理器地址栏输入：$p0';
  }

  @override
  String familyCardLineMacLan(Object p0) {
    return '• macOS 访达（⌘+K 连接服务器）输入：$p0';
  }

  @override
  String familyCardLineIosLan(Object p0) {
    return '• iPhone/iPad「文件」App → 连接服务器 → 输入：$p0';
  }

  @override
  String familyCardLineAndroidLan(Object p0, Object p1) {
    return '• Android 手机：系统「文件管理」/ CX 文件管理器 / Solid Explorer → 局域网 SMB → 主机填 $p0，共享名填 $p1';
  }

  @override
  String get familyCardSectionRemote => '🌍 在外通过加密组网连接时：';

  @override
  String familyCardLineWinRemote(Object p0) {
    return '• Windows：$p0';
  }

  @override
  String familyCardLineMacRemote(Object p0) {
    return '• macOS / iOS：$p0';
  }

  @override
  String familyCardLineAndroidRemote(Object p0, Object p1) {
    return '• Android SMB 主机：$p0 / $p1';
  }

  @override
  String get appOsKeychainIsUnavailableUnlock => '系统钥匙串暂不可用，请解锁系统钥匙串后重试。';

  @override
  String get appAuthenticateToUnlockPooldeck => '请验证身份以解锁 PoolDeck';

  @override
  String get appAuthenticationFailedPleaseTryAgain => '身份验证未通过，请重试。';

  @override
  String get appPooldeckIsLocked => 'PoolDeck 已锁定';

  @override
  String get appOsKeychainIsUnavailablePooldeck =>
      '系统钥匙串暂不可用，为保护本地凭据安全，PoolDeck 已保持锁定。请先解锁钥匙串再重试。';

  @override
  String get appBiometricLockIsEnabledAuthenticate =>
      '您已开启生物识别安全锁，验证身份后即可访问已保存的 TrueNAS 凭证与管理界面。';

  @override
  String get appRetryKeychain => '重试钥匙串解锁';

  @override
  String get appUnlockWithBiometrics => '生物识别解锁';

  @override
  String get acctShowBuiltInAccounts => '显示系统内置账号与组';

  @override
  String get acctManageFamilyMemberAccountsFor => '为家人或个人设备创建独立共享访问账号';

  @override
  String get acctRefresh => '刷新账号与用户组';

  @override
  String get acctAddFamilyMember => '快速添加成员';

  @override
  String get acctAddGroup => '新建用户组';

  @override
  String get acctLocalUsers => '本地用户 (Local Users)';

  @override
  String get acctFamilyMemberAccounts => '家庭成员账号';

  @override
  String acctAccountsEditEmailSshPublic(String p0) {
    return '当前展示 $p0 个账号（支持编辑邮箱、SSH 公钥、Shell 与辅助组）';
  }

  @override
  String acctMemberSEditPasswordEmail(String p0) {
    return '共 $p0 位成员（可修改密码、收件邮箱或临时停用）';
  }

  @override
  String get acctLocalGroups => '本地用户组 (Groups)';

  @override
  String acctGroupsSupportsCustomGidFor(String p0) {
    return '当前展示 $p0 个用户组（支持自定义 GID 对齐 Docker PGID）';
  }

  @override
  String get acctNoCustomGroupsYet => '暂无自定义用户组。';

  @override
  String acctUpdatedPasswordFor(String p0) {
    return '已更新「$p0」的登录密码';
  }

  @override
  String acctDeletedAccount(String p0) {
    return '已删除成员账号「$p0」';
  }

  @override
  String get acctAdmin => '管理员';

  @override
  String get acctMember => '家庭成员';

  @override
  String get acctLocal => '本地账号';

  @override
  String get acctSshKeyOk => '已绑 SSH 公钥';

  @override
  String get acctLocked => '已锁定';

  @override
  String get acctSharedFoldersEnabled => '可访问共享文件夹';

  @override
  String get acctSharingOff => '未启用共享访问';

  @override
  String get acctEditProfileSshKey => '编辑完整资料 / SSH 公钥';

  @override
  String get acctEditMember => '编辑资料';

  @override
  String get acctResetPassword => '重置密码';

  @override
  String get acctDelete => '删除成员';

  @override
  String get acctEdit => '编辑';

  @override
  String get acctGroupDeleted => '用户组已删除';

  @override
  String acctUserUpdated(String p0) {
    return '用户「$p0」配置已更新';
  }

  @override
  String acctEditUser(String p0) {
    return '编辑用户「$p0」';
  }

  @override
  String get acctFullName => '显示全名';

  @override
  String get acctEmailForSystemAlerts => '电子邮箱（接收系统告警）';

  @override
  String get acctSshPublicKey => 'SSH 公钥 (sshpubkey)';

  @override
  String get acctAllowsPasswordlessSshLoginAnd =>
      '粘贴公钥保存后，即可启用免密 SSH 登录并满足关闭 SSH 密码防锁死校验。';

  @override
  String get acctLoginShell => '登录 Shell';

  @override
  String get acctResetPasswordLeaveBlankTo => '重置登录密码（留空则保持原密码）';

  @override
  String get acctSmbAuthentication => '允许 SMB 文件共享认证';

  @override
  String get acctAllowSharedFolderAccess => '允许访问共享文件夹';

  @override
  String get acctLockAccount => '锁定此账号 (禁止登录)';

  @override
  String get acctPauseMemberAccess => '临时停用此成员账号';

  @override
  String get acctAuxiliaryGroups => '所属辅助用户组';

  @override
  String get acctReviewSave => '预览并保存';

  @override
  String get acctGroupSaved => '用户组已保存';

  @override
  String acctEditGroup(String p0) {
    return '编辑用户组「$p0」';
  }

  @override
  String get acctNewLocalGroup => '新建本地用户组';

  @override
  String get acctGroupName => '用户组名称';

  @override
  String get acctEGMediaDocker => '例如：media / docker / family';

  @override
  String get acctCustomGidOptional => '自定义 GID（可选，如对齐 Docker PGID）';

  @override
  String get acctSambaAuthenticationSmbGroup => '启用 SMB 共享组权限';

  @override
  String get acctGroupMembers => '选择组成员';

  @override
  String get acctNewPasswordMin4Chars => '新密码（至少 4 位）';

  @override
  String get acctConfirmNewPassword => '确认新密码';

  @override
  String get acctMinimum4Characters => '密码至少 4 位';

  @override
  String get acctPasswordsDoNotMatch => '两次密码不一致';

  @override
  String get acctPreview => '下一步预览';

  @override
  String get uiStorage => '存储';

  @override
  String get uiShares => '共享';

  @override
  String get uiApps => '应用';

  @override
  String get uiVirtualization => '虚拟化';

  @override
  String get uiSystem => '系统';

  @override
  String get uiPreferences => '偏好设置';

  @override
  String get appHubSyncOfficialTruenasCatalog => '同步 TrueNAS 官方应用目录';

  @override
  String get appHubApps => '已装';

  @override
  String get appHubCurated => '精选';

  @override
  String get appHubMarket => '市场';

  @override
  String get appHubVms => '虚拟机';

  @override
  String get appHubImportCompose => '导入 Compose';

  @override
  String get appHubStores => '商店源';

  @override
  String appHubMyApps(String p0) {
    return '我的应用 ($p0)';
  }

  @override
  String get appHubMarketplace => '应用市场';

  @override
  String get appHubAppStores => '商店源管理';

  @override
  String get appHubExploreCuratedScenarios => '浏览精选场景';

  @override
  String get appHubBrowseMarketplace => '浏览应用市场';

  @override
  String appHubBulkUpgradedAppS(String p0) {
    return '已完成 $p0 个应用的顺序批量升级。';
  }

  @override
  String appHubAppUpdateSReadySequential(String p0) {
    return '有 $p0 个应用可更新，支持一键顺序批量升级';
  }

  @override
  String appHubUpgradeAll(String p0) {
    return '全部一键升级 ($p0)';
  }

  @override
  String appHubSearchAppsOrPorts(String p0) {
    return '搜索已装应用或端口 ($p0)…';
  }

  @override
  String get appHubCollapse => '收起';

  @override
  String get appHubExpand => '展开';

  @override
  String appHubAll(String p0) {
    return '全部 ($p0)';
  }

  @override
  String appHubRunning(String p0) {
    return '运行中 ($p0)';
  }

  @override
  String appHubStopped(String p0) {
    return '已停止 ($p0)';
  }

  @override
  String appHubUpdates(String p0) {
    return '可更新 ($p0)';
  }

  @override
  String get appHubNoInstalledAppsMatchThe => '没有匹配筛选条件的应用';

  @override
  String get appHubInstalled => '已安装';

  @override
  String get appHubRunningComposeInstance => '当前运行：Compose 实例';

  @override
  String get appHubOfficialTruenasCatalog => 'TrueNAS 官方目录底座';

  @override
  String get appHubCuratedCompose => '精选声明式 Compose';

  @override
  String get appHubManage => '管理实例';

  @override
  String get appHubMore => '更多选项';

  @override
  String get appHubInstallNewInstance => '安装新实例';

  @override
  String get appHubAllScenarios => '全部场景';

  @override
  String get appHubTruenasOfficial => 'TrueNAS 官方';

  @override
  String get appHubOneClickAdaptedInstall => '通过标准模板一键适配安装';

  @override
  String get appHubInstall => '安装';

  @override
  String get appHubAdaptInstall => '适配安装';

  @override
  String get appHubSearchOfficialTruenasSubscribedCommunity =>
      '搜索 TrueNAS 官方与已订阅社区应用（如 jellyfin、immich）…';

  @override
  String get appHubSyncOfficialCatalog => '同步 TrueNAS 官方目录';

  @override
  String get appHubAllSources => '全部来源';

  @override
  String get appHubAddStore => '添加社区源';

  @override
  String get appHubAllCategories => '全部分类';

  @override
  String appHubFailedToLoadCatalog(String p0) {
    return '读取官方目录失败：$p0';
  }

  @override
  String get appHubTruenasOfficialCatalogIsEmpty =>
      'TrueNAS 官方应用目录当前为空（NAS 端尚未同步官方 Catalog），且当前为只读模式无法触发在线同步。您已部署的自定义 Docker / Compose 应用均可在「我的应用」页查看。';

  @override
  String get appHubOfficialCatalogIsCurrentlyEmpty =>
      '官方应用目录当前为空（可能 TrueNAS 刚部署尚未同步目录，或处于离线内网）。';

  @override
  String get appHubNoMatchingAppsFoundTry => '未找到匹配的应用，试试换个关键词。';

  @override
  String get appHubManageCommunityStores => '管理第三方商店源';

  @override
  String appHubShowMoreRemaining(String p0) {
    return '加载更多（剩余 $p0 款）';
  }

  @override
  String get appWizConfigureEncryptedRemoteAccessFor =>
      '配置加密远程回家，离家自动无缝切换（支持 Tailscale / ZeroTier / WireGuard / 自有域名）';

  @override
  String get appWizBrowseMeshVpns => '选择组网方案';

  @override
  String get appWizBindRemoteAddress => '直接填远程地址';

  @override
  String get appWizDismiss => '隐藏此提示';

  @override
  String get appWizRemoteEndpointCleared => '已清除远程地址';

  @override
  String get appWizRemoteEndpointSavedForAutomatic => '远程地址已保存，离家后将自动加密切换连接';

  @override
  String get appWizBindRemoteAccessEndpoint => '绑定远程访问地址';

  @override
  String get appWizWorksWithTailscaleZerotierWireguard =>
      '适用于 Tailscale / ZeroTier / WireGuard / EasyTier / DDNS / 反向代理，不绑定特定厂商';

  @override
  String get appWizSaveEndpoint => '保存远程地址';

  @override
  String get appWizRemoteHostnameOrVpnIp => '远程主机名或 VPN IP（留空可清除）';

  @override
  String get appWizEG1008842 => '例如 100.88.42.10 或 nas.example.com:8443';

  @override
  String get appWizLeaveBlankToRemoveThe =>
      '留空保存即可清除已绑定的远程地址；如需在 NAS 上部署组网容器，可在「精选场景 → 远程回家」选择 Tailscale 或 ZeroTier。';

  @override
  String appWizInstalledSuccessfully(String p0, String p1) {
    return '$p0（$p1）安装成功！';
  }

  @override
  String get appWizOpenAppNow => '立即打开应用';

  @override
  String get appWizCopiedAppUrl => '已复制应用网址';

  @override
  String get appWizCopyUrl => '复制网址';

  @override
  String get appWizGeneratedInitialCredentialsShownOnce =>
      '初始登录凭证（仅在本次安装后显示，请及时保存）：';

  @override
  String get appWizCopy => '复制';

  @override
  String appWizCopied(String p0) {
    return '已复制 $p0';
  }

  @override
  String get appWizNoRollbackVersionsAvailableFor => '该应用暂无可回滚的历史版本。';

  @override
  String appWizSelectRollbackVersion(String p0) {
    return '选择回滚版本 ($p0)';
  }

  @override
  String appWizImagesAreAlreadyUpTo(String p0) {
    return '「$p0」的容器镜像已是最新版本。';
  }

  @override
  String get appWizUpdateReady => '有更新';

  @override
  String appWizPort(String p0) {
    return '端口 $p0';
  }

  @override
  String get appWizCompose => 'Compose';

  @override
  String get appWizOfficial => '官方目录';

  @override
  String get appWizRestart => '重启';

  @override
  String get appWizUpgrade => '升级';

  @override
  String get appWizLiveLogs => '实时日志';

  @override
  String get appWizConfig => '查看配置';

  @override
  String get appWizEditYaml => '编辑 YAML';

  @override
  String get appWizRollback => '回滚';

  @override
  String get appWizToCustom => '转 Compose';

  @override
  String get appWizCheckImages => '检查镜像更新';

  @override
  String get appWizOnlyHttpAndHttpsUrls => '仅允许 http:// 或 https:// 协议网址。';

  @override
  String get appWizSaveUrl => '保存网址';

  @override
  String get appWizBlockedAutomaticAclMutationOn =>
      '已拦截：所选路径属于「只读安全保护」数据集（含复杂原生 ACL），禁止自动改权。请改选可写空间。';

  @override
  String appWizImage(String p0) {
    return '锁定镜像：$p0';
  }

  @override
  String get appWizEnableGpuHardwareAccelerationOpenvino =>
      '开启核显硬件加速（OpenVINO 人脸识别 + 编解码 /dev/dri）';

  @override
  String get appWizEnterAValidTailscaleMagicdns =>
      '请输入有效的 Tailscale MagicDNS 域名或 100.x IP。';

  @override
  String appWizReachableMs(String p0, String p1, String p2) {
    return '连通性正常：$p0:$p1（延迟 $p2 ms）';
  }

  @override
  String appWizCouldNotReachVerifyTailscale(String p0, String p1) {
    return '暂未连通 $p0:$p1：请确认本机已开启 Tailscale 客户端且 NAS 已加入同一 Tailnet。';
  }

  @override
  String get appWiz1DeployOnNas => '1. 部署到 NAS';

  @override
  String get appWiz2BindRemoteAddress => '2. 绑定远程地址';

  @override
  String get appWizGenerateAReusableAuthKey =>
      '在 Tailscale 控制台生成一条可复用登录密钥（Reusable Auth Key，相当于给 NAS 签发的加密门禁卡），粘贴到下方即可把 NAS 接入你的私密组网。';

  @override
  String get appWizOpenTailscaleKeysConsole => '打开 Tailscale 密钥控制台';

  @override
  String get appWizPasteTheTskeyAuthKey =>
      '在 Tailscale 控制台勾选 Reusable 后生成的 tskey-auth-... 密钥。';

  @override
  String get appWizDisplayHostnameForThisNas =>
      '这台 NAS 在 Tailscale 设备列表里的展示名称。';

  @override
  String get appWizOptionalRouteMobileLaptopTraffic =>
      '开启后，外出时手机或电脑可将流量经由家里 NAS 加密转发（可选）。';

  @override
  String get appWizEnterTheNasMagicdnsName =>
      '将 Tailscale 分配给这台 NAS 的专属域名（MagicDNS，如 truenas.tailxxxx.ts.net）或 100.x 地址填入下方。以后离家时 PoolDeck 会自动切换该加密地址。';

  @override
  String get appWizNextBindAddress => '已部署？去第 2 步';

  @override
  String get appWizBack => '上一步';

  @override
  String get appWizTest => '测试连通';

  @override
  String get appWizNoteUsingPlaintextLanHttp =>
      '提示：当前使用局域网明文 HTTP 连接 Syncthing GUI；如已在 Syncthing 设置中开启 HTTPS，请勾选上方 HTTPS (TOFU)。';

  @override
  String get appWizSharedFolderId => '共享 ID：';

  @override
  String get appWizCustomSharedFolderIdMust => '自定义共享 Folder ID（双方必须一致）';

  @override
  String get cmpEnterValidComposeYamlFirst => '请先输入有效的 Compose YAML。';

  @override
  String get cmpHighRiskPermissionsDetectedTick => '检测到高危权限项，请先勾选下方安全确认框后再部署。';

  @override
  String get cmpAdaptedForTruenasAndDeployed =>
      '已完成 TrueNAS 路径与端口适配并部署，可在「实时日志」查看容器启动进度。';

  @override
  String cmpAdaptInstall(String p0) {
    return '适配并安装：$p0';
  }

  @override
  String get cmpImportDockerCompose => '导入 Docker Compose';

  @override
  String get cmpPasteAnyStandardDockerCompose =>
      '粘贴任意标准 docker-compose.yml（兼容 CasaOS / LinuxServer 等 x-casaos 模板），PoolDeck 将自动执行 4 条 TrueNAS 适配与安全体检规则。';

  @override
  String get cmpAnalyzeAdapt => '解析并体检';

  @override
  String cmpDetectedDockerComposeIncludeExternal(String p0) {
    return '已识别 Docker Compose include 语法（引用 $p0 个外部文件）：部署时将原样保留 include 配置；被引用外部文件内部的服务需在宿主机对应路径维护。';
  }

  @override
  String get cmpStoragePathAdaptation => '存储路径适配（TrueNAS 路径规则）';

  @override
  String cmpDockerNamedVolume(String p0) {
    return '转为 Docker 命名卷 ($p0 · 推荐配置卷)';
  }

  @override
  String get cmpBindToPooldeckSharedSpace => '绑定到 PoolDeck 托管空间 (/mnt/...)';

  @override
  String get cmpKeepOriginalMntPath => '保留原 /mnt/ 路径';

  @override
  String get cmpTargetSharedSpace => '选择目标共享空间';

  @override
  String get cmpPortCollisionCheck => '端口防撞检查';

  @override
  String cmpOriginalPortIsPrivileged1024(String p0, String p1) {
    return '原端口 $p0 为特权端口 (<1024) 或与已装应用 / TrueNAS 保留端口冲突，已自动建议空闲端口 $p1';
  }

  @override
  String get cmpSwitchToTruenasApps568 =>
      '切换为 TrueNAS apps (568:568) 并自动补挂载目录 ACL';

  @override
  String get cmpSecurityLinterReport => '安全体检报告';

  @override
  String get cmpIUnderstandTheseHighRisk => '我已确认以上红标高危权限并信任该镜像来源';

  @override
  String cmpNoticeUnresolvedPlaceholderVariables(String p0) {
    return '提示：检测到需手动填写的变量占位符 ($p0 项)';
  }

  @override
  String cmpThisTemplateReferencesVariablesWithout(String p0) {
    return '该模板包含未提供默认值的环境变量：$p0。TrueNAS 部署时不会自动填充这些值，建议先在下方最终 YAML 中填入实际配置再部署。';
  }

  @override
  String get cmpOpenFinalYamlToFill => '展开最终 YAML 填写变量';

  @override
  String get cmpInspectEditFinalTruenasYaml => '查看 / 微调最终生成的 TrueNAS YAML';

  @override
  String get cmpPreviewDeploy => '预览并部署';

  @override
  String get vaultReadOnly => '只读巡检';

  @override
  String get vaultAuthenticateToUnlockFullManagement =>
      '请验证身份以解锁 TrueNAS 完整管理权限';

  @override
  String get vaultBiometricAuthenticationFailedStayingIn => '生物识别验证未通过，保持只读模式。';

  @override
  String get vaultServerEnforcedReadOnlySession =>
      '服务端只读隔离会话需要重新输入凭据以解锁完整管理权限。';

  @override
  String vaultSavedOfficialBackupSha256(
    String p0,
    String p1,
    String p2,
    String p3,
  ) {
    return '已保存官方配置备份「$p0」（$p1$p2，SHA-256: $p3…）';
  }

  @override
  String get vaultAuthenticateToExportATruenas => '请验证身份以导出包含密钥的 TrueNAS 配置备份';

  @override
  String get vaultBiometricAuthenticationFailedExportCancel =>
      '生物识别验证未通过，已取消导出。';

  @override
  String vaultExportedViaSystemFilePicker(String p0) {
    return '已通过系统文件保存器导出「$p0」';
  }

  @override
  String get vaultExportBackup => '导出备份';

  @override
  String vaultExportedOfficialBackupTo(String p0) {
    return '已导出官方备份到：$p0';
  }

  @override
  String vaultUploadedToTruenasSystemWill(String p0) {
    return '配置归档「$p0」已上传至 TrueNAS，系统将按官方流程重启生效';
  }

  @override
  String vaultSubmittedOfficialConfigUploadRestore(String p0) {
    return '已通过官方 config.upload 提交恢复「$p0」，TrueNAS 正在重启应用配置。';
  }

  @override
  String get vaultSelectConfigArchive => '选择配置归档';

  @override
  String get vaultConfigArchiveExceeds50Mb => '配置文件超过 50 MB 上限。';

  @override
  String get vaultRestoreTruenasConfigFromFile =>
      '从本地文件恢复 TrueNAS 配置 (.tar / .db)';

  @override
  String get vaultLocalConfigArchivePath => '本地配置备份路径';

  @override
  String get vaultContinue => '下一步';

  @override
  String vaultConfigBackupFileNotFound(String p0) {
    return '找不到指定的本地配置备份文件：$p0';
  }

  @override
  String get vaultDeleteLocalBackup => '删除本地配置备份？';

  @override
  String vaultPermanentlyDeleteFromYourLocal(String p0) {
    return '确定从本机保险箱永久删除 \"$p0\" 吗？这不会影响 TrueNAS 服务器上的运行配置。';
  }

  @override
  String get vaultDelete => '确认删除';

  @override
  String vaultDeletedLocalBackup(String p0) {
    return '已删除本地备份 \"$p0\"。';
  }

  @override
  String vaultCapturedDeclarativeAuditSnapshotPools(
    String p0,
    String p1,
    String p2,
  ) {
    return '已记录配置审计快照（$p0 个存储池、$p1 个共享空间、$p2 个应用）。';
  }

  @override
  String get vaultAes256Gcm => 'AES-256-GCM 已加密';

  @override
  String get vaultUnencryptedDb => '未加密数据库';

  @override
  String get vaultNote => '备注';

  @override
  String get vaultEditNote => '编辑备注';

  @override
  String get vaultRestoreThisBackupConfigUpload => '恢复到此备份 (config.upload)';

  @override
  String get vaultExportToFile => '导出到本地文件';

  @override
  String get vaultDeleteBackup => '删除本地备份';

  @override
  String get vaultNoteThisBacksUpTruenas =>
      '说明：此处备份的是 TrueNAS 系统设置与账号配置（仅数 MB），不含您的照片与文档；如需备份文件请前往「存储 → 数据保护」。';

  @override
  String get vaultBackUpYourPoolsShared =>
      '一键保存你的存储池、共享文件夹、家庭成员和系统设置。万一将来重装 TrueNAS，把这份备份导入官方后台即可完整还原，全程不修改官方系统。';

  @override
  String get vaultAlsoBackUpSavedCredentials => '同时备份登录凭证与加密硬盘密钥（强烈推荐，重装后免重设）';

  @override
  String get vaultOsKeychainIsUnavailableVolatile =>
      '系统密钥链当前不可用（临时内存会话）：已禁止写入未签名或临时加密的保险库备份。请先恢复系统钥匙串，或使用「直接下载并另存为本地文件」。';

  @override
  String get vaultContainsPasswordSecretseedZfsPool =>
      '包含密码种子（secretseed）与 ZFS 加密密钥：PoolDeck 将自动以本机钥匙串托管的 AES-256-GCM (PDV2) 主密钥加密并以 0600 权限落盘（.tar.pdenc）。如需跨机恢复，点击下方「导出到本地文件」即可解密生成官方原生 .tar 归档。';

  @override
  String get vaultThisBackupIncludesSensitiveKeys =>
      '这份备份含敏感密钥，下载后会自动在本机加密保管（不怕误泄露）。重要提醒：若担心将来更换电脑，请随时点击列表中的「导出到本地文件」解密存到 U 盘或安全离线处，即可在任意新电脑/新 TrueNAS 上恢复！';

  @override
  String get vaultClientReadOnlyInspectionMode =>
      '当前处于客户端只读巡检模式：为防意外导出敏感配置文件，请先点击顶部「安全只读中」徽章解锁完整管理权限后再下载官方配置归档。';

  @override
  String get vaultRestoreFromLocalFileDb => '从本地文件恢复配置 (.db / .tar)';

  @override
  String get vaultHomeSafetyCheckConfigHistory => '家用安全体检与配置变动记录';

  @override
  String get vaultSaveConfigCheckpoint => '记录当前配置快照';

  @override
  String get vaultChangeHistory => '配置变动记录';

  @override
  String vaultApps(String p0) {
    return '应用 $p0';
  }

  @override
  String vaultVms(String p0) {
    return '虚拟机 $p0';
  }

  @override
  String vaultNics(String p0) {
    return '网卡 $p0';
  }

  @override
  String vaultCron(String p0) {
    return '定时任务 $p0';
  }

  @override
  String vaultScripts(String p0) {
    return '启停脚本 $p0';
  }

  @override
  String get vaultSaveAConfigCheckpointFirst =>
      '先点击右上角「记录当前配置快照」，之后每次修改存储池、共享、虚拟机、网卡、定时任务或自定义应用都能一目了然对比变化。';

  @override
  String get vaultReviewOnly => '仅看待处理';

  @override
  String vaultIgnored(String p0) {
    return '已忽略 ($p0)';
  }

  @override
  String get vaultDeepScan => '深度扫描中…';

  @override
  String get vaultCollapseAll => '全部折叠';

  @override
  String get vaultExpandAll => '展开全部';

  @override
  String get vaultRescanDeepAuditChecks => '重新扫描深度体检项';

  @override
  String get vaultNoItemsRequiringAttentionUnder => '当前筛选条件下没有待处理项，系统基线健康！';

  @override
  String vaultPassedToReview(String p0, String p1, String p2) {
    return '$p0/$p1 达标 • $p2 项建议关注';
  }

  @override
  String vaultAllChecksPassed(String p0) {
    return '$p0/$p0 项全部达标';
  }

  @override
  String get vaultAdded => '新增';

  @override
  String get vaultRemoved => '移除';

  @override
  String get vaultChanged => '变更';

  @override
  String get vaultReview => '待处理';

  @override
  String get vaultOk => '已达标';

  @override
  String vaultCurrent(String p0) {
    return '当前状态：$p0';
  }

  @override
  String vaultAndMore(String p0) {
    return '…另有 $p0 项';
  }

  @override
  String vaultBeforeTarget(String p0) {
    return '基线建议 / 原值：$p0';
  }

  @override
  String get vaultUnignore => '恢复检查';

  @override
  String get vaultIgnore => '已知悉/忽略';

  @override
  String get vaultOpenTruenasPage => '打开 TrueNAS 对应页';

  @override
  String get vaultExportOfficialConfigBackup => '导出官方配置备份';

  @override
  String get vaultSecurityNoticeTheExportedTar =>
      '安全提醒：导出后的 .tar 文件将解密为 TrueNAS 原生明文归档（内含密钥种子与加密池密钥），请妥善保管并及时转存至离线 U 盘或密码管理器。';

  @override
  String get vaultDestinationPath => '导出路径';

  @override
  String get vaultDecryptExport => '解密并导出';

  @override
  String get vaultTargetItem => '关联对象（存储池 / 共享 / 应用 / 系统）';

  @override
  String get connApiKey => 'API Key';

  @override
  String get connKeychainPassword => '钥匙串密码';

  @override
  String get connSessionPassword => '每次输密';

  @override
  String connConnectTo(String p0) {
    return '连接到 $p0';
  }

  @override
  String get connAddTruenasServer => '新建 TrueNAS 连接';

  @override
  String get connConnectDirectlyToTruenasWith => '本地直连 TrueNAS，凭据保存方式由你自由选择';

  @override
  String get connHighRiskPlaintextCredentialTransmission => '高危：即将通过明文传输管理员凭据';

  @override
  String connTargetIsOutsidePrivateLan(String p0) {
    return '目标地址「$p0」不属于局域网或 Tailscale 内网，且已关闭 HTTPS/WSS 加密。继续连接将以明文发送密码或 API Key。';
  }

  @override
  String get connIConfirmThisHostRuns => '我确认该地址经过受信任私有隧道，愿承担明文传输风险';

  @override
  String get connContinuePlaintext => '仍用明文连接';

  @override
  String get connSwitchToWss => '切换加密 WSS（推荐）';

  @override
  String get connTapToScanLocalLan => '点击展开扫描局域网 TrueNAS';

  @override
  String connFoundDeviceS(String p0) {
    return '发现 $p0 台设备，点击自动填地址';
  }

  @override
  String get connFullAdmin => '完整管理';

  @override
  String get connHttpsEncryptedByDefaultExpand =>
      '默认 HTTPS 加密直连 · 展开配置远程地址 / 非加密端口';

  @override
  String get connRemoteAddressOptionalVpnIp => '远程地址（选填 — VPN IP / 域名 / DDNS）';

  @override
  String get connEG100XX => '如 100.x.x.x 或 nas.example.com:8443';

  @override
  String get connCredentialPersistence => '凭据保存方式';

  @override
  String get connHideDetails => '收起说明';

  @override
  String get connCompare => '查看区别';

  @override
  String get connDeviceKeyRec => '设备 API Key (推荐)';

  @override
  String get connSavePassword => '钥匙串记住密码';

  @override
  String get connSessionOnly => '仅本次会话';

  @override
  String get connIssueDeviceApiKeyRecommended => '签发本机专属 API Key（推荐）';

  @override
  String get connFullAdminOnlyReadOnly => '仅完整管理模式可选（只读不创建 Key）。';

  @override
  String get connMintsARevocableDeviceKey => '不保存密码，换取可单点吊销的设备令牌，支持 2FA 无感重连。';

  @override
  String get connSavePasswordInOsKeychain => '在系统钥匙串中保存账号密码';

  @override
  String get connOsKeychainUnavailable => '当前系统钥匙串不可用。';

  @override
  String get connEncryptedInOsKeychainWithout =>
      '加密存于本机钥匙串，不创建 API Key，支持只读账号自动重连。';

  @override
  String get connThisSessionOnlyDoNot => '仅本次运行有效（不保存凭据）';

  @override
  String get connKeptInMemoryForBackground => '仅内存中保留以防切后台掉线，退出即清空。';

  @override
  String get connActivePolicyPasswordEncryptedIn =>
      '当前策略：钥匙串加密保存密码（不创建 API Key）。';

  @override
  String get connActivePolicyInMemorySession =>
      '当前策略：仅本次会话有效（不创建 API Key，退出即清空）。';

  @override
  String get connRememberThisApiKeyIn => '在系统钥匙串中记住此 API Key';

  @override
  String get connOsKeychainUnavailableSessionOnly => '当前系统钥匙串不可用，仅本次运行有效';

  @override
  String get connSavedSecurelyFor1Tap => '下次启动可一键直连，无需重复粘贴';

  @override
  String get connVolatileSessionOnlyWipedOn => '仅本次运行有效，退出 App 后清空';

  @override
  String connSignInTo(String p0) {
    return '输入密码连接 $p0';
  }

  @override
  String get connUsername => '用户名';

  @override
  String get connConnect => '连接';

  @override
  String get connLanAddressCannotBeEmpty => '局域网地址不能为空。';

  @override
  String get connInvalidLanAddressEnterAn => '局域网地址格式无效，请输入 IP、主机名或 host:port。';

  @override
  String get connInvalidRemoteAddressCheckThe => '远程地址格式无效，请检查域名/IP 或留空。';

  @override
  String get connEnterTheNewPasswordTo => '请输入要保存的新密码。';

  @override
  String get connEnterTheNewApiKey => '请输入要保存的新 API Key。';

  @override
  String get connEditTruenasServer => '编辑 TrueNAS 连接信息';

  @override
  String get connSaveReconnect => '保存并重连';

  @override
  String get connSave => '保存修改';

  @override
  String get connDisplayName => '服务器名称';

  @override
  String get connEGHomeTruenas => '例如：客厅 TrueNAS';

  @override
  String get connLanAddressHostOrHost => '局域网地址（支持自定义端口）';

  @override
  String get connOptionalRemoteAddressClearTo => '可选：远程访问地址（留空则清除）';

  @override
  String get connUseEncryptedTlsHttpsWss => '使用加密连接 (HTTPS / WSS)';

  @override
  String get connAndroidEnforcesEncryptedWssTofu =>
      'Android 端强制使用 HTTPS/WSS + 证书指纹锁定。';

  @override
  String get connStartInReadOnlyMode => '连接时默认进入只读巡检模式';

  @override
  String get connLocksWriteRpcsOnConnect => '开启后每次连接先锁定写操作，需要修改配置时可随时在顶栏解锁。';

  @override
  String connStoredCredentialsCurrent(String p0) {
    return '本机凭据管理（当前：$p0）';
  }

  @override
  String get connKeepExistingStoredCredentials => '保持当前已保存凭据不变';

  @override
  String get connSaveANewPasswordTo => '更新并保存新密码至系统钥匙串';

  @override
  String get connReplaceWithANewApi => '替换为新的 API Key（存入系统钥匙串）';

  @override
  String get connClearSavedCredentialsSessionOnly => '清除已保存凭据（改为每次手动输入）';

  @override
  String get connNewPasswordOsKeychain => '新密码（加密存入本机钥匙串）';

  @override
  String get connNewApiKeyEG => '新 API Key（如 1-xxxx...）';

  @override
  String get connNoteNameAndRemoteFailover =>
      '提示：名称与远程故障切换地址保存后立即生效；若更改了局域网地址、端口、TLS 或凭据，点击「保存并重连」或下次重连时生效。';

  @override
  String uiLiveLogs(String p0) {
    return '$p0 实时日志';
  }

  @override
  String get uiNoActiveContainerInstancesDetected =>
      '当前未检测到正在运行的容器实例（请确认应用已启动）。';

  @override
  String get uiContainerInstance => '选择容器实例';

  @override
  String get uiFilterLogLines => '按关键字筛选日志...';

  @override
  String get uiPauseAutoScroll => '暂停自动滚动';

  @override
  String get uiResumeAutoScroll => '恢复自动滚动';

  @override
  String get uiClearView => '清空当前视图';

  @override
  String get uiCopyVisibleLogs => '复制当前日志';

  @override
  String uiCopiedLogLines(String p0) {
    return '已复制 $p0 行日志';
  }

  @override
  String get uiWaitingForContainerLogStream => '正在等待容器输出日志流...';

  @override
  String get uiOpenInTruenas => '在 TrueNAS 打开';

  @override
  String get uiClose => '关闭';

  @override
  String get devOpsDisconnectFromNas => '断开 NAS 连接';

  @override
  String devOpsDisconnectFrom(String p0) {
    return '确定要断开与「$p0」的当前连接吗？';
  }

  @override
  String get devOpsAlsoRevokeThisDeviceApi => '同时在 TrueNAS 吊销本机设备 API Key';

  @override
  String get devOpsYouWillNeedToRe =>
      '勾选后下次需重新输入密码或 API Key 登录，适合公用设备或不再使用本机管理时。';

  @override
  String get devOpsDisconnect => '确认断开';

  @override
  String get devOpsAuthenticateToShutDownTruenas => '请验证身份以安全关闭 TrueNAS';

  @override
  String get devOpsAuthenticateToRebootTruenas => '请验证身份以重启 TrueNAS';

  @override
  String devOpsGracefulShutdownCommandSentTo(String p0) {
    return '已向 $p0 发送安全关机指令。';
  }

  @override
  String devOpsGracefulRebootCommandSentTo(String p0) {
    return '已向 $p0 发送安全重启指令，约 1–3 分钟后恢复连接。';
  }

  @override
  String get devOpsAuthenticateToManageSavedServers => '请验证身份以管理已保存的服务器与受信任证书';

  @override
  String get devOpsSavedServersTrustedTlsCertificates => '已保存的服务器与受信任证书';

  @override
  String get devOpsSavedServersTrustedCertificates => '已保存的服务器与受信任证书';

  @override
  String get devOpsManageLocallySavedNasProfiles =>
      '管理本机钥匙串中保存的 NAS 档案与自签名证书指纹锁定记录';

  @override
  String devOpsSavedNasServerProfiles(String p0) {
    return '已保存的 NAS 服务器档案（$p0）';
  }

  @override
  String get devOpsNoSavedServerProfilesYet => '暂无已保存的服务器档案。';

  @override
  String get devOpsRemote => '远程';

  @override
  String get devOpsEditServerProfile => '编辑连接信息';

  @override
  String get devOpsDeleteProfileKeys => '删除档案并清理密钥';

  @override
  String devOpsPinnedTlsCertificateFingerprintsTofu(String p0) {
    return '已锁定的自签名 TLS 证书指纹（TOFU：$p0）';
  }

  @override
  String devOpsTrustedServerCertificateFingerprints(String p0) {
    return '已信任的服务器证书指纹（$p0）';
  }

  @override
  String get devOpsNoTrustedServerCertificateFingerprints =>
      '当前未保存任何受信任的服务器证书指纹。';

  @override
  String get devOpsCopyFingerprint => '复制指纹';

  @override
  String get devOpsForgetCertificatePin => '忘记此证书指纹';

  @override
  String extStSyncedAppsCachedLocallyFor(String p0, String p1) {
    return '已同步「$p0」：共缓存 $p1 款社区应用（本地离线秒搜）。';
  }

  @override
  String extStStoreZipExceedsTheMb(String p0) {
    return '商店 ZIP 体积超过安全上限（$p0 MB）。GitHub 源码分支打包常包含大量高清截图，请改用该仓库 Releases 中的轻量版 .zip 链接。';
  }

  @override
  String get extStStoreDownloadReturnedHttp404 =>
      '商店下载地址返回 404（上游仓库或分支可能已移动、重命名或停止维护），请检查链接是否最新或改用其他社区源。';

  @override
  String get extStPleaseEnterBothStoreName => '请填写商店名称与 ZIP 下载链接。';

  @override
  String get extStManageExternalAppStores => '商店源管理（x-casaos 社区生态）';

  @override
  String get extStNoThirdPartyStoresAre =>
      '默认不包含第三方商店源。手动订阅后将下载商店索引并缓存在本机，支持离线检索。';

  @override
  String get extStOptionalMirrorPrefixAppliedTo => '可选：国内镜像加速前缀（对下方订阅生效）';

  @override
  String get extStExampleHttpsGhProxyCom =>
      '示例格式：https://gh-proxy.com/ 或自建加速前缀（必须以 https:// 开头并以 / 结尾，会自动拼接在 GitHub ZIP 地址前）。';

  @override
  String get extStTipTheMirrorPrefixSpeeds =>
      '提示：上述前缀仅加速拉取商店 ZIP 清单；若安装应用时 Docker 镜像拉取缓慢或超时，请在 TrueNAS 主机或路由器网络环境配置 Docker 镜像加速/代理。';

  @override
  String get extStCommunityPresetsOptIn => '一键推荐社区源（按需启用）';

  @override
  String extStSubscribedCachedApps(String p0) {
    return '已订阅 · 缓存 $p0 款应用';
  }

  @override
  String get extStRefresh => '刷新同步';

  @override
  String get extStRemoveStore => '移除商店源';

  @override
  String get extStAdd => '订阅';

  @override
  String get extStSubscribedCustomStores => '已添加的自定义商店源';

  @override
  String get extStAddCustomXCasaosZip => '添加自定义 x-casaos ZIP 商店源';

  @override
  String get extStStoreName => '商店源名称';

  @override
  String get extStEGMyCommunityStore => '例如：我的社区源';

  @override
  String get extStStoreZipUrlHttps => '商店 ZIP 链接 (HTTPS)';

  @override
  String get extStAddSync => '添加并同步';

  @override
  String get extStDone => '完成';

  @override
  String get onbQuickStartGuide => '首次使用快速引导';

  @override
  String get onbSkip => '跳过';

  @override
  String get onbIHaveTruenas => '我已有 TrueNAS';

  @override
  String get onbTryDemoNas => '先体验模拟机';

  @override
  String get onbTryBuiltInDemoFirst => '先体验内置模拟 TrueNAS';

  @override
  String get onbStep1Question => '你现在处于哪一步？';

  @override
  String get onbStep1Subtitle => '回答 1–3 个小问题自动配好界面与连接模式，也可随时跳过。';

  @override
  String get onbHaveTruenasSubtitle => '选择先只读查看或直接管理，随后自动扫描局域网连接';

  @override
  String get onbTryDemoSubtitle => '无需真实服务器，一键进入内置模拟机体验完整功能';

  @override
  String get onbNotInstalledTitle => '还没安装 TrueNAS';

  @override
  String get onbNotInstalledSubtitle => '直达最新视频教程搜索、官网镜像下载与官方文档';

  @override
  String get onbStep2Question => '首次连接希望使用哪种权限？';

  @override
  String get onbStep2Subtitle => '连接后随时可在顶部切换只读观察与完整管理模式。';

  @override
  String get onbAccessReadOnlyTitle => '只读安全查看（新手推荐）';

  @override
  String get onbAccessReadOnlySubtitle =>
      '仅查看硬盘、存储池与应用状态，杜绝误改；默认仅本次会话登录，随时可解锁管理或保存凭据。';

  @override
  String get onbAccessAdminTitle => '直接管理（完整控制）';

  @override
  String get onbAccessAdminSubtitle => '立即可创建存储池、共享空间、快照与应用';

  @override
  String get onbStep3Question => '更习惯哪种界面风格？';

  @override
  String get onbStep3Subtitle => '进入后随时可在顶部或设置中一键切换。';

  @override
  String get onbModeSimpleTitle => '大白话模式（新手推荐）';

  @override
  String get onbModeSimpleSubtitle => '聚焦日常盘位、相册、共享与常用应用，隐藏生僻专业参数';

  @override
  String get onbModeProTitle => '专业全功能模式（老手推荐）';

  @override
  String get onbModeProSubtitle => '直接展示全部 ZFS 数据集、ZVOL、虚拟机、网络与底层运维工具';

  @override
  String onbStepProgress(String current, String total) {
    return '第 $current / $total 步';
  }

  @override
  String get onbReopenQuickStart => '重新打开新手引导';

  @override
  String get onbInstallResourcesTitle => 'TrueNAS 安装教程与官方资源';

  @override
  String get onbInstallPrereqNote =>
      'PoolDeck 适配 TrueNAS 25.10+（任意 64 位旧电脑或 NAS、8 GB+ 内存、独立系统盘与数据盘即可安装）。安装步骤较多，建议直接看最新视频教程或官方文档：';

  @override
  String get onbTutorialSearchQuery => 'TrueNAS SCALE 25.10 安装教程';

  @override
  String get onbSearchVideoTutorials => '去 B 站搜最新安装视频';

  @override
  String get onbSearchVideoTutorialsSubtitle =>
      'search.bilibili.com — 按最新图文和视频教程一步步操作';

  @override
  String get onbCopySearchQuery => '复制搜索关键词';

  @override
  String get onbSearchQueryCopied => '已复制搜索关键词，可粘贴到任意视频或搜索平台查找教程。';

  @override
  String get onbOfficialDownloadTitle => 'TrueNAS 官方镜像下载';

  @override
  String get onbOfficialDownloadSubtitle =>
      'www.truenas.com/download — 免费开源 Community Edition ISO';

  @override
  String get onbOfficialDocsTitle => 'TrueNAS 官方文档';

  @override
  String get onbOfficialDocsSubtitle => 'www.truenas.com/docs — 硬件要求与官方安装参考';

  @override
  String get onbLinkCopiedFallback => '未能自动拉起浏览器，已将链接复制到剪贴板，请手动粘贴打开。';

  @override
  String get onbManualCopyFallback => '未能自动打开浏览器或写入剪贴板，请手动选择复制下方内容：';

  @override
  String get settingsInstallResourcesTitle => 'TrueNAS 安装与文档资源';

  @override
  String get settingsInstallResourcesSubtitle => '打开 TrueNAS 官网镜像、官方文档与视频教程搜索';

  @override
  String get onbServerCredentialsSavedProtectWith => '已保存服务器凭据，建议开启指纹 / 面容应用锁';

  @override
  String get onbRequiresDeviceBiometricsWhenReturning =>
      '开启后切回前台或解锁管理模式时需验证本机指纹/面容，随时可在设置中关闭。';

  @override
  String get onbAuthenticateToEnablePooldeckBiometric =>
      '请验证身份以开启 PoolDeck 生物识别应用锁';

  @override
  String get onbBiometricLockEnabled => '已开启指纹 / 面容应用锁保护。';

  @override
  String get onbEnableNow => '立即开启';

  @override
  String get onbNotNow => '暂不开启';

  @override
  String get actPoolScrubCheck => '存储池数据校验 (Scrub)';

  @override
  String get actCreateStoragePool => '创建存储池';

  @override
  String get actReplaceFaultyDrive => '更换故障硬盘';

  @override
  String get actImportExistingPool => '导入已有存储池';

  @override
  String get actWipeUnusedDrive => '擦除空闲硬盘';

  @override
  String get actInstallApp => '安装应用';

  @override
  String get actUpgradeApp => '升级应用';

  @override
  String get actStartApp => '启动应用';

  @override
  String get actStopApp => '停止应用';

  @override
  String get actDeleteApp => '卸载应用';

  @override
  String get actSyncOfficialCatalog => '同步官方应用目录';

  @override
  String get actCloudSyncTask => '执行云同步任务';

  @override
  String get actZfsReplicationTask => '执行 ZFS 复制任务';

  @override
  String get actTruenasSystemUpdate => 'TrueNAS 系统升级';

  @override
  String get actExportConfigBackup => '导出系统配置备份';

  @override
  String get actRestoreConfigBackup => '恢复系统配置备份';

  @override
  String get actStartVirtualMachine => '启动虚拟机';

  @override
  String get actStopVirtualMachine => '停止虚拟机';

  @override
  String get actBulkBackgroundOperation => '批量后台操作';

  @override
  String get actSystemJob => '系统任务';

  @override
  String actAbortJob(String p0) {
    return '中止后台任务 #$p0？';
  }

  @override
  String actSendAbortSignalToTruenas(String p0) {
    return '将向 TrueNAS 发送中止信号（「$p0」）。正在进行的数据操作可能被中断。';
  }

  @override
  String get actJustNow => '刚刚';

  @override
  String actMAgo(String p0) {
    return '$p0 分钟前';
  }

  @override
  String actHAgo(String p0) {
    return '$p0 小时前';
  }

  @override
  String actDAgo(String p0) {
    return '$p0 天前';
  }

  @override
  String get actActivityCenter => '活动中心';

  @override
  String get actLiveTruenasSystemAlertsWith =>
      '实时同步 TrueNAS 系统告警，支持一键跳转到对应页面核查';

  @override
  String get actLiveProgressForScrubBackup => '实时追踪校验、备份、应用部署与系统升级进度';

  @override
  String get actDismissAll => '全部忽略';

  @override
  String get actRefresh => '刷新';

  @override
  String actAlerts(String p0) {
    return '告警 ($p0)';
  }

  @override
  String actJobsActive(String p0) {
    return '任务 ($p0 进行中)';
  }

  @override
  String get actJobs => '后台任务';

  @override
  String actCritical(String p0) {
    return '严重 ($p0)';
  }

  @override
  String actNotice(String p0) {
    return '提醒 ($p0)';
  }

  @override
  String get actNoActiveAlertsToReview => '当前没有需要处理的活跃告警。';

  @override
  String actFailed(String p0) {
    return '失败 ($p0)';
  }

  @override
  String get actNoMatchingTruenasBackgroundJobs => '当前没有符合条件的 TrueNAS 后台任务。';

  @override
  String get actAbort => '中止';

  @override
  String get actHideJson => '收起详情';

  @override
  String get actInspectJobJson => '查看任务详情 (JSON)';

  @override
  String get alrtActivityCenterAlertsJobs => '活动中心（告警与后台任务）';

  @override
  String get alrtBackgroundJobsQueue => '后台任务队列';

  @override
  String get alrtSystemAlerts => '系统告警中心';

  @override
  String get bnrNetworkChangesPermanentlySaved => '网络更改已永久固化生效';

  @override
  String bnrCheckInFailed(String p0) {
    return '固化失败：$p0';
  }

  @override
  String get bnrRolledBackToPreviousNetwork => '已回滚并恢复先前网络配置';

  @override
  String bnrRollbackFailed(String p0) {
    return '回滚失败：$p0';
  }

  @override
  String bnrNetworkAntiLockoutTestS(String p0) {
    return '网络防失联测试中 · 还剩 $p0 秒自动回滚';
  }

  @override
  String get bnrRollback => '立即回滚';

  @override
  String get bnrKeepChanges => '保持更改';

  @override
  String get appEdInvalidComposeYaml =>
      'YAML 格式无效，请检查缩进以及 services / include 节点。';

  @override
  String get appEdHighRiskFindingsDetectedAcknowledge =>
      '检测到高危配置项，请先勾选下方安全确认框。';

  @override
  String appEdEditCompose(String p0) {
    return '编辑 Compose 配置：$p0';
  }

  @override
  String appEdAppConfiguration(String p0) {
    return '应用运行配置：$p0';
  }

  @override
  String get appEdLoadedViaOfficialAppConfig => '读取自当前应用配置 · 保存前将展示变更确认清单';

  @override
  String get appEdLiveOfficialCatalogConfigurationSnapshot =>
      '官方目录应用实时配置透视（敏感密码已自动脱敏）';

  @override
  String get appEdEditFullFormInTruenas => '在 TrueNAS 编辑完整表单';

  @override
  String get appEdReadOnlyView => '只读模式（仅查看）';

  @override
  String get appEdPreviewUpdate => '预览并应用更新';

  @override
  String get appEdLoadingLiveConfiguration => '正在读取当前配置…';

  @override
  String get appEdReLint => '重新体检';

  @override
  String get appEdCopiedComposeYaml => '已复制 Compose YAML';

  @override
  String appEdDetectedDockerComposeIncludeExternal(String p0) {
    return '已识别 Docker Compose include 语法（引用 $p0 个外部文件）：PoolDeck 将原样保留 include 配置；外部文件内定义的服务需在对应宿主机文件中检查。';
  }

  @override
  String appEdSecurityLinterFindingSIncl(String p0) {
    return '安全体检发现 $p0 项风险（含高危项）';
  }

  @override
  String appEdSecurityLinterAdvisories(String p0) {
    return '安全体检提示 ($p0 项建议关注)';
  }

  @override
  String get appEdIUnderstandTheHighRisk => '我已知晓上述高危容器权限风险并确认应用更新';

  @override
  String get appEdOfficialCatalogAppsUseTruenas =>
      '官方目录应用采用 TrueNAS 复杂动态表单结构。下方已实时拉取当前运行配置（密码/密钥自动掩码）；如需调整端口或附加存储，可点击下方按钮直达 TrueNAS 官方编辑页，或在应用卡片点「转 Compose」后在此直接编辑 YAML。';

  @override
  String get appEdNoConfigurationEntriesReturned => '未返回可展示的配置项。';

  @override
  String appEdNestedKeys(String p0) {
    return '$p0 项子参数';
  }

  @override
  String appEdItems(String p0) {
    return '$p0 条记录';
  }

  @override
  String get appEdCopiedMaskedConfigJson => '已复制脱敏配置 JSON';

  @override
  String get appEdCopyMaskedJson => '复制完整脱敏 JSON';

  @override
  String get uiJsonPayloadPreview => 'JSON 详细预览';

  @override
  String uiLines(String p0) {
    return '$p0 行';
  }

  @override
  String get uiExpandFullscreen => '放大查看';

  @override
  String get uiCopied => '已复制';

  @override
  String get uiCopyFormattedJson => '复制格式化 JSON';

  @override
  String get catInInstalledViaTheOfficialTruenas =>
      '已通过 TrueNAS 官方应用商店完成安装，后续可直接享有官方一键升级与版本回滚。';

  @override
  String catInInstallOfficialApp(String p0) {
    return '安装官方应用：$p0';
  }

  @override
  String get catInCouldNotLoadOfficialTruenas =>
      '暂未能从 TrueNAS 读取官方应用表单（可能尚未同步官方目录或 NAS 处于离线内网）。';

  @override
  String get catInRetry => '重试读取';

  @override
  String get catInUseOfflineComposeFallback => '改用内置 Compose 离线安装';

  @override
  String get catInThisOfficialAppRequiresAdvanced =>
      '该官方应用包含高级条件配置项，建议直达 TrueNAS 原生安装页完成配置：';

  @override
  String get catInOpenNativeTruenasInstallPage => '直达 TrueNAS 原生安装页';

  @override
  String get catInGenerateStrongSecret => '重新生成强密码';

  @override
  String get catInAdditionalStorageMountsMediaData => '附加存储挂载（媒体库 / 资料目录）';

  @override
  String get catInAddMount => '添加挂载';

  @override
  String get catInClickAddMountToAttach =>
      '如需将电影、照片或下载共享空间挂载进容器（如 /media），点击「添加挂载」即可配置。';

  @override
  String get catInContainerMountPath => '容器内挂载路径';

  @override
  String get catInRemoveMount => '移除此挂载';

  @override
  String get catInHostSpaceDatasetPath => '宿主机共享空间 / 数据集路径';

  @override
  String get catInDoNotMount => '暂不挂载';

  @override
  String get catInReadOnlyMountKeepsExisting => '只读挂载（不修改目录权限，适合影音/归档资料库）';

  @override
  String catInStorage(String p0) {
    return '存储挂载：$p0';
  }

  @override
  String catInSharedSpace(String p0) {
    return '存放数据的共享空间（$p0）';
  }

  @override
  String get catInWritableSpacesReceiveMergePreserving =>
      '选择可写空间将自动无损授予 apps (UID 568) 读写权限；受保护复杂 ACL 目录已自动锁定';

  @override
  String get catInPickASharedSpaceFor => '选择已有共享空间即可安全存放数据；受保护目录已自动锁定防误改';

  @override
  String get catInTruenasManagedVolumeIxvolume => 'TrueNAS 自动管理卷 (ixVolume)';

  @override
  String get catInAutomaticSystemStorageRecommended => '由系统自动管理数据目录（推荐）';

  @override
  String get catInPassthroughIgpuGpuHardwareTranscoding => '直通核显 / GPU 硬件转码';

  @override
  String get catInEnableHardwareAccelerationRecommended =>
      '开启硬件加速（推荐，影音/相册更流畅）';

  @override
  String get catInWebuiPort => 'Web 访问端口';

  @override
  String catInDefaultPortIsInUse(String p0, String p1) {
    return '默认端口 $p0 已被占用，已自动避让为 $p1';
  }

  @override
  String get catInTimezoneTz => '时区 (TZ)';

  @override
  String get catInAdvancedParameters => '高级参数';

  @override
  String get catInExtraMountsTimezoneOptionalSettings =>
      '附加目录挂载、时区及可选配置（默认已自动预设）';

  @override
  String get psWizMirrorRedundancy => '双盘镜像冗余';

  @override
  String get psWiz1DriveTolerance => '容忍 1 块盘损坏';

  @override
  String get psWiz2DriveTolerance => '容忍 2 块盘损坏';

  @override
  String get psWizNoRedundancy => '无冗余扩容';

  @override
  String psWizSwitchToOptimalZeroWaste(String p0, String p1, String p2) {
    return '一键切换最优零浪费方案（仅选 $p0 块同容量盘 • $p1 • 可用 $p2）';
  }

  @override
  String get psWizAllSsdNvmePoolDetected =>
      '检测到全 SSD/NVMe 盘：建池后自动开启 ZFS Auto-TRIM 优化（推荐）';

  @override
  String get psWizCreatingAPoolErasesExisting =>
      '创建存储池将清空所选硬盘上的全部旧数据，下一步将提供最终红框确认与完整命令预览。';

  @override
  String psWizWayMirrorCopies1Drive(String p0) {
    return '多盘全镜像（$p0 副本，仅 1 盘容量）';
  }

  @override
  String psWizAllDrivesStoreIdenticalCopies(String p0, String p1) {
    return '全部 $p0 块硬盘保存同一份完整数据（允许坏 $p1 块盘），但可用空间仅等于最小单盘容量（非 RAID10）。';
  }

  @override
  String psWizFree(String p0, String p1) {
    return '$p0（$p1 可用）';
  }

  @override
  String get psWizUseLettersNumbersHyphensOr =>
      '仅支持英文字母、数字、连字符 (-) 和下划线 (_)，中文可写在下方备注中';

  @override
  String get psWizTipTruenasDisablesSmbLogin =>
      '温馨提示：TrueNAS 管理员（truenas_admin）默认禁止登录 SMB 共享，建议先创建一个家庭日常账号（如 xiaoming）用来在手机和电脑挂载文件夹。';

  @override
  String get psWizUse232LowercaseAscii => '请使用小写英文字母与数字（2-32 位）';

  @override
  String get psWizPasswordMustBeAtLeast => '密码至少 4 位';

  @override
  String get psWizCreateGrantReadWrite => '创建并自动授予读写权限';

  @override
  String get psWizUseLowercaseAsciiLettersDigits =>
      '仅支持小写英文字母、数字、下划线或短横线（如 xiaoming），不可含中文或空格；中文请填在下方「称呼 / 昵称」。';

  @override
  String get psWizPleaseEnterAValidLogin => '请输入英文登录名。';

  @override
  String get psWizPleaseEnterTheMemberDisplay => '请输入成员显示姓名。';

  @override
  String get psWizPasswordsDoNotMatch => '两次输入的密码不一致，请重新核对。';

  @override
  String psWizCreateFamilyMember(String p0) {
    return '添加家庭成员账号：$p0';
  }

  @override
  String psWizCreatesALocalSmbEnabled(String p0) {
    return '将在 TrueNAS 上创建一个本地 SMB 文件共享账号（登录名：$p0），密码已脱敏隐藏，不赋予系统管理员权限。';
  }

  @override
  String psWizCreateLocalSmbUser(String p0, String p1) {
    return '创建本地 SMB 用户 $p0（$p1）';
  }

  @override
  String get psWizEGAlexLowercaseAscii => '例如：xiaoming（仅小写英文/数字）';

  @override
  String get psWizEGAlexChen => '例如：小明（支持中文）';

  @override
  String get psWizConfirmPassword => '确认密码';

  @override
  String bayFree(String p0) {
    return '余 $p0';
  }

  @override
  String bayResilvering(String p0) {
    return '正在重建数据 (Resilver) • $p0%';
  }

  @override
  String bayDriveCrit(String p0) {
    return '$p0 盘故障';
  }

  @override
  String bayDriveWarn(String p0) {
    return '$p0 盘预警';
  }

  @override
  String bayDrives(String p0) {
    return '$p0 盘';
  }

  @override
  String bayCritical(String p0) {
    return '$p0 故障';
  }

  @override
  String bayWarn(String p0) {
    return '$p0 预警';
  }

  @override
  String get bay0Errors => '0 错误';

  @override
  String bayPeakC(String p0) {
    return '最高 $p0°C';
  }

  @override
  String bayD(String p0) {
    return '每 $p0 天';
  }

  @override
  String get bayScrubNow => '立即校验 (Scrub)';

  @override
  String get bayCheckHealth => '检查数据健康';

  @override
  String get bayProtectedByReadOnlyGuardrail =>
      '此存储池受只读安全护栏保护；仅建议查看计划或在原版 TrueNAS 维护';

  @override
  String get bayScrubTrim => '维护 / TRIM / 计划';

  @override
  String get bayMaintenance => '维护计划';

  @override
  String get bayDataVdevsData => '数据盘位 (DATA)';

  @override
  String get bayDataDrives => '主力数据盘';

  @override
  String get bayMetadataVdevSpecial => '元数据加速盘 (SPECIAL)';

  @override
  String get bayMetadataDrives => '元数据加速盘';

  @override
  String get bayDedupVdevDedup => '去重表盘 (DEDUP)';

  @override
  String get bayReadCacheL2arc => '读缓存盘 (L2ARC)';

  @override
  String get bayWriteLogSlog => '写日志加速盘 (SLOG)';

  @override
  String get bayHotSparesSpare => '热备盘 (SPARE)';

  @override
  String bayDriveBays(String p0) {
    return '盘位阵列 ($p0 盘)';
  }

  @override
  String get bayBays => '盘位';

  @override
  String get bayIssues => '异常优先';

  @override
  String get bayTemp => '温度降序';

  @override
  String get bayNvmeNoSensor => 'NVMe 盘 · 无传感器';

  @override
  String get bayNoSensor => '无传感器读数';

  @override
  String get bayExportedZfsPoolDrive => '旧池待擦除盘';

  @override
  String get bayUnusedStandbyDrive => '空闲待用盘';

  @override
  String bayExportedPool(String p0) {
    return '含旧池签名 ($p0)';
  }

  @override
  String get bayUnassigned => '待分配';

  @override
  String get bayAlwaysOnNoSpindown => '常开（不自动休眠）';

  @override
  String bayStandbyAfterMin(String p0) {
    return '空闲 $p0 分钟后休眠';
  }

  @override
  String get bayDisabledMaxPerformance => '关闭（最高性能）';

  @override
  String get baySolidStateNoSpindle => '固态闪存（无机械马达）';

  @override
  String bayDriveHardwareDetails(String p0) {
    return '硬盘硬件详情：$p0';
  }

  @override
  String get bayVdevRole => '盘位角色';

  @override
  String get bayZfsStatus => '运行状态';

  @override
  String get bayModel => '硬盘型号';

  @override
  String get bayFullSerial => '完整序列号';

  @override
  String get bayMediaBus => '介质与总线';

  @override
  String get baySpindleRpm => '标称转速';

  @override
  String get bayCapacity => '物理容量';

  @override
  String get bayTemperature => '当前温度';

  @override
  String bayCWarnCCritC(String p0, String p1, String p2) {
    return '$p0°C（预警 ≥$p1°C · 高危 ≥$p2°C）';
  }

  @override
  String get bayNA => '暂无传感器读数';

  @override
  String get bayZfsIOErrors => 'I/O 校验错误';

  @override
  String get bayPowerBusPolicy => '电源与总线策略';

  @override
  String get bayTransferMode => '传输模式';

  @override
  String get bayHddStandby => '待机休眠';

  @override
  String get bayAdvPowerMgmt => '高级电源管理';

  @override
  String get bay24HourThermalTelemetry => '24 小时温控统计';

  @override
  String get bay24hMin => '24h 最低';

  @override
  String get bay24hAvg => '24h 均值';

  @override
  String get bay24hPeak => '24h 峰值';

  @override
  String get bayFetching24hTemperatureHistory => '正在读取 24 小时温度趋势…';

  @override
  String get bayNo24hTemperatureAggregateRecorded =>
      '暂无 24 小时温度区间记录（虚拟盘、USB 盘或刚开机设备可能未产出温控采样）。';

  @override
  String bayNativeDiskHealth(String p0) {
    return '原生硬盘健康遥测 · $p0';
  }

  @override
  String get bayAggregatedFromOfficialTruenasTelemetry =>
      '以上汇总自 TrueNAS 原生遥测（ZFS 校验错误、24 小时温度区间与系统 SMART/硬件告警）。如需查看通电小时数、05/C5/C6 坏道明细或 NVMe 剩余寿命曲线，可配合「定时 SMART 自检」或在应用中心部署 Scrutiny。';

  @override
  String get bayAdvancedMaintenance => '高级维护';

  @override
  String get bayOnlyNeededWhenRepurposingDrives => '仅在准备重用旧盘或清理残留分区表时使用';

  @override
  String get bayQuickWipeClearsPartitionTables =>
      '快速擦除会清空该空闲盘的分区表与旧池签名，随后即可纳入新建存储池。执行前仍需经过操作确认清单。';

  @override
  String get bayQuickWipeUnusedDrive => '快速擦除此空闲盘（清除分区/旧签名）';

  @override
  String bayOldZfsPoolWipeFirst(String p0) {
    return '旧 ZFS 池（$p0）· 需先擦除';
  }

  @override
  String get bayWipeOldPool => '擦除旧池签名';

  @override
  String baySavedPowerLabelSettingsFor(String p0) {
    return '硬盘 $p0 的休眠与备注设置已保存。';
  }

  @override
  String get bayPowerStandbyBayLabel => '电源、休眠与盘位备注设置';

  @override
  String bayStandbyApm(String p0, String p1) {
    return '待机：$p0 · APM：$p1';
  }

  @override
  String get bayDriveDescriptionBayLabel => '盘位备注（如 前置第 2 槽）';

  @override
  String get bayHddStandbyTimer => '机械盘休眠时间 (HDD Standby)';

  @override
  String get bayAlwaysOnRecommended => '常转不休眠（推荐，防频繁启停）';

  @override
  String bayAfterMin(String p0) {
    return '$p0 分钟后休眠';
  }

  @override
  String get bayAdvancedPowerManagementApm => '高级电源管理 (APM)';

  @override
  String get bayDisabledDefault => '禁用 (默认)';

  @override
  String get bayPreviewSave => '预览并保存';

  @override
  String get uiScrollDownForMoreOptions => '向下滚动查看更多选项';

  @override
  String pdUiDelete(String p0) {
    return '删除服务器「$p0」？';
  }

  @override
  String get pdUiRemovesThisSavedServerProfile =>
      '将从本机移除此服务器连接档案、保存的凭据、受信任 TLS 证书指纹与本地卡片记忆（不会改动 TrueNAS 主机上的任何数据）。';

  @override
  String get pdUiReadyToSetUpYour => '新 NAS 待初始化：请先创建存储池';

  @override
  String get pdUiFollowThe3StepSetup => '按下方 3 步快速引导，几分钟即可安全上线家庭存储空间。';

  @override
  String pdUiDriveSReportedSmartOr(String p0) {
    return '$p0 块硬盘存在 SMART 或温度预警，建议前往存储页核查';
  }

  @override
  String pdUiDriveSReportedCriticalSmart(String p0) {
    return '$p0 块硬盘检测到严重 SMART/硬件异常，请立即核查并备份数据';
  }

  @override
  String pdUiViewAlertS(String p0) {
    return '查看 $p0 条告警';
  }

  @override
  String pdUiSeeingThisOnceOnYour(String p0) {
    return '$p0\n首次在自家局域网连上新 NAS 出现此提示完全正常（类似第一次配对蓝牙设备）。';
  }

  @override
  String get pdUiExpiredCertificateNoticeTruenasBuilt =>
      '证书已过期提醒：TrueNAS 默认内置自签名证书到期后不会自动续签。只要确认为您本人的 NAS，点击信任指纹后仍可正常加密直连（也建议抽空在 TrueNAS 后台续签）。';

  @override
  String get pdUiSubject => '证书主体';

  @override
  String get pdUiIssuer => '签发方';

  @override
  String get pdUiValid => '有效期';

  @override
  String get pdUiPreviouslyTrustedFingerprintSha256 => '之前信任的旧指纹 (SHA-256)';

  @override
  String get pdUiPresentedNewFingerprintSha256 => '当前收到的新指纹 (SHA-256)';

  @override
  String get pdUiDestructiveActionThisOperationErases =>
      '高危操作警告：此操作会删除、覆写或中断数据/服务，执行后不可撤销！';

  @override
  String get pdUiCopyAll => '复制全部';

  @override
  String get pdUiDestructive => '高危';

  @override
  String get pdUiIUnderstandTheDestructiveImpact => '我已知晓上述高危影响，确认立即执行';

  @override
  String pdUiTypeToConfirm(String p0) {
    return '请输入 \"$p0\" 以确认高危操作';
  }

  @override
  String get pdUiWaitingForTruenasMiddleware => '正在等待 TrueNAS 后台任务响应…';

  @override
  String get pdUiOk => '确定';

  @override
  String get pdUi3StepQuickSetupGuide => '新手 0→1 三步上手指南';

  @override
  String pdUi3CompletedFinishTheseSteps(String p0) {
    return '已完成 $p0 / 3 步 • 按顺序完成即可全家人连上 NAS';
  }

  @override
  String get pdUiDismiss => '不再提示';

  @override
  String get pdUiFreshNasDetectedCurrentlyIn => '检测到新装空机，当前处于只读巡检保护模式';

  @override
  String get pdUiUnlockFullManagement => '切换到完整管理并开始建池';

  @override
  String get pdUiCreateAProtectedStoragePool => '创建受保护的存储池';

  @override
  String get pdUiGroupUnusedDrivesWithDrive => '将空闲硬盘组成冗余阵列，坏盘也不丢照片与资料。';

  @override
  String get pdUiCreatePool => '去建池';

  @override
  String get pdUiAddAFamilySmbAccount => '添加家庭日常 SMB 账号';

  @override
  String get pdUiTruenasDisablesSmbLoginFor =>
      'TrueNAS 管理员默认不可连文件共享，给家人创建专属读写账号。';

  @override
  String get pdUiAddMember => '添加成员';

  @override
  String get pdUiCreateYourFirstSharedSpace => '创建首个家庭共享空间';

  @override
  String get pdUiCreateAFolderAssignPermissions =>
      '一站式建文件夹、配权限并发布电脑/手机可直接访问的 SMB 共享。';

  @override
  String get pdUiCreateSpace => '新建空间';

  @override
  String pdUiTruenasIsOlderThanThe(String p0) {
    return '当前 TrueNAS 版本（$p0）低于推荐的 25.10，部分功能可能受限或不可用，建议升级系统。';
  }

  @override
  String get pdUiOsKeychainUnavailableRunningIn =>
      '系统密钥链不可用，当前为临时内存会话（已禁止生成退出后无法解密的本地加密备份）';

  @override
  String pdUiConnectionInterruptedReconnectingAttempt5(String p0) {
    return '连接中断，正在自动重连（第 $p0/5 次）…当前页数据已保留';
  }

  @override
  String get pdUiUntrustedTlsCertificateEncounteredDuring =>
      '自动切换通道时遇到未信任的 TLS 证书，请核验指纹后继续重连';

  @override
  String get pdUi2faSessionDisconnectedReturnTo =>
      '2FA 会话已断开，需重新输入动态验证码，请返回登录页重新连接';

  @override
  String get pdUiDisconnectedFromTruenasReturnTo =>
      '与 TrueNAS 的连接已断开且需重新认证，请返回登录页重新连接';

  @override
  String get pdUiDisconnectedFromTruenasDisplayingCached =>
      '与 TrueNAS 的连接已断开，当前显示离线缓存数据';

  @override
  String get pdUiVerifyCert => '验证证书';

  @override
  String get pdUiRetryNow => '立即重试';

  @override
  String get pdUiSignOut => '返回登录';

  @override
  String get uiSwitchOrDisconnectServer => '切换或管理服务器';

  @override
  String get uiAddServer => '新建连接';

  @override
  String get uiDisconnect => '断开连接';

  @override
  String get uiCurrentlyConnected => '当前已连接';

  @override
  String get uiLocalDemoSandbox => '本地内置模拟环境';

  @override
  String get uiEditConnection => '编辑当前服务器连接信息';

  @override
  String get uiHostPowerControl => '当前主机电源控制';

  @override
  String get uiRebootNas => '重启 NAS';

  @override
  String get uiShutDownNas => '安全关机';

  @override
  String uiOtherSavedServers(String p0) {
    return '其他已保存的服务器 ($p0)';
  }

  @override
  String get uiNoOtherSavedServersYet => '暂无其他已保存的服务器，可点击下方「新建连接」添加更多 TrueNAS。';

  @override
  String get uiEditServer => '编辑连接信息';

  @override
  String fbrFileExceedsInlinePreviewLimit(String p0) {
    return '文件超过在线预览上限（$p0），请直接点击下载按钮保存到本机查看。';
  }

  @override
  String fbrLoadingPreview(String p0) {
    return '正在安全加载预览：$p0…';
  }

  @override
  String get fbrUnableToDecodeImageDownload => '图片格式无法解码，请下载查看。';

  @override
  String get fbrSaveLocally => '保存到本机';

  @override
  String get fbrCopiedTextToClipboard => '已复制文本内容';

  @override
  String fbrDownloading(String p0) {
    return '正在下载：$p0…';
  }

  @override
  String fbrSavedCleanly(String p0) {
    return '已保存「$p0」到你选择的目录';
  }

  @override
  String get fbrSaveFileLocally => '保存文件到本机';

  @override
  String get fbrDestinationPath => '目标保存路径';

  @override
  String get fbrSave => '保存';

  @override
  String fbrSavedTo(String p0) {
    return '已保存到 $p0';
  }

  @override
  String get fbrCreatingFolder => '正在创建文件夹…';

  @override
  String get fbrFileExceedsThe50Mb =>
      '所选文件超过 50 MB 轻量上传上限，大文件建议直接使用电脑 SMB 共享或 FileBrowser。';

  @override
  String get fbrUploadFile50Mb => '上传文件到当前目录（≤ 50 MB）';

  @override
  String get fbrLocalFilePath => '本机文件路径';

  @override
  String get fbrPathToFileTxt => '例如：/home/user/photo.jpg';

  @override
  String get fbrUpload => '开始上传';

  @override
  String get fbrLocalFileNotFound => '找不到指定的本机文件。';

  @override
  String fbrUploading(String p0) {
    return '正在上传：$p0…';
  }

  @override
  String fbrUploaded(String p0) {
    return '已上传「$p0」';
  }

  @override
  String fbrBrowseFiles(String p0) {
    return '浏览文件：$p0';
  }

  @override
  String get fbrNewFolder => '新建文件夹';

  @override
  String get fbrQuickViewerUploaderPreviewDownload =>
      '轻量文件速览与上传（看图/看文本/下载/新建目录/≤50MB 上传，不改原生 ACL）。说明：TrueNAS 官方接口刻意未提供远程改名与删除，批量删改或传大视频可前往「应用」安装 FileBrowser，或使用下方电脑 SMB 挂载卡片。';

  @override
  String get fbrReadOnlySafeModeBrowse =>
      '只读安全模式：支持浏览、在线看图/文本预览与下载保存，不修改任何文件或原生 ACL（TrueNAS 官方接口同样不暴露远程删除）。';

  @override
  String get fbrOpenFilebrowser => '打开 FileBrowser（完整删改/大文件）';

  @override
  String get fbrSmbMountGuide => '查看 SMB 挂载卡片（传大视频/删改）';

  @override
  String get fbrUpOneLevel => '返回上一级';

  @override
  String get fbrFolderFilter => '当前目录筛选';

  @override
  String get fbrTruesearchIndex => 'TrueSearch 全盘索引';

  @override
  String fbrIndexed(String p0) {
    return '索引就绪 ($p0)';
  }

  @override
  String get fbrSearchIndex => '立即检索';

  @override
  String get fbrSearchRecursivelyAcrossSubdirectoriesVia =>
      '输入关键词递归搜索此共享下所有子目录（TrueSearch）…';

  @override
  String get fbrFilterFilesInThisFolder => '筛选当前目录下的文件或文件夹…';

  @override
  String get fbrEnterAFilenameKeywordTo => '输入文件名关键词即可跨子目录秒级搜索';

  @override
  String get fbrNoMatchingFiles => '没有匹配的文件';

  @override
  String get fbrThisFolderIsEmpty => '此文件夹当前为空';

  @override
  String get fbrFolder => '文件夹';

  @override
  String get fbrTapToPreview => '点击在线预览';

  @override
  String get fbrDownloadFile => '下载到本机';

  @override
  String get fbrEnterAValidFolderName => '请输入合法的文件夹名称（不能包含 / 或 ..）';

  @override
  String get fbrFolderName => '文件夹名称';

  @override
  String get fbrCreate => '创建';

  @override
  String get mntPathMustStartWithMnt => '路径必须以 /mnt/<存储池>/ 开头且不得包含 \"..\"';

  @override
  String get mntThisPathBelongsToA =>
      '该路径属于「只读安全保护」数据集（含复杂原生 ACL），已禁止自动改权；请改选可写空间或勾选只读挂载。';

  @override
  String mntProtectedAutoAclDisabled(String p0) {
    return '$p0（只读安全保护 · 禁止自动改权）';
  }

  @override
  String get mntCustomMntDatasetPath => '手动输入 /mnt/ 非共享数据集路径…';

  @override
  String get mntHostAbsolutePath => '宿主机绝对路径';

  @override
  String get mntReadOnlyMountKeepsExisting => '只读挂载：保持该受保护路径的原有 ACL 权限不变。';

  @override
  String get plsConfigureAutoRefreshRate => '调整自动刷新频率';

  @override
  String get plsRefreshAllNow => '立即刷新全部状态';

  @override
  String get plsCpuActivity => 'CPU 实时负载';

  @override
  String plsLoad(String p0) {
    return '负载 $p0';
  }

  @override
  String get plsMemoryAppsZfsArcFree => '内存分布 (系统/应用 · ZFS ARC · 空闲)';

  @override
  String plsSystemApps(String p0) {
    return '系统/应用 $p0';
  }

  @override
  String plsFree(String p0) {
    return '空闲 $p0';
  }

  @override
  String plsNic(String p0) {
    return '网卡 $p0';
  }

  @override
  String get plsNetwork => '实时网络';

  @override
  String get plsCores => '核';

  @override
  String get plsLastUpdated => '最近更新';

  @override
  String tmWizCapturedSnapshot(String p0) {
    return '已拍下快照「$p0」';
  }

  @override
  String get tmWizExposeTheClonedRecoveryFolder => '开启后可直接在电脑/手机挂载恢复目录，拷贝误删文件';

  @override
  String tmWizDeletedHistoricalSnapshotLiveFiles(String p0) {
    return '已删除历史快照「$p0」（当前文件未受影响）。';
  }

  @override
  String get tmWizThisDatasetIsReadOnly =>
      '该数据集处于只读保护状态：你可以随时浏览历史快照并使用「安全克隆恢复」（不影响原目录），快照策略修改与原地回滚已锁定。';

  @override
  String get tmWizSavePolicy => '保存策略';

  @override
  String tmWizDelta(String p0, String p1) {
    return '$p0  •  增量占用：$p1';
  }

  @override
  String get tmWizDelete => '删除快照';

  @override
  String get tmWizSwapSameBayOfflineFirst => '拔插原盘位（需先离线）';

  @override
  String get tmWizOnlineReplaceToSpareBay => '用机箱内空闲盘直接替换';

  @override
  String get tmWizOnlineReplaceKeepsTheAging =>
      '在线热替换模式：保持原盘在线参与数据重建，完成后会自动下线旧盘，整个过程冗余不断线。';

  @override
  String get tmWizYourFilesRemainAccessibleDuring =>
      '开始重建（Resilver）后，NAS 文件仍可正常读写；大容量硬盘重建通常需要数小时，期间切勿同时拔出其他硬盘，可在顶部「后台任务队列」实时查看进度。';

  @override
  String get modeSimple => '简洁模式';

  @override
  String get modePro => '专业模式';

  @override
  String get modeSwitchToPro => '切到专业模式';

  @override
  String get modeDismissTip => '不再提示';

  @override
  String modeViewingProSectionViaDirect(String p0) {
    return '您正通过快捷入口查看专业配置「$p0」（当前仍处于简洁模式）。';
  }

  @override
  String get modeEnableProMode => '常驻专业模式';

  @override
  String get deskAutoCare => '系统自动养护';

  @override
  String get deskChecking => '检测中…';

  @override
  String get deskAllReady => '全部就绪';

  @override
  String deskPending(String p0) {
    return '$p0 项待开启';
  }

  @override
  String get deskScrubTrimSmart => '校验 / TRIM / 定时体检';

  @override
  String get deskSecurityBackup => '安全体检与配置';

  @override
  String get desk21CheckAudit => '21 项安全基线';

  @override
  String get deskAuditConfigVault => '一键体检与配置备份';

  @override
  String get deskSharesApps => '共享与应用';

  @override
  String deskVmsActive(String p0, String p1) {
    return '$p0/$p1 虚拟机运行中';
  }

  @override
  String get deskManageSharedSpaces => '点击管理共享空间';

  @override
  String get deskTruenasOs => 'TrueNAS 系统';

  @override
  String deskUpdate(String p0) {
    return '可升级 $p0';
  }

  @override
  String get deskUpToDate => '版本最新';

  @override
  String get deskSafeBootEnvRollback => '升级自动建启动环境可回滚';

  @override
  String get deskBaysSmart => '管理盘位与 SMART';

  @override
  String deskUnusedDriveSReadyOpen(String p0) {
    return '检测到 $p0 块空闲硬盘，前往「存储」建池、扩容或导入旧池';
  }

  @override
  String get deskDedup => '去重盘';

  @override
  String get deskL2arc => 'L2ARC 读缓存';

  @override
  String get deskSlog => 'SLOG 写日志';

  @override
  String get deskExportedZfsPool => '旧池待擦除盘';

  @override
  String get deskUnusedStandby => '空闲待用盘';

  @override
  String get deskBootSystem => '系统 / 引导盘';

  @override
  String get deskIdle => '空闲';

  @override
  String get deskBoot => '系统';

  @override
  String deskDrives(String p0) {
    return '共 $p0 盘';
  }

  @override
  String deskCrit(String p0) {
    return '$p0 故障';
  }

  @override
  String deskHealthy(String p0) {
    return '$p0 正常';
  }

  @override
  String deskMaxC(String p0) {
    return '最高 $p0°C';
  }

  @override
  String deskWarn(String p0) {
    return '$p0 预警';
  }

  @override
  String deskOk(String p0, String p1) {
    return '$p0/$p1 正常';
  }

  @override
  String get deskDriveHealthMatrix => '全机硬盘健康点阵';

  @override
  String get deskOpenBaysSmart => '管理盘位与 SMART';

  @override
  String deskAppsVmsProtectionTasksActive(
    String p0,
    String p1,
    String p2,
    String p3,
    String p4,
  ) {
    return '$p0/$p1 应用运行中 · $p2/$p3 虚拟机 · $p4 项保护启用';
  }

  @override
  String get deskRunningAppsVms => '活跃应用与虚拟机';

  @override
  String deskAll(String p0) {
    return '全部 $p0 >';
  }

  @override
  String get deskNoRunningAppsOrVms => '暂无运行中的应用或虚拟机';

  @override
  String get deskExplore => '前往部署';

  @override
  String deskOn(String p0) {
    return '$p0 启用';
  }

  @override
  String get desk321Protection => '3-2-1 保护态势';

  @override
  String get deskManage => '管理 >';

  @override
  String get deskLocalSnapshots => '定期快照';

  @override
  String get deskCloudSyncRestic => '异地云备份';

  @override
  String get deskReplicationRsync => 'ZFS 复制 / Rsync';

  @override
  String get deskActiveWorkloads321 => '活跃工作负载与 3-2-1 保护';

  @override
  String get deskOpenAppsCenter => '前往应用中心';

  @override
  String get deskNoCredentialWasSavedFor =>
      '该服务器未保存登录凭据（仅本次会话），已自动回填地址与账号，请输入密码后点击连接；也可选择「钥匙串记住密码」。';

  @override
  String get deskBuiltInDemoSandbox => '零风险内置模拟环境';

  @override
  String get deskDeleteServer => '删除服务器档案';

  @override
  String get deskAutoReconnectLastServerOn => '启动时自动重连上次服务器';

  @override
  String get deskPoolsBays => '存储池与盘位';

  @override
  String get deskDatasetsZvols => '数据集与 ZVOL';

  @override
  String get deskBackupSync => '备份与同步';

  @override
  String get deskImportPool => '导入已有池';

  @override
  String deskDriveSCarryAnExisting(String p0) {
    return '检测到 $p0 块硬盘带有离线 ZFS 存储池，可直接无损导入上线，无需格式化。';
  }

  @override
  String get deskStorageAutoCareActiveScrub =>
      '存储自动养护运行中：月度数据校验、固态盘优化与定时硬盘体检均已就绪';

  @override
  String deskStorageAutoCareScheduledDisk(String p0) {
    return '存储自动养护与硬盘定期体检（还有 $p0 项推荐开启）';
  }

  @override
  String deskChild(String p0) {
    return '$p0 个子数据集';
  }

  @override
  String deskSubfolderShares(String p0) {
    return '$p0 个子目录共享';
  }

  @override
  String get deskInspectParentDataset => '查看父数据集详情';

  @override
  String deskSystemInternalDatasets(String p0) {
    return '系统内部数据集 ($p0)';
  }

  @override
  String get deskIxAppsSystemReadOnly => 'ix-apps / .system（只读保护，防误操作）';

  @override
  String deskSubfolder(String p0) {
    return '子目录 · $p0';
  }

  @override
  String get deskNoSharedSpacesYet => '暂未发现共享空间';

  @override
  String get deskUnlockDataset => '解锁加密卷';

  @override
  String deskOpenedShare(String p0) {
    return '已在系统文件管理器打开共享：$p0';
  }

  @override
  String get deskCouldNotLaunchOsSmb => '未能拉起系统文件管理器，请使用「家人连接卡片」手动连接。';

  @override
  String get deskBrowseFiles => '浏览文件';

  @override
  String get deskMoreActions => '更多操作';

  @override
  String get deskEditShare => '编辑共享设置';

  @override
  String get deskDatasetProperties => '数据集属性';

  @override
  String get deskDeleteSpace => '删除空间';

  @override
  String get deskSharePath => '共享路径：';

  @override
  String get deskParentDataset => '  •  归属数据集：';

  @override
  String get deskDataset => '数据集：';

  @override
  String get deskMountpoint => '  •  挂载路径：';

  @override
  String deskParentDatasetUsedAvailable(String p0, String p1) {
    return '归属数据集已用：$p0 • 可用空间：$p1';
  }

  @override
  String deskUsedAvailable(String p0, String p1) {
    return '已用空间：$p0 • 可用空间：$p1';
  }

  @override
  String deskSmbSharesHostedInThis(String p0) {
    return '此数据集下发布的全部 SMB 共享 ($p0)';
  }

  @override
  String get deskSubdirectorySmbShare => '子目录 SMB 共享说明';

  @override
  String deskThisSmbShareExportsSubfolder(String p0, String p1) {
    return '该共享指向数据集「$p1」内的子目录（$p0）。文件浏览、SMB 挂载和家庭连接卡片均直接定位此子目录；ZFS 快照与数据集级 ACL 权限归属于父数据集，为防误删同级数据已隐藏整数据集删除操作。';
  }

  @override
  String get deskOpenTruenasSmbSettings => '打开 TrueNAS SMB 共享设置';

  @override
  String get deskUserAccessPermissionsSmbAcl => '用户访问权限 (SMB ACL)';

  @override
  String get deskPermissionsSynced => '权限已同步';

  @override
  String get deskSharedFolders => '共享文件夹';

  @override
  String get deskNfsBlockS3 => 'NFS / 块存储 / S3';

  @override
  String get deskFamilyMembers => '家庭成员';

  @override
  String get deskSmbSettings => 'SMB 服务设置';

  @override
  String get deskNfsSettings => 'NFS 服务设置';

  @override
  String get deskWorkspaceMode => '界面工作模式';

  @override
  String get deskProModeAllTruenasAdmin =>
      '当前为「专业模式」：展示全部 TrueNAS 运维面板、底层参数与专家工具';

  @override
  String get deskSimpleModeCalmPlainLanguage =>
      '当前为「简洁模式」：聚焦大白话家用体验，低频专业运维按需展开';

  @override
  String get deskAlwaysPreviewLowRiskRpc => '低危操作也弹窗确认';

  @override
  String get deskWhenOffReversibleActionsRun =>
      '默认低危可逆操作快捷直执行（可在提示栏查看详情）；开启后所有修改均弹窗确认。';

  @override
  String get deskAutoRefreshFrequency => '面板自动刷新频率';

  @override
  String get deskLightPulseRefreshesCpuRam =>
      '轻脉搏仅更新 CPU、内存与网速（极低开销）；切后台时自动暂停省电。';

  @override
  String get deskScreenCaptureProtection => '隐私防截屏保护';

  @override
  String get deskBlockScreenshotsScreenRecordingAnd =>
      '开启后将禁止系统截屏/录屏并隐藏最近任务缩略图（默认关闭）';

  @override
  String get deskInspectOrClearSavedNas => '查看或清除本地保存的 NAS 档案与自签名证书指纹';

  @override
  String get deskResetAllCardFoldStates => '重置所有卡片折叠记忆';

  @override
  String get deskClearRememberedExpandCollapseStates =>
      '清除各服务器已记住的展开/折叠偏好，恢复清爽默认状态';

  @override
  String get deskAllCardFoldStatesHave => '已重置所有卡片折叠状态';

  @override
  String get deskProModeClickForSimple => '当前：专业模式（点击切回简洁模式）';

  @override
  String get deskSimpleModeClickForPro => '当前：简洁模式（点击开启专业模式）';

  @override
  String deskSearch(String p0) {
    return '速查 $p0';
  }

  @override
  String get deskWebui => '原版后台';

  @override
  String get mobAutoCare => '自动养护';

  @override
  String get mobReady => '已就绪';

  @override
  String get mobAudit => '安全体检';

  @override
  String get mob21Checks => '21 项基线';

  @override
  String get mobOfficialUpdateSafeRollback => '官方系统更新（可随时启动环境回滚）';

  @override
  String mobPreviewUpdate(String p0) {
    return '预览并升级至 $p0';
  }

  @override
  String get mobBaysSmart => '盘位与 SMART ›';

  @override
  String mobMaxC(String p0) {
    return ' · 最高 $p0°C';
  }

  @override
  String mobDrivesCritical(String p0, String p1, String p2) {
    return '全机 $p0 块硬盘 · $p1 故障$p2';
  }

  @override
  String mobDrivesOkWarn(String p0, String p1, String p2, String p3) {
    return '全机 $p0 块硬盘 · $p1 正常 · $p2 预警$p3';
  }

  @override
  String mobDrivesAllHealthy(String p0, String p1) {
    return '全机 $p0 块硬盘 · 全部健康$p1';
  }

  @override
  String mobUnusedDriveSManageIn(String p0) {
    return '$p0 块空闲硬盘可用，前往「存储」管理';
  }

  @override
  String get mobNoCredentialWasSavedFor =>
      '该服务器未保存登录凭据（仅本次会话），已自动回填地址与账号，请输入密码后连接；也可勾选「钥匙串记住密码」免重复输入。';

  @override
  String get mobDemo => '模拟';

  @override
  String get mobManageServer => '管理服务器';

  @override
  String get mobDeleteServer => '删除服务器';

  @override
  String get mobNoNasYetTryBuilt => '还没 TrueNAS？先体验内置模拟机';

  @override
  String get mobUnlock => '解锁加密卷';

  @override
  String get mobProperties => '属性';

  @override
  String mobSubfolderSmbShares(String p0) {
    return '子目录 SMB 共享 ($p0)';
  }

  @override
  String get mobEncryptedLocked => '已加密锁定 · 点击解锁';

  @override
  String mobSubfolderShareIn(String p0) {
    return '子目录共享 · 归属 $p0';
  }

  @override
  String mobParentUsed(String p0, String p1) {
    return '$p0 • 所属数据集已用 $p1';
  }

  @override
  String mobUsed(String p0, String p1) {
    return '已用 $p0 • $p1';
  }

  @override
  String get mobMore => '更多操作';

  @override
  String get mobSmb => 'SMB 共享';

  @override
  String get mobFolders => '共享文件夹';

  @override
  String get mobNfsS3 => 'NFS / S3';

  @override
  String get mobNfsBlock => 'NFS/块';

  @override
  String get mobUsers => '用户组';

  @override
  String get mobFamily => '家庭成员';

  @override
  String get mobEmailAlertsUpsAutoShutdown => '邮件告警通道与 UPS 自动关机';

  @override
  String get mobSecurityAuditVault => '安全体检与配置库';

  @override
  String get mob21CheckAuditOsConfig => '21 项安全体检与系统配置备份';

  @override
  String get mob2faTls => '2FA 与证书';

  @override
  String get mob2faTotpLoginTlsCertificates => '动态口令登录与 HTTPS 证书';

  @override
  String get mobNetworkStaticIp => '网络与静态 IP';

  @override
  String get mobStaticIpDns60sRollback => '静态 IP、DNS 与防失联回滚';

  @override
  String get mobStartStopConfigureServices => 'SMB / SSH / UPS 启停与配置';

  @override
  String get mobCronJobsScriptsBootEnvs => '定时任务、脚本与启动环境';

  @override
  String get mobGeneralKeysApi => '常规、密钥与诊断';

  @override
  String get mobTimezoneNtpApiKeysCompat => '时区、NTP、密钥与接口诊断';

  @override
  String get mobReadOnlySafetyLock => '只读安全保护锁';

  @override
  String get mobAlwaysPreviewLowRiskRpc => '低危操作也强制预览 RPC';

  @override
  String get mobWhenOffReversibleActionsRun => '默认低危可逆操作直接执行并提供详情入口。';

  @override
  String get mobPausesInBackgroundToSave => '切后台自动暂停省电，实时告警推送始终开启';

  @override
  String get mobSavedServersTrustedCertificatesTofu => '已保存的服务器与受信任证书';

  @override
  String get mobRestoreAllPoolShareApp => '恢复所有存储池、共享与应用卡片为默认折叠';

  @override
  String get mobAllCardFoldStatesHave => '已重置全部卡片折叠记忆';

  @override
  String get mobLanDirect => '局域网直连';

  @override
  String get mobRemoteTls => '远程加密';

  @override
  String get mobLocalSandbox => '本地模拟沙盒';

  @override
  String get mobOffline => '未连接';

  @override
  String get mobProModeTapForSimple => '当前专业模式（点击切回简洁模式）';

  @override
  String get mobSimpleModeTapForPro => '当前简洁模式（点击切到专业模式）';

  @override
  String get mobProMode => '专业模式';

  @override
  String get mobSimpleMode => '简洁模式';

  @override
  String get mobPro => '专业';

  @override
  String get mobSimple => '简洁';

  @override
  String get mobHome => '总览';

  @override
  String get mobPools => '存储池';

  @override
  String get mobDatasets => '数据集';

  @override
  String get mobProtection => '数据保护';

  @override
  String get mobBackup => '备份同步';

  @override
  String mobDriveSContainAnExisting(String p0) {
    return '检测到 $p0 块硬盘带有离线 ZFS 存储池，可直接无损导入上线。';
  }

  @override
  String get mobImport => '立即导入';

  @override
  String get mobManage => '查看 / 配置';

  @override
  String opsApiSchemaDriftGuardWrite(String p0) {
    return 'API 版本变动防误写保护（已自动置灰加锁 $p0 个接口）';
  }

  @override
  String opsBreakingSchemaDifferencesWereDetected(String p0) {
    return '本机运行的 $p0 与当前 PoolDeck 客户端存在破坏性接口参数变动，为防止向 NAS 发送异常参数，对应写入操作已自动置灰加锁：';
  }

  @override
  String get opsOpenNativeTruenasWebui => '前往原版 TrueNAS WebUI 操作';

  @override
  String get opsScanning => '检测中…';

  @override
  String get opsPending => '未核验';

  @override
  String opsLocked(String p0) {
    return '已锁定 $p0 项';
  }

  @override
  String get opsRoScopeOk => '可读接口兼容';

  @override
  String get opsCompatible => '全部兼容';

  @override
  String opsOkRbacHiddenLockedRead(String p0, String p1, String p2, String p3) {
    return '$p0 · 可读接口兼容 $p1 / 权限未开放 $p2 / 不兼容 $p3（受只读账号权限限制，非 API 不兼容）';
  }

  @override
  String opsOkNoticeLocked(String p0, String p1, String p2, String p3) {
    return '$p0 · 兼容 $p1 / 提醒 $p2 / 已加锁 $p3';
  }

  @override
  String get opsIntrospectsYourConnectedTruenasJson =>
      '连接后自动对比本机实时 JSON Schema，遇破坏性变更自动置灰加锁防误写';

  @override
  String get opsLiveTruenasApiCompatibilityMatrix =>
      '本机 API 版本兼容性自检 (core.get_methods)';

  @override
  String opsConnectedWithAReadOnly(String p0) {
    return '当前使用的是只读/受限权限账号，TrueNAS 的 core.get_methods 会按权限隐藏写接口。下方标为「权限未开放」的接口并非与 $p0 不兼容，仅受当前账号只读权限限制；切换完整管理员登录即可校验全部写接口。';
  }

  @override
  String opsRbac(String p0) {
    return '权限未开放 ($p0)';
  }

  @override
  String get opsReScanSchema => '重新核验本机 Schema';

  @override
  String opsLastScanError(String p0) {
    return '最近一次核验未完成：$p0';
  }

  @override
  String get opsNoMethodsMatchTheSelected => '当前筛选条件下无记录。';

  @override
  String opsTriggeredCronJob(String p0) {
    return '定时任务「$p0」已触发执行';
  }

  @override
  String opsDeletedCronJob(String p0) {
    return '已删除定时任务「$p0」';
  }

  @override
  String opsDeletedInitShutdownScript(String p0) {
    return '已删除开关机脚本「$p0」';
  }

  @override
  String opsSetAsNextBootEnvironment(String p0) {
    return '已将「$p0」设为下次重启生效的启动环境';
  }

  @override
  String opsLockedAgainstPruning(String p0) {
    return '已锁定保护启动环境「$p0」';
  }

  @override
  String opsUnlocked(String p0) {
    return '已取消锁定「$p0」';
  }

  @override
  String opsCloneBootEnvironment(String p0) {
    return '克隆启动环境「$p0」';
  }

  @override
  String get opsNewBootEnvironmentName => '新启动环境名称';

  @override
  String opsClonedBootEnvironment(String p0) {
    return '已克隆启动环境「$p0」';
  }

  @override
  String opsDeletedBootEnvironment(String p0) {
    return '已安全清理历史启动环境「$p0」';
  }

  @override
  String get opsStartedBootPoolIntegrityScrub =>
      '已启动系统盘 (boot-pool) Scrub 完整性校验';

  @override
  String get opsRetry => '重试';

  @override
  String opsCronJobs(String p0) {
    return '定时任务 $p0';
  }

  @override
  String opsInitScripts(String p0) {
    return '开关机脚本 $p0';
  }

  @override
  String opsBootEnvs(String p0) {
    return '启动环境 $p0';
  }

  @override
  String get opsRefreshAutomationBoot => '刷新自动化与启动环境';

  @override
  String get opsScheduledCronJobs => '定时任务 (Cron Jobs)';

  @override
  String opsJobSCustomCommandsRun(String p0) {
    return '共 $p0 条任务 · 支持自定义命令、立即测试执行与邮件静默';
  }

  @override
  String get opsNoCustomCronJobsConfigured => '暂无自定义定时任务。';

  @override
  String get opsPaused => '已停用';

  @override
  String get opsPauseCronJob => '停用定时任务';

  @override
  String get opsEnableCronJob => '启用定时任务';

  @override
  String get opsRunNow => '立即执行';

  @override
  String opsUser(String p0) {
    return '用户：$p0';
  }

  @override
  String get opsHideStdout => '静默标准输出';

  @override
  String get opsMailStdout => '发送标准输出邮件';

  @override
  String get opsAddCronJob => '新增定时任务';

  @override
  String get opsInitShutdownScripts => '开关机脚本 (Init / Shutdown Scripts)';

  @override
  String opsScriptSPreinitPostinitShutdown(String p0) {
    return '共 $p0 条 · 支持开机前 PREINIT / 开机后 POSTINIT / 关机前 SHUTDOWN';
  }

  @override
  String get opsNoInitOrShutdownScripts => '尚未配置开机或关机脚本（例如开启网卡 Wake-on-LAN）。';

  @override
  String get opsPreinit => '开机前 PREINIT';

  @override
  String get opsShutdown => '关机前 SHUTDOWN';

  @override
  String get opsPostinit => '开机后 POSTINIT';

  @override
  String opsTimeoutS(String p0) {
    return '超时 $p0 秒';
  }

  @override
  String get opsAddInitShutdownScript => '新增开关机脚本';

  @override
  String get opsBootEnvironmentsBootPool => '系统启动环境与启动盘 (Boot Environments)';

  @override
  String opsBootSnapshotSForInstant(String p0, String p1, String p2) {
    return '$p0 $p1 · 共 $p2 个系统快照，升级翻车一键回滚';
  }

  @override
  String get opsScrubBootPool => '立即校验启动盘 (Scrub)';

  @override
  String get opsActive => '当前运行';

  @override
  String get opsOnReboot => '下次启动';

  @override
  String get opsKept => '已锁定';

  @override
  String get opsHistory => '历史版本';

  @override
  String get opsActiveNow => '当前运行中 (Active)';

  @override
  String get opsNextReboot => '下次重启生效 (On Reboot)';

  @override
  String get opsProtectedKeep => '已锁定防清理 (Keep)';

  @override
  String get opsActivateOnReboot => '设为下次启动';

  @override
  String get opsUnlock => '取消锁定';

  @override
  String get opsKeepLock => '锁定防误删';

  @override
  String get opsClone => '克隆';

  @override
  String get opsDeleteHistoricalBootEnvironment => '删除该历史启动环境';

  @override
  String get opsActiveNextBootOrKept => '当前活动、下次启动或已锁定保护的启动环境严禁删除';

  @override
  String get opsCronJobSaved => '定时任务已保存';

  @override
  String get opsEditCronJob => '编辑定时任务';

  @override
  String get opsDescription => '任务说明';

  @override
  String get opsEGDailyCacheCleanup => '例如：每日清理临时缓存';

  @override
  String get opsShellCommand => '执行命令 (Shell Command)';

  @override
  String get opsCommandIsRequired => '请输入执行命令';

  @override
  String get opsRunAsUser => '执行用户';

  @override
  String get opsSchedulePresets => '大白话定时预设';

  @override
  String get opsHourly => '每小时';

  @override
  String get opsDaily0300 => '每天凌晨 03:00';

  @override
  String get opsSundays0200 => '每周日 02:00';

  @override
  String get opsMin => '分';

  @override
  String get opsHr => '时';

  @override
  String get opsDom => '日';

  @override
  String get opsMon => '月';

  @override
  String get opsDow => '周';

  @override
  String get opsCronJobEnabled => '启用此定时任务';

  @override
  String get opsHideStdoutAvoidAlertMail => '隐藏标准输出（避免邮件刷屏）';

  @override
  String get opsHideStderr => '隐藏标准错误输出';

  @override
  String get opsInitShutdownScriptSaved => '开关机脚本已保存';

  @override
  String get opsEditInitShutdownScript => '编辑开关机脚本';

  @override
  String get opsUsefulQuickTemplates => '常用实用一键模板';

  @override
  String get opsEnableWakeOnLanOn => '开机启用 Wake-on-LAN';

  @override
  String get opsEnableWakeOnLan => '开机自动启用网卡 Wake-on-LAN';

  @override
  String get opsTuneVmSwappiness10 => '开机降低 Swap 倾向';

  @override
  String get opsTriggerPhase => '触发时机 (When)';

  @override
  String get opsPreInitPreinit => '开机前 (PREINIT)';

  @override
  String get opsPostInitPostinit => '开机后 (POSTINIT)';

  @override
  String get opsShutdownShutdown => '关机前 (SHUTDOWN)';

  @override
  String get opsType => '类型 (Type)';

  @override
  String get opsCommandCommand => '单条命令 (COMMAND)';

  @override
  String get opsScriptFileScript => '脚本文件 (SCRIPT)';

  @override
  String get opsRequired => '请输入命令';

  @override
  String get opsScriptPath => '脚本绝对路径';

  @override
  String get opsComment => '备注说明';

  @override
  String get opsPleaseEnterAQuotaGreater => '请输入大于 0 的容量上限（GB）。';

  @override
  String opsUpdatedPropertiesFor(String p0) {
    return '数据集「$p0」属性已更新。';
  }

  @override
  String get opsPleaseEnterTheEncryptionPassphrase => '请输入加密口令或十六进制密钥。';

  @override
  String opsEncryptedDatasetUnlockedMounted(String p0) {
    return '加密数据集「$p0」已成功解锁并挂载！';
  }

  @override
  String opsEncryptedDatasetLocked(String p0) {
    return '加密数据集「$p0」已安全锁定卸载。';
  }

  @override
  String get opsUsed => '已用';

  @override
  String get opsAvail => '可用';

  @override
  String get opsEncryptedDatasetLockedUnlockRequired =>
      'ZFS 加密数据集已锁定（重启后需手动解锁）';

  @override
  String get opsEncryptedDatasetUnlocked => 'ZFS 加密数据集已解锁挂载';

  @override
  String get opsPassphrase => '口令解锁';

  @override
  String get opsHexKey => '64位密钥 (HEX)';

  @override
  String get opsEncryptionPassphrase => '输入解锁口令 (Passphrase)';

  @override
  String get ops64CharHexEncryptionKey => '输入 64 位十六进制密钥';

  @override
  String get opsAlsoUnlockChildDatasetsRecursively => '同时递归解锁子数据集';

  @override
  String get opsPreviewUnlock => '预览并解锁挂载';

  @override
  String get opsEncryptionKeyIsLoadedIn => '当前密钥已加载在 TrueNAS 内存中，共享与应用可正常访问。';

  @override
  String get opsLockUnmount => '安全锁定卸载';

  @override
  String get opsQuotaPerformanceTuning => '容量配额与性能调优';

  @override
  String get opsDescriptionComments => '备注说明 (Comments)';

  @override
  String get opsUnlimitedQuotaSharePoolFree => '不限制容量上限（共享整池剩余空间）';

  @override
  String get opsDatasetQuotaGb => '容量上限 (GB)';

  @override
  String get opsScenarioPresetsCompressionRecordsize => '场景一键调优预设（自动设置压缩与块大小）';

  @override
  String get opsGeneralLz4128k => '通用文件 (LZ4 · 128K)';

  @override
  String get opsMediaLz41m => '影音大文件 (LZ4 · 1M)';

  @override
  String get opsArchiveZstd128k => '高压缩冷备 (ZSTD · 128K)';

  @override
  String get opsDatabaseLz416k => '数据库随机读写 (LZ4 · 16K)';

  @override
  String get opsCompression => '压缩算法';

  @override
  String get opsRecordsize => '记录块大小 (Recordsize)';

  @override
  String get opsPreviewSaveDataset => '预览并保存数据集属性';

  @override
  String get opsEntered60sTestWindowClick =>
      '已进入 60 秒安全测试窗口：请确认连接正常后点击「保持更改」固化';

  @override
  String get opsGlobalNetworkSettingsUpdated => '全局网络设置已更新';

  @override
  String opsStagedRemovalOfTestChanges(String p0) {
    return '已将删除「$p0」加入暂存队列，请测试应用后生效';
  }

  @override
  String opsDeletedStaticRoute(String p0) {
    return '已删除静态路由 $p0';
  }

  @override
  String opsAntiLockoutCountdownSIs(String p0) {
    return '防失联安全测试窗口已置顶显示于窗口顶部（剩余 $p0 秒）。';
  }

  @override
  String get opsYouHaveStagedNetworkInterface => '您有尚未应用的网络接口草稿更改';

  @override
  String get opsChangesAreSafelyStagedWithout =>
      '更改已安全暂存，尚未中断当前网卡。请点击「测试应用更改」开启 60 秒自动回滚保护测试。';

  @override
  String get opsTestChanges60sAutoRollback => '测试应用更改（60 秒自动回滚）';

  @override
  String get opsDiscardDraft => '放弃草稿';

  @override
  String opsMgmtNic(String p0) {
    return '当前管理网卡：$p0';
  }

  @override
  String get opsMgmtConnected => '管理通道已连接';

  @override
  String opsInterfaces(String p0) {
    return '$p0 个网络接口';
  }

  @override
  String get opsVmBridgeBr0Wizard => '虚拟机网桥 br0 向导';

  @override
  String get opsNewInterface => '新建接口';

  @override
  String get opsNetworkInterfacesBridges => '网络接口与网桥 (Interfaces)';

  @override
  String get opsNetworkInterfaceStaticIp => '网卡与静态 IP 设置';

  @override
  String opsInterfaceSStaticIpDhcp(String p0) {
    return '共 $p0 个接口 · 支持静态 IP / DHCP / 网桥 / 60 秒防失联提交';
  }

  @override
  String get opsConfigureStaticLanIpWith => '修改固定局域网 IP，支持 60 秒断连自动回滚保护';

  @override
  String get opsNoIp => '未分配 IP';

  @override
  String get opsEditInterface => '编辑 IP / 参数';

  @override
  String get opsStaticIp => '静态 IP';

  @override
  String opsMembers(String p0) {
    return '桥接成员：$p0';
  }

  @override
  String get opsDelete => '删除接口';

  @override
  String get opsGlobalNetworkHostnameDnsGateway => '全局网络设置（主机名 / DNS / 默认网关）';

  @override
  String get opsQuickPublicDnsPresets => '常用公共 DNS 快捷填入';

  @override
  String get opsAlidns223555 => '阿里 DNS (223.5.5.5)';

  @override
  String get opsDnspod119292929 => '腾讯 (119.29.29.29)';

  @override
  String get opsHostname => '主机名 (Hostname)';

  @override
  String get opsDomain => '域名 (Domain)';

  @override
  String get opsIpv4DefaultGateway => 'IPv4 默认网关';

  @override
  String get opsIpv6DefaultGateway => 'IPv6 默认网关';

  @override
  String get opsNameserver1 => '主 DNS (Nameserver 1)';

  @override
  String get opsNameserver2 => '备 DNS (Nameserver 2)';

  @override
  String get opsNameserver3Optional => '第三 DNS (可选)';

  @override
  String get opsHttpProxyOptional => 'HTTP 代理（可选）';

  @override
  String get opsPreviewSaveGlobalConfig => '预览并保存全局网络设置';

  @override
  String get opsStaticRoutes => '静态路由 (Static Routes)';

  @override
  String opsStaticRouteSForMulti(String p0) {
    return '已配置 $p0 条静态路由 · 适用于旁路由与跨网段互通';
  }

  @override
  String get opsNoCustomStaticRoutesConfigured => '暂未配置自定义静态路由。';

  @override
  String get opsEditRoute => '编辑路由';

  @override
  String get opsDeleteRoute => '删除路由';

  @override
  String get opsAddStaticRoute => '新增静态路由';

  @override
  String opsStageBridgeEnter60sTest(String p0) {
    return '创建网桥 $p0 并进入 60 秒安全测试';
  }

  @override
  String opsStagesBridgeOnAndStarts(String p0, String p1) {
    return '单次确认将自动清空 $p1 IP、创建网桥 $p0 并立即进入 60 秒防失联自动回滚测试窗口。';
  }

  @override
  String opsBridgeEntered60sTestWindow(String p0) {
    return '网桥 $p0 已进入 60 秒安全测试窗口：请确认连接正常后点击「保持更改」固化';
  }

  @override
  String opsBridgeStagedClickTestChanges(String p0) {
    return '网桥 $p0 已暂存！请点击顶部「测试应用更改（60 秒自动回滚）」完成切换。';
  }

  @override
  String get opsVmBridgeBr0OneClick => '虚拟机网桥 br0 一键向导';

  @override
  String get opsMigratesYourPhysicalNicIp =>
      '将物理网卡的 IP 迁移至网桥，解决 TrueNAS 虚拟机无法访问宿主机 SMB/Web 的经典难题';

  @override
  String get opsNoPhysicalNetworkInterfacesAvailable => '未检测到可用于桥接的物理网卡。';

  @override
  String get opsPhysicalNicToBridge => '选择要迁移的物理网卡';

  @override
  String get opsNewBridgeName => '新建网桥名称';

  @override
  String get opsMustStartWithBrFollowed => 'TrueNAS 网桥名必须以 br 开头加数字（如 br0）';

  @override
  String get opsBridgeStaticIpv4 => '网桥静态 IPv4 地址';

  @override
  String get opsEnter60sAntiLockoutTest => '暂存后直接进入 60 秒防失联测试（单次确认）';

  @override
  String get opsTruenasAutomaticallyRollsBackIf =>
      '若 60 秒内未点击「保持更改」，TrueNAS 将自动回滚原网络配置，绝不失联。';

  @override
  String get opsReviewStart60sTest => '预览并开始 60 秒测试';

  @override
  String get opsPreviewStageBridge => '预览并暂存网桥方案';

  @override
  String opsStagedClickTestChangesAt(String p0) {
    return '接口「$p0」已写入暂存队列，请点击顶部「测试应用更改」生效';
  }

  @override
  String opsEdit(String p0) {
    return '编辑网络接口 $p0';
  }

  @override
  String get opsCreateVirtualInterface => '新建虚拟网络接口';

  @override
  String get opsChangesAreStagedSafelyBefore => '修改将先进入安全暂存队列，避免误操作直接断网';

  @override
  String get opsInterfaceType => '接口类型';

  @override
  String get opsInterfaceName => '接口名称';

  @override
  String get opsEnableIpv4Dhcp => '启用 IPv4 DHCP 自动获取';

  @override
  String get opsEnableIpv6AutoSlaac => '启用 IPv6 自动配置 (SLAAC)';

  @override
  String get opsStaticIpAliasesOneCidr =>
      '静态 IP 别名（每行一个 CIDR，如 192.168.1.50/24）';

  @override
  String get opsStandard1500Jumbo9000 => '标准以太网 1500，巨型帧 9000';

  @override
  String get opsVlanParentInterface => 'VLAN 承载物理网卡 (Parent Interface)';

  @override
  String get opsVlanTag14094 => 'VLAN Tag (1–4094)';

  @override
  String get opsEnterAValidVlanTag => '请输入 1–4094 的有效 VLAN ID';

  @override
  String get opsBridgeMembers => '网桥成员网卡 (Bridge Members)';

  @override
  String get opsPreviewStage => '预览并暂存';

  @override
  String get opsStaticRouteSaved => '静态路由已保存';

  @override
  String get opsEditStaticRoute => '编辑静态路由';

  @override
  String get opsDestinationCidr => '目标网段 (CIDR)';

  @override
  String get opsGatewayIp => '下一跳网关 IP';

  @override
  String get opsDescriptionOptional => '备注说明（可选）';

  @override
  String get opsPleaseFillInBothFrom => '请至少填写发件人邮箱地址与 SMTP 服务器地址。';

  @override
  String get opsEmailAlertNotificationSettingsSaved =>
      '发信邮箱与告警通知链路已保存！建议点击「发送测试邮件」验证连通性。';

  @override
  String get opsTestEmailSentSuccessfullyCheck =>
      '测试邮件发送成功！请查收收件箱（如未收到请检查垃圾箱）。';

  @override
  String get opsAddAlertClassPolicyRule => '添加告警类型频率/静音规则';

  @override
  String get opsChooseACommonTruenasAlert =>
      '选择常用 TrueNAS 告警类名或手动输入，自定义推送频率（如将非关键提醒设为「从不发送」避免邮箱刷屏）。';

  @override
  String get opsAlertClassName => '告警类名 (Alert Class)';

  @override
  String get opsNotificationFrequency => '发送频率策略';

  @override
  String get opsImmediately => '立即推送 (IMMEDIATELY)';

  @override
  String get opsDaily => '每日汇总 (DAILY)';

  @override
  String get opsNeverMute => '静音 / 不推送 (NEVER)';

  @override
  String get opsSeverityLevel => '告警级别';

  @override
  String opsAlertClassPolicyForSaved(String p0) {
    return '告警类型策略「$p0」已更新。';
  }

  @override
  String get opsLoadingTruenasMailAlertSettings => '正在读取 TrueNAS 邮件与告警配置…';

  @override
  String get opsAlertDeliveryPipelineCheck3 => '异常告警送达链路自检（三步闭环）';

  @override
  String get opsOutboundSmtp => '发信邮箱 (SMTP)';

  @override
  String get opsAdminRecipient => '管理员收件邮箱';

  @override
  String opsAlertChannelsOn(String p0) {
    return '告警推送通道 ($p0 已启)';
  }

  @override
  String get opsSystemEmailSmtpAdminRecipient => '系统发信邮箱 (SMTP) 与管理员收件箱';

  @override
  String get opsEmailAlertsSetup3In => '机器异常时邮件通知我（三步合一）';

  @override
  String opsAlertEmailReady(String p0) {
    return '已配置通知邮箱：$p0';
  }

  @override
  String get opsNotConfiguredPickProviderSet => '未配置 · 选邮箱填授权码，1 分钟配好坏盘提醒';

  @override
  String get opsConfigured => '已配置';

  @override
  String get opsSetupNeeded => '待配置';

  @override
  String get opsQuickSmtpProviderPresets => '快捷邮箱预设（自动填入服务器与加密端口）';

  @override
  String get opsFromEmailAddress => '发件人邮箱地址';

  @override
  String get opsOutgoingSmtpServer => 'SMTP 发信服务器';

  @override
  String get opsPort => '端口';

  @override
  String get opsTransportSecurity => '传输加密方式';

  @override
  String get opsUseSmtpAuthentication => '启用 SMTP 账号密码认证';

  @override
  String get opsSmtpUsername => 'SMTP 账号（通常同发件邮箱）';

  @override
  String get opsSmtpPasswordAppPassword => 'SMTP 密码 / 授权码';

  @override
  String get opsEmailAppPasswordAuthCode => '邮箱授权码 / 应用专用密码';

  @override
  String get opsSavedLeaveBlankToKeep => '已保存密码（留空则保持不变）';

  @override
  String get opsFromDisplayNameFromname => '发件人显示名称 (fromname)';

  @override
  String get opsAdminAlertRecipientEmail => '管理员报警收件邮箱';

  @override
  String get opsAlsoUpdateCurrentAdminAccount =>
      '保存时同步写入当前管理员账号邮箱（确保 TrueNAS 系统告警知道发给谁）';

  @override
  String get opsAutomaticallyCreateEnableAnEmail =>
      '顺手自动启用 1 条 Email 故障推送通道（WARNING 及以上立即通知）';

  @override
  String get opsPreviewSaveEmail => '预览并保存邮箱配置';

  @override
  String get opsUpsPowerOutageProtection => 'UPS 停电自动安全关机';

  @override
  String opsUpsActiveSafeAutoShutdown(String p0) {
    return '已绑定 UPS（$p0），停电时自动安全刷盘保护硬盘。';
  }

  @override
  String get opsConnectAUsbUpsApc =>
      '若 NAS 接有山特/APC/雷迪司等 USB 备用电源，点此 1 分钟开启停电自动关机防丢数据。';

  @override
  String get opsConfigure => '修改配置';

  @override
  String get opsSetUpUps => '配置 UPS';

  @override
  String get opsAlertNotificationChannels => '外部告警推送通道';

  @override
  String opsChannelSEnabledEmailTelegram(String p0, String p1) {
    return '共 $p0 个通道，其中 $p1 个已启用（支持邮件 / Telegram / Slack 等）';
  }

  @override
  String get opsKeepAtLeast1Channel => '至少保持 1 个通道启用，硬盘故障、阵列降级或高温时才能第一时间收到提醒。';

  @override
  String get opsAddChannel => '新建通道';

  @override
  String get opsNoExternalAlertServicesConfigured => '暂未配置任何外部告警通道。';

  @override
  String get opsDisabled => '已停用';

  @override
  String get opsChannelAttributes => '通道参数';

  @override
  String opsTestAlertDeliveredTo(String p0) {
    return '已向「$p0」发送测试告警！';
  }

  @override
  String get opsTest => '发送测试';

  @override
  String opsDeletedAlertService(String p0) {
    return '已删除告警通道「$p0」。';
  }

  @override
  String get opsAdvancedAlertClassRulesMuting => '高级：按告警类型静音或调整频率';

  @override
  String get opsUsingTruenasDefaultsForAll => '当前全部使用 TrueNAS 默认推送策略';

  @override
  String opsCustomAlertClassOverrideS(String p0) {
    return '已自定义 $p0 条告警类型策略';
  }

  @override
  String get opsOverrideSeverityOrDeliveryPolicy =>
      '可针对特定告警类覆盖级别或推送周期（如把某些常态通知改为每日汇总或 NEVER 静音）。';

  @override
  String get opsAddRule => '新增规则';

  @override
  String get opsResetToDefault => '恢复默认';

  @override
  String opsResetToDefaultPolicy(String p0) {
    return '已恢复「$p0」为默认策略。';
  }

  @override
  String get opsInvalidCustomAttributesJson => '自定义属性 JSON 格式无效。';

  @override
  String get opsPleaseEnterAChannelName => '请填写通道名称。';

  @override
  String opsAlertChannelSaved(String p0) {
    return '告警通道「$p0」已保存。';
  }

  @override
  String get opsAddAlertNotificationChannel => '新建外部告警推送通道';

  @override
  String get opsEditAlertNotificationChannel => '编辑告警推送通道';

  @override
  String get opsChannelName => '通道名称';

  @override
  String get opsEGHomeTelegramBot => '例如：家庭 Telegram 机器人';

  @override
  String get opsServiceType => '推送类型';

  @override
  String get opsMinimumAlertLevel => '最低触发级别';

  @override
  String get opsEnableThisChannel => '启用此通道';

  @override
  String get opsOverrideRecipientEmailOptional => '覆盖收件邮箱（留空则发给管理员邮箱）';

  @override
  String get opsTelegramBotToken => 'Telegram Bot Token';

  @override
  String get opsChatIdsCommaSeparated => 'Chat IDs（多个用逗号分隔）';

  @override
  String get opsServiceAttributesJson => '通道属性 (JSON)';

  @override
  String get opsViewRpc => '查看 RPC';

  @override
  String opsOperationFailed(String p0) {
    return '操作未完成：$p0';
  }

  @override
  String opsScrubScheduleForSaved(String p0) {
    return '存储池「$p0」的定期 Scrub 计划已保存。';
  }

  @override
  String opsRemovedScrubScheduleFor(String p0) {
    return '已移除「$p0」的定期 Scrub 计划。';
  }

  @override
  String opsPoolMaintenance(String p0) {
    return '存储池维护：$p0';
  }

  @override
  String get opsScheduledScrubChecksSsdAuto =>
      '定时 Scrub 体检、SSD Auto-TRIM 与存储池生命周期维护';

  @override
  String get opsScheduledIntegrityCheckZfsScrub => '定期深度体检 (ZFS Scrub 计划)';

  @override
  String get opsNoScheduleConfiguredYet => '尚未配置自动计划';

  @override
  String get opsScrubNotConfigured => '未配置';

  @override
  String get opsEnableScheduledScrub => '启用定时自动体检';

  @override
  String get opsAutomaticallyVerifiesChecksumsAndRepairs =>
      '后台自动校验所有数据块完整性，发现静默位翻转立即用冗余副本修复。';

  @override
  String get opsMonthly1st0300Rec => '每月 1 号 03:00（推荐）';

  @override
  String get opsBiWeeklySun0300 => '每两周周日 03:00';

  @override
  String get opsWeeklySun0300 => '每周周日 03:00';

  @override
  String get opsCustomCron => '自定义 Cron';

  @override
  String get opsThresholdDays => '最小间隔天数 (Threshold)';

  @override
  String get opsHour => '时';

  @override
  String get opsCreateScrubSchedule => '创建定期 Scrub 计划';

  @override
  String get opsSaveScrubSchedule => '保存 Scrub 计划';

  @override
  String get opsDeleteSchedule => '删除计划';

  @override
  String get opsSsdAutoTrimZfsAutotrim => 'SSD 自动优化 (ZFS Auto-TRIM)';

  @override
  String get opsEnabledOnReclaimsFreedSsd => '已开启 (ON) · 后台自动回收闲置闪存块';

  @override
  String get opsDisabledOff => '已关闭 (OFF)';

  @override
  String opsAllSsdNvmePoolDetected(String p0) {
    return '检测到此存储池全部为固态硬盘（$p0 块 SSD/NVMe），强烈建议开启 Auto-TRIM 维持长期写入速度与闪存寿命。';
  }

  @override
  String opsAllHddPoolDetectedDrive(String p0) {
    return '检测到此存储池为纯机械硬盘（$p0 块 HDD）。机械硬盘不支持 TRIM，建议保持关闭。';
  }

  @override
  String get opsManagesSsdTrimNativelyVia =>
      '通过 ZFS 存储池属性 autotrim 自动执行 SSD 块回收。';

  @override
  String get opsEnablePoolAutoTrimAutotrim => '启用存储池自动 TRIM (autotrim=ON)';

  @override
  String get opsRecommendedCarePackAppliedAuto =>
      '一键系统护航已全部生效！以后将静默自动养护您的 NAS。';

  @override
  String get opsOneClickRecommendedCarePack => '一键开启推荐系统护航包';

  @override
  String get opsApply4SetAndForget => '将 4 项“配一次管三年”的自动养护与安全基线一次打通，日常静默护航';

  @override
  String get opsClose => '稍后再说';

  @override
  String opsPreviewApply(String p0) {
    return '预览并一键开启 ($p0)';
  }

  @override
  String get opsAll4CoreMaintenanceSafeguards =>
      '全部 4 项基础自动养护均已就绪！您无需任何日常手动操作。';

  @override
  String get opsRecommended => '推荐开启';

  @override
  String get opsNew2faTotpSecretIssued =>
      '已生成新的动态口令密钥！请用验证器 App 扫描二维码并输入 6 位码完成核验。';

  @override
  String get ops6DigitCodeDidNot => '6 位动态码不匹配，请核对手机验证器与 NAS 时间是否同步后重试。';

  @override
  String get opsGlobalTruenas2faIsNow => 'TrueNAS 全局双因素认证 (2FA) 已开启！';

  @override
  String get opsGlobalTruenas2faDisabled => 'TrueNAS 全局双因素认证已关闭。';

  @override
  String opsCleared2faSecretFor(String p0) {
    return '已清除账号「$p0」的 2FA 密钥。';
  }

  @override
  String get opsLoadingTwoFactorAuthenticationStatus => '正在读取双因素认证 (2FA) 状态…';

  @override
  String get opsAdministratorTwoFactorAuth2fa => '管理员双因素认证 (2FA / TOTP)';

  @override
  String get opsGlobal2faIsActivePassword =>
      'TrueNAS 全局 2FA 已启用：密码登录均需 6 位动态口令保护（已签发的 API Key 不受影响）。';

  @override
  String get opsGlobal2faIsCurrentlyOff =>
      '当前尚未启用全局 2FA。按下方防锁死三步向导绑定手机验证器后即可一键开启。';

  @override
  String get opsDisableGlobal2fa => '关闭全局 2FA';

  @override
  String get opsAntiLockout2faSetupWizard => '防锁死三步向导：绑定验证器并启用 2FA';

  @override
  String get ops6DigitCodeVerifiedReady => '动态码核验通过 · 可安全开启全局 2FA';

  @override
  String get opsScanQrVerify6Digit => '请扫码并输入 6 位动态码核验';

  @override
  String get opsWorksWithGoogleApplePasswords =>
      '支持 Google / Apple 密码 / 1Password / Bitwarden';

  @override
  String opsStep1GeneratePersonalTotp(String p0) {
    return '第 1 步：为账号「$p0」生成个人动态口令密钥';
  }

  @override
  String get opsRotateRegenerateQrSecret => '重新生成新二维码密钥';

  @override
  String get opsGenerateMy2faQrCode => '生成我的 2FA 二维码';

  @override
  String get opsClearPersonalSecret => '清除个人密钥';

  @override
  String get opsScanThisLocallyGeneratedQr => '请使用身份验证器 App 扫描上方二维码（本地生成）';

  @override
  String get opsRevealSetupKey => '显示手动输入密钥';

  @override
  String get opsCopiedBase32SetupKey => '已复制 Base32 密钥';

  @override
  String get opsCopyKey => '复制密钥';

  @override
  String get opsStep2Verify6Digit => '第 2 步：输入验证器显示的 6 位动态码（防锁死强制核验）';

  @override
  String get ops6DigitTotpCode => '6 位动态验证码';

  @override
  String get opsVerifyCode => '核验动态码';

  @override
  String get opsCodeVerifiedYourAuthenticatorIs =>
      '核验通过！动态口令同步正常，您现在可以安全开启全局 2FA。';

  @override
  String get opsStep3ActivateGlobalTruenas => '第 3 步：启用 TrueNAS 全局双因素认证';

  @override
  String get opsClockToleranceWindowRecommended1 => '时钟容错窗口 (Window, 推荐 1)';

  @override
  String get opsAlsoRequire2faForSsh => '同时对 SSH 登录强制 2FA (services.ssh)';

  @override
  String get opsCompleteStep2CodeVerification =>
      '请先完成第 2 步 6 位动态码核验，通过后才允许开启全局 2FA（防锁死保护）。';

  @override
  String get opsGenerateAndVerifyAPersonal => '请先在第 1 步为当前管理员生成并核验 2FA 二维码密钥。';

  @override
  String get opsSave2faSettings => '保存 2FA 高级参数';

  @override
  String get opsPreviewEnableGlobal2fa => '预览并开启全局 2FA';

  @override
  String get opsSystemBasics => '系统基础状态';

  @override
  String get opsForceHttpsOn => '强制 HTTPS 已开启';

  @override
  String get opsHttpAllowed => '未强制 HTTPS';

  @override
  String get opsHostRebootAndSafeShutdown =>
      '重启与安全关机已统一收口至顶部服务器切换菜单（以及专业模式的「常规、密钥与诊断」）。';

  @override
  String get opsPleaseChooseAValidUps => '请先选择列表中的有效 UPS 驱动型号。';

  @override
  String get opsUpsPowerProtectionSettingsSaved => 'UPS 断电保护配置已保存！';

  @override
  String get opsUpsPowerProtectionSettings => 'UPS 不间断电源断电保护';

  @override
  String get opsLocalUsbMaster => '本地 USB / 串口主控 (Master)';

  @override
  String get opsRemoteNutSlave => '局域网 NUT 从机 (Slave)';

  @override
  String get opsCommonBrandQuickFilter =>
      '常见品牌快捷筛选（APC / 山特 / CyberPower / 施耐德）';

  @override
  String get opsSantakNutdrvQx => '山特 Santak (QX/Blazer)';

  @override
  String get opsSearchUpsDriver => '搜索 UPS 驱动型号';

  @override
  String get opsUpsDriver => 'UPS 驱动 (Driver)';

  @override
  String get opsPortHostnameAutoForUsb => '连接端口 (USB 建议选 auto)';

  @override
  String get opsRemoteNutServerHostIp => '主控 NUT 服务器 IP 地址';

  @override
  String get opsRemotePort => '远程 NUT 端口';

  @override
  String get opsPowerOutageShutdownMode => '停电关机触发策略';

  @override
  String get opsOnLowBatteryLowbatt => 'UPS 电量低时安全关机 (LOWBATT，推荐)';

  @override
  String get opsAfterNSecondsOnBattery => '切入电池供电 N 秒后关机 (BATT)';

  @override
  String get opsShutdownTimerSeconds => '电池供电后等待关机秒数';

  @override
  String get opsIdentifier => 'UPS 标识名 (Identifier)';

  @override
  String get opsMonitorUser => '监控账号 (monuser)';

  @override
  String get opsMonitorPasswordBlankToKeep => '监控密码 (monpwd，留空不改)';

  @override
  String get opsPowerOffUpsAfterShutdown => '关机后通知 UPS 断电';

  @override
  String get opsEnableAtBootAndStart => '保存后自动开启 UPS 开机自启并立即启动服务';

  @override
  String get opsPreviewSaveUps => '预览并保存 UPS 配置';

  @override
  String get opsSshSecuritySettingsUpdated => 'SSH 安全配置已更新。';

  @override
  String get opsSshServiceHardening => 'SSH 服务安全配置';

  @override
  String get opsSshTcpPort => 'SSH 监听端口 (TCP Port)';

  @override
  String get opsAllowPasswordAuthentication =>
      '允许密码登录 (Password Authentication)';

  @override
  String get opsDisableForKeyOnlySsh => '关闭后仅允许 SSH 公钥登录，可彻底防暴力破解。';

  @override
  String get opsAntiLockoutGuardNoSsh => '防锁死安全拦截：当前管理员未配置 SSH 公钥';

  @override
  String opsAccountHasNoSshPublic(String p0) {
    return '检测到账号「$p0」尚未绑定 SSH 公钥。此时关闭密码登录将导致您无法通过 SSH 连入主机！';
  }

  @override
  String get opsIUnderstandTheLockoutRisk =>
      '我确认其他账号已配好 SSH 公钥或暂不使用 SSH，仍要强制禁用密码登录';

  @override
  String get opsSshAccessIsGovernedPer =>
      'SSH 登录权限由用户账号与密码登录用户组（password_login_groups）统一控制。';

  @override
  String get opsAllowTcpPortForwarding => '允许 TCP 端口转发 (TCP Forwarding)';

  @override
  String get opsPreviewSaveSsh => '预览并保存 SSH 配置';

  @override
  String get opsGlobalSmbSettingsSaved => 'SMB 全局配置已保存。';

  @override
  String get opsGlobalSmbSettings => 'SMB 全局服务配置';

  @override
  String get opsNetbiosName => 'NetBIOS 主机名';

  @override
  String get opsWorkgroup => '工作组 (Workgroup)';

  @override
  String get opsEnableAppleSmb23Extensions =>
      '启用 Apple SMB2/3 扩展（macOS / Time Machine 优化）';

  @override
  String get opsEnableSmbMultichannel => '启用 SMB 多通道加速 (Multichannel)';

  @override
  String get opsAggregatesMultipleNicPathsFor => '双网口或多队列网卡并发加速读写传输。';

  @override
  String get opsMinimumSmbProtocol => '最低 SMB 协议版本';

  @override
  String get opsSmb2IsRecommendedSmb1Is =>
      '默认 SMB2 兼顾安全与兼容性；SMB1 存在高危漏洞仅限极老设备。';

  @override
  String get opsSmb2Recommended => 'SMB2（推荐默认）';

  @override
  String get opsSmb3ModernClientsOnly => 'SMB3（仅现代设备）';

  @override
  String get opsSmb1LegacyUnsafe => 'SMB1（老旧兼容 · 不安全）';

  @override
  String get opsEnableLegacySmb1SupportUnsafe => '兼容老旧 SMB1 协议（不推荐）';

  @override
  String get opsPreviewSaveSmb => '预览并保存 SMB 配置';

  @override
  String get opsGlobalNfsSettingsSaved => 'NFS 全局配置已保存。';

  @override
  String get opsGlobalNfsSettings => 'NFS 全局服务配置';

  @override
  String get opsEnableNfsv4Protocol => '启用 NFSv4 协议支持';

  @override
  String get opsAllowNonRootMount => '允许非 root 端口挂载 (Allow Non-Root Mount)';

  @override
  String get opsHelpfulForMacosAndCertain => 'macOS / 部分播放器挂载 NFS 时建议开启。';

  @override
  String get opsRequireKerberosForNfsv4 => 'NFSv4 强制 Kerberos 安全认证';

  @override
  String get opsPreviewSaveNfs => '预览并保存 NFS 配置';

  @override
  String get opsAValidTruenasTlsCertificate =>
      '启用 FTPS/TLS 前必须选择一张已安装的 TrueNAS TLS 证书。';

  @override
  String get opsFtpSettingsSaved => 'FTP 服务配置已保存。';

  @override
  String get opsFtpServiceSettings => 'FTP 服务配置';

  @override
  String get opsMaxClients => '最大连接数';

  @override
  String get opsAllowLocalUsersOnlyNo => '仅允许本地账号登录（禁止匿名）';

  @override
  String get opsEnableFtpsTlsEncryption => '启用 FTPS (TLS 加密传输)';

  @override
  String get opsTlsCertificateForFtps => 'FTPS 使用的 TLS 证书';

  @override
  String get opsNoTlsCertificatesFoundCreate =>
      '未找到可用 TLS 证书，请先在「系统管理 → 安全与认证」创建或导入证书后再启用 FTPS。';

  @override
  String get opsPreviewSaveFtp => '预览并保存 FTP 配置';

  @override
  String get opsNotConfigured => '未配置驱动或从机';

  @override
  String opsServiceRestarted(String p0) {
    return '服务「$p0」已重启。';
  }

  @override
  String get opsAutostart => '开机自启';

  @override
  String get opsManual => '手动启动';

  @override
  String get opsStopService => '停止服务';

  @override
  String get opsStartService => '启动服务';

  @override
  String get opsAutostartOnTapToTurn => '已开启开机自启（点击关闭）';

  @override
  String get opsAutostartOffTapToTurn => '已关闭开机自启（点击开启）';

  @override
  String get opsRestart => '重启服务';

  @override
  String get opsStartAutomaticallyAtBoot => '开机自动启动';

  @override
  String get opsConfigureInWebui => '在 WebUI 精配';

  @override
  String get opsLoadingTruenasSystemServices => '正在读取系统服务状态…';

  @override
  String get opsTruenasSystemServices => 'TrueNAS 系统服务总控台';

  @override
  String opsRunningAutostart(String p0, String p1, String p2) {
    return '运行中 $p0/$p1 · 开机自启 $p2 项';
  }

  @override
  String get opsMoreBackgroundServices => '更多后台系统服务';

  @override
  String opsAuxiliarySystemDaemonS(String p0) {
    return '共 $p0 项辅助守护服务';
  }

  @override
  String get opsSystemGeneralSettingsSaved => '系统常规设置已保存！';

  @override
  String get opsAddNtpTimeServer => '添加 NTP 时间服务器';

  @override
  String get opsNtpServerHostnameIp => '服务器域名或 IP';

  @override
  String get opsPreferThisServer => '设为首选服务器 (Prefer)';

  @override
  String get opsEnableIburst => '启用快速初始同步 (iBurst)';

  @override
  String get opsPreviewAdd => '预览并添加';

  @override
  String opsAddedNtpServer(String p0) {
    return '已添加 NTP 服务器「$p0」。';
  }

  @override
  String get opsCreateTruenasApiKey => '签发新的 TrueNAS API Key';

  @override
  String get opsApiKeyName => '密钥用途名称';

  @override
  String get opsEGHomepageDashboardBackup => '例如：Homepage 看板 / 备份脚本';

  @override
  String get opsPreviewIssue => '预览并签发';

  @override
  String opsIssuedApiKey(String p0) {
    return '已签发 API Key「$p0」！';
  }

  @override
  String get opsCopyYourNewApiKey => '请立即复制并保存此 API Key';

  @override
  String get opsForSecurityThisSecretKey => '出于安全考虑，此明文密钥仅展示这一次，关闭弹窗后无法再次查看：';

  @override
  String get opsCopiedApiKey => '已复制 API Key';

  @override
  String get opsDone => '我已妥善保存';

  @override
  String get opsLoadingGeneralSettingsNtpApi => '正在读取系统常规、NTP 与 API 密钥…';

  @override
  String get opsTruenasSystemGeneralHttps => 'TrueNAS 系统常规与管理安全';

  @override
  String get opsHttpsForced => 'HTTPS 已强制';

  @override
  String get opsSystemTimezone => '系统时区 (Timezone)';

  @override
  String get opsForceWebuiHttpHttpsRedirect => '管理后台强制 HTTP 自动跳转 HTTPS（推荐）';

  @override
  String get opsPreventsAccidentalPlaintextHttpCredential =>
      '防止局域网误用明文 HTTP 访问管理端暴露管理员凭据。';

  @override
  String get opsPreviewSaveGeneral => '预览并保存常规设置';

  @override
  String get opsNtpTimeSynchronizationServers => 'NTP 网络时间同步服务器';

  @override
  String opsNtpServerSConfiguredKeeps(String p0) {
    return '已配置 $p0 个 NTP 服务器（保证 2FA 与证书时间精准）';
  }

  @override
  String get opsClockDrift30sBreaks2fa =>
      '时钟偏移超过 30 秒会导致 2FA 动态码失败，建议至少保留 2 个稳定 NTP 节点。';

  @override
  String get opsAdd => '添加';

  @override
  String opsRemovedNtpServer(String p0) {
    return '已移除 NTP 服务器「$p0」。';
  }

  @override
  String get opsApiKeysManager => 'API 密钥管理中心 (API Keys)';

  @override
  String opsIssuedKeySRevokeUnused(String p0) {
    return '共 $p0 把已签发密钥 · 支持撤销旧设备遗留密钥';
  }

  @override
  String get opsCleanUpOldDeviceKeys =>
      '可在此清理卸载或更换手机后遗留的旧密钥，或为 Homepage / 自动化脚本签发独立密钥。';

  @override
  String get opsNewKey => '新建密钥';

  @override
  String get opsNoApiKeysIssuedYet => '暂无已签发的 API 密钥。';

  @override
  String get opsCurrent => '当前会话';

  @override
  String get opsActiveSessionKeyCannotBe => '当前正在使用此密钥，不可直接撤销';

  @override
  String get opsRevokeKey => '撤销此密钥';

  @override
  String opsRevokedApiKey(String p0) {
    return '已撤销 API 密钥「$p0」。';
  }

  @override
  String get opsNasHostPowerControl => '主机电源控制（安全刷盘）';

  @override
  String get opsGracefullyFlushZfsCachesAnd =>
      '通过 TrueNAS 官方中间件安全刷盘并重启或关闭服务器（需输入主机名二次确认）。';

  @override
  String get opsAuditVault => '体检与配置库';

  @override
  String get opsAuditBackup => '体检与配置备份';

  @override
  String get opsNetworkIp => '网络与静态 IP';

  @override
  String get opsGeneralApi => '常规、密钥与诊断';

  @override
  String get opsAlertsUps => '通知与 UPS 保护';

  @override
  String get opsAuditConfigBackup => '系统体检与配置备份';

  @override
  String get opsSecurityBasics => '安全与基础设置';

  @override
  String opsSwitchedWebuiCertificateTo(String p0) {
    return '已将 WebUI 证书切换为「$p0」';
  }

  @override
  String opsDeletedUnusedCertificate(String p0) {
    return '已删除未使用的证书「$p0」';
  }

  @override
  String opsDeletedAcmeDnsAuthenticator(String p0) {
    return '已删除 ACME DNS 认证器「$p0」';
  }

  @override
  String opsTlsCertSAcmeDns(String p0, String p1) {
    return '共 $p0 张 TLS 证书 · $p1 个 ACME DNS 认证器';
  }

  @override
  String get opsWebuiTlsCertificatesAcme => 'WebUI TLS 证书与 ACME 自动续签';

  @override
  String opsText(String p0) {
    return '$p0 张';
  }

  @override
  String get opsExpired => '已过期';

  @override
  String get opsCreateSelfSignedCert => '快速生成新自签名证书';

  @override
  String get opsAddAcmeDnsAuth => '新增 ACME DNS 认证器';

  @override
  String get opsNoTlsCertificatesReturnedBy => '暂未查询到 TLS 证书列表。';

  @override
  String get opsActiveUi => '当前 WebUI';

  @override
  String opsExpiredD(String p0) {
    return ' · 已过期 $p0 天';
  }

  @override
  String get opsUseForWebui => '设为 WebUI 活动证书';

  @override
  String get opsActiveWebuiCertificateCannotBe => '当前 WebUI 正在使用的活动证书禁止删除';

  @override
  String get opsDeleteUnusedCert => '删除未使用证书';

  @override
  String opsAcmeDns01Authenticators(String p0) {
    return 'ACME DNS-01 认证器（$p0）';
  }

  @override
  String get opsNoAcmeDns01Authenticators =>
      '尚未配置 Cloudflare / Route53 / OVH 等 DNS-01 认证器。';

  @override
  String get opsDeleteAuthenticator => '删除认证器';

  @override
  String opsCreatedSelfSignedTlsCertificate(String p0) {
    return '新自签名 TLS 证书「$p0」已生成';
  }

  @override
  String get opsCreateSelfSignedTlsCertificate => '快速生成自签名 TLS 证书';

  @override
  String get opsReplaceAnExpiredOrExpiring => '一键替代已过期或即将过期的 TrueNAS 默认证书';

  @override
  String get opsCertificateName => '证书名称';

  @override
  String get opsAlphanumericUnderscoreHyphenOnly => '仅支持字母、数字、下划线与横杠';

  @override
  String get opsCommonNameCn => '通用域名 (Common Name)';

  @override
  String get opsSubjectAlternativeNamesCommaOr => '备用域名 / IP（SAN，逗号或换行分隔）';

  @override
  String get opsCertificateLifetime => '有效期限';

  @override
  String get ops825Days22Years => '825 天（约 2.2 年，推荐兼容苹果/浏览器）';

  @override
  String get ops3650Days10YearsHomelab => '3650 天（10 年，内网长期省心）';

  @override
  String get opsActivateImmediatelyForTruenasWebui => '生成后立即设为 WebUI 活动证书';

  @override
  String get opsPreviewCreate => '预览并生成证书';

  @override
  String opsSavedAcmeDnsAuthenticator(String p0) {
    return 'ACME DNS 认证器「$p0」已保存';
  }

  @override
  String get opsAddAcmeDns01Authenticator => '新增 ACME DNS-01 认证器';

  @override
  String get opsAutomatesLetSEncryptDns =>
      '用于自动续签内网/公网 HTTPS 证书，API 令牌在预览与日志中自动脱敏';

  @override
  String get opsAuthenticatorName => '认证器名称';

  @override
  String get opsDnsProvider => 'DNS 服务商';

  @override
  String get opsCloudflareEmailOptional => 'Cloudflare 邮箱（可选）';

  @override
  String get opsOvhEndpoint => 'OVH 区域节点 (Endpoint)';

  @override
  String get opsPreviewSave => '预览并保存认证器';

  @override
  String get prot321DataProtection => '3-2-1 数据保护态势';

  @override
  String get protBackupCloudSync => '数据备份与同步';

  @override
  String get prot321BackupWizard => '3-2-1 一键备份向导';

  @override
  String get protBackupWizard => '一键备份向导';

  @override
  String protLocalSnapshots(String p0) {
    return '本地防误删快照 ($p0)';
  }

  @override
  String protCloudSyncRestic(String p0) {
    return '云同步 / Restic ($p0)';
  }

  @override
  String protCloudBackup(String p0) {
    return '云端加密备份 ($p0)';
  }

  @override
  String protReplicationRsync(String p0) {
    return 'ZFS 复制 / Rsync ($p0)';
  }

  @override
  String get protPeriodicSnapshotTasks => '定期快照计划 (Snapshots)';

  @override
  String get protLocalUndoSnapshots => '本地防误删快照';

  @override
  String protEnabled(int count, int enabled) {
    return '共 $count 条任务，已启用 $enabled 条';
  }

  @override
  String get protNoPeriodicSnapshotTasksYet => '尚未配置自动快照。建议至少为家庭照片/重要数据开启每日快照。';

  @override
  String get protAddSnapshotTask => '新建定期快照';

  @override
  String get protCloudSyncTasks => '云同步任务 (Cloud Sync)';

  @override
  String get protEncryptedCloudBackup => '云端加密备份';

  @override
  String protS3B2WebdavSftp(int count) {
    return 'S3 / 阿里云 OSS / B2 / WebDAV / SFTP • 共 $count 条';
  }

  @override
  String get protNoCloudSyncTasksConfigured =>
      '暂无云同步任务。可一键将本地目录定时同步到 S3 / 阿里云 OSS / Backblaze B2 / WebDAV。';

  @override
  String get protAddCloudSyncTask => '新建云同步任务';

  @override
  String get protEncryptedCloudBackupRestic => '加密云备份 (Restic)';

  @override
  String protDeduplicatedEncryptedBackups(int count) {
    return '去重端到端加密云端多版本仓库 • 共 $count 条';
  }

  @override
  String get protNoEncryptedCloudBackupTasks => '暂无加密云备份任务。';

  @override
  String get protAddEncryptedBackup => '新建加密云备份';

  @override
  String get protZfsReplicationTasks => 'ZFS 跨池/异地复制 (Replication)';

  @override
  String protLocalOrSshZfsReplication(int count) {
    return '本机跨池或 SSH 异地增量快照复制 • 共 $count 条';
  }

  @override
  String get protNoZfsReplicationTasksConfigured => '暂无 ZFS 复制任务。';

  @override
  String get protAddReplicationTask => '新建 ZFS 复制';

  @override
  String get protRsyncSynchronizationTasks => 'Rsync 文件同步';

  @override
  String protCrossNasFileSynchronization(int count) {
    return '跨品牌 NAS / Linux 服务器文件级同步 • 共 $count 条';
  }

  @override
  String get protNoRsyncTasksConfigured => '暂无 Rsync 任务。';

  @override
  String get protAddRsyncTask => '新建 Rsync 任务';

  @override
  String get protCloudCredentialsSshKeychain => '云存储凭证与 SSH 密钥库';

  @override
  String get protSavedCloudCredentials => '已保存的云网盘凭证';

  @override
  String protSavedCloudAccountS(String p0) {
    return '已保存 $p0 个云存储账号（支持随时编辑或删除）';
  }

  @override
  String get protCloudCredentials => '云存储凭证 (S3 / B2 / WebDAV / SFTP)';

  @override
  String get protAdd => '新增云凭证';

  @override
  String get protCredentialDeleted => '云凭证已删除';

  @override
  String get protSshKeychain => 'SSH 密钥链 (用于异地复制 / Rsync)';

  @override
  String get protCopyPublicKey => '复制公钥';

  @override
  String get protPublicKeyCopied => '公钥已复制';

  @override
  String get protSshCredentialDeleted => 'SSH 凭证已删除';

  @override
  String get protSnapshotTriggered => '已手动触发快照拍摄';

  @override
  String get protPaused => '已暂停';

  @override
  String get protPauseTask => '暂停任务';

  @override
  String get protEnableTask => '启用任务';

  @override
  String get protRunNow => '立即拍摄';

  @override
  String get protSnapshotTaskDeleted => '定期快照任务已删除';

  @override
  String get protCloudSyncCompleted => '云同步已执行完成';

  @override
  String get protSyncNow => '立即同步';

  @override
  String get protCloudSyncAborted => '已中止云同步';

  @override
  String get protCloudSyncDeleted => '云同步任务已删除';

  @override
  String get protKeep => '保留最近';

  @override
  String get protEncryptedBackupCompleted => '加密云备份已执行完成';

  @override
  String get protBackupNow => '立即备份';

  @override
  String get protCloudBackupDeleted => '加密云备份已删除';

  @override
  String get protReplicationCompleted => 'ZFS 复制已完成';

  @override
  String get protReplicationDeleted => 'ZFS 复制已删除';

  @override
  String get protRsyncCompleted => 'Rsync 同步已完成';

  @override
  String get protRsyncTaskDeleted => 'Rsync 任务已删除';

  @override
  String get protScheduleFrequency => '执行频率';

  @override
  String get protWeeklySun => '每周日凌晨';

  @override
  String get protCustom => '自定义 Cron';

  @override
  String get protHour023Or => '小时 (0-23 或 *)';

  @override
  String get protMinute0059 => '分钟 (00-59)';

  @override
  String get protDowSun => '星期 (* / sun / mon)';

  @override
  String get protPeriodicSnapshotTaskSaved => '定期快照任务已保存';

  @override
  String get protEditPeriodicSnapshotTask => '编辑定期快照任务';

  @override
  String get protNewPeriodicSnapshotTask => '新建定期快照任务';

  @override
  String get protTargetDataset => '保护数据集';

  @override
  String get protRetentionLifetime => '保留时长';

  @override
  String get protUnit => '单位';

  @override
  String get protHours => '小时';

  @override
  String get protDays => '天';

  @override
  String get protWeeks => '周';

  @override
  String get protMonths => '月';

  @override
  String get protYears => '年';

  @override
  String get protRecursiveIncludeChildDatasets => '包含所有子数据集 (递归)';

  @override
  String get protTaskEnabled => '启用此定时任务';

  @override
  String protVerifiedOk(String p0) {
    return '连通性验证通过：$p0';
  }

  @override
  String protVerificationFailed(String p0) {
    return '验证失败：$p0';
  }

  @override
  String get protCloudStorageCredentialSaved => '云存储凭证已保存';

  @override
  String get protAccountIdKeyId => 'Account ID / Key ID';

  @override
  String get protAccessKeyId => 'Access Key ID';

  @override
  String get protApplicationKeyRedacted => 'Application Key (自动脱敏)';

  @override
  String get protPasswordRedacted => '密码 (自动脱敏)';

  @override
  String get protSecretAccessKeyRedacted => 'Secret Access Key (自动脱敏)';

  @override
  String get protWebdavUrl => 'WebDAV 地址 (如 https://dav.example.com)';

  @override
  String get protSftpHost => 'SFTP 主机地址';

  @override
  String get protCustomEndpointOptional =>
      '自定义 Endpoint (阿里云 OSS / MinIO / R2 可填)';

  @override
  String get protEditCloudCredential => '编辑云存储凭证';

  @override
  String get protAddCloudCredential => '新增云存储凭证';

  @override
  String get protCredentialName => '凭证名称';

  @override
  String get protEGBackblazeB2Offsite => '例如：阿里云 OSS 备份 / Backblaze B2';

  @override
  String get protProviderType => '云服务类型';

  @override
  String get protAmazonS3S3Compatible =>
      'S3 兼容 (AWS / 阿里云 OSS / 腾讯云 / MinIO / R2)';

  @override
  String get protWebdav => 'WebDAV (坚果云 / Nextcloud / Alist)';

  @override
  String get protServiceAccountCredentialsJson => 'Service Account JSON 密钥内容';

  @override
  String get protWebdavVendor => 'WebDAV 服务端类型 (Vendor)';

  @override
  String get protRegionOptional => '区域 Region (可选，如 oss-cn-shanghai)';

  @override
  String get protVerifyConnection => '测试连通性';

  @override
  String get protPleaseAddACloudCredential => '请先在凭证库中创建一个云存储凭证';

  @override
  String get protCloudSyncTaskSaved => '云同步任务已保存';

  @override
  String get protEditCloudSyncTask => '编辑云同步任务';

  @override
  String get protNewCloudSyncTask => '新建云同步任务';

  @override
  String get protTaskDescription => '任务名称';

  @override
  String get protEGPhotosOffsiteSync => '例如：家庭照片异地同步';

  @override
  String get protNoCloudStorageAccountYet => '尚未绑定网盘/对象存储账号，点击右侧即可一步添加并校验连通性。';

  @override
  String get protAddAccount => '新建网盘账号';

  @override
  String get protCloudAccount => '选择云存储账号';

  @override
  String get protAddVerifyAccount => '新建并验证网盘账号';

  @override
  String get protLocalPath => '本地目录路径';

  @override
  String get protBucketIfS3B2 => '云端 Bucket / 存储桶';

  @override
  String get protRemoteFolder => '远端目录';

  @override
  String get protDirection => '同步方向';

  @override
  String get protPushUpload => '上传到云端 (PUSH)';

  @override
  String get protPullDownload => '从云端拉取 (PULL)';

  @override
  String get protCopySafe => '增量复制 (COPY 推荐)';

  @override
  String get protSyncMirror => '镜像同步 (SYNC 同步删)';

  @override
  String get protMove => '移动迁移 (MOVE)';

  @override
  String get protClientSideEncryption => '启用客户端上传加密';

  @override
  String get protEncryptFilesBeforeLeavingTruenas => '文件在离开 NAS 前即加密，云服务商无法窥探';

  @override
  String get protEncryptionPasswordRedacted => '加密密码 (自动脱敏)';

  @override
  String get protEncryptionSaltOptional => '加密盐 Salt (可选，自动脱敏)';

  @override
  String get protResticBackupRequiresAnEncryption => 'Restic 加密云备份必须设置仓库加密密码';

  @override
  String get protEncryptedCloudBackupSaved => '加密云备份 (Restic) 任务已保存';

  @override
  String get protEditEncryptedCloudBackup => '编辑加密云备份 (Restic)';

  @override
  String get protNewEncryptedCloudBackup => '新建加密云备份 (Restic)';

  @override
  String get protDescription => '任务名称';

  @override
  String get protCloudCredential => '云存储凭证';

  @override
  String get protSourcePath => '源目录路径';

  @override
  String get protBucket => '存储桶 Bucket';

  @override
  String get protRepoFolder => '仓库目录';

  @override
  String get protKeepLast => '保留最近份数';

  @override
  String get protSshKeychainCredentialSaved => 'SSH 密钥链凭证已保存';

  @override
  String get protAddSshKeychainCredential => '新增 SSH 密钥链凭证';

  @override
  String get protSshKeyPair => 'SSH 密钥对';

  @override
  String get protSshConnection => '远端 SSH 连接';

  @override
  String get protGenerateKeyPair => '一键生成 Ed25519 密钥对';

  @override
  String get protPublicKey => '公钥 (Public Key)';

  @override
  String get protPrivateKeyRedacted => '私钥 (Private Key，自动脱敏)';

  @override
  String get protRemoteHost => '远端 TrueNAS / 主机 IP';

  @override
  String get protUsername => 'SSH 用户名';

  @override
  String get protLocalKeyPair => '选用本地密钥对';

  @override
  String get protScanRemoteHostKey => '扫描远端主机指纹';

  @override
  String get protRemoteHostKey => '远端主机公钥指纹';

  @override
  String get protZfsReplicationTaskSaved => 'ZFS 复制任务已保存';

  @override
  String get protEditZfsReplicationTask => '编辑 ZFS 复制任务';

  @override
  String get protNewZfsReplicationTask => '新建 ZFS 复制任务';

  @override
  String get protTaskName => '任务名称';

  @override
  String get protTransport => '传输方式';

  @override
  String get protLocal => '本机跨池 (LOCAL)';

  @override
  String get protPush => '推送 (PUSH)';

  @override
  String get protPull => '拉取 (PULL)';

  @override
  String get protSourceDataset => '源数据集';

  @override
  String get protBindPeriodicSnapshotTasksRecommended =>
      '绑定定期快照任务（推荐：快照完成自动触发推送）';

  @override
  String get protSnapshotNamingSchemaAlsoInclude =>
      '匹配快照命名模板 (also_include_naming_schema)';

  @override
  String get protPullSnapshotNamingSchemaNaming => '拉取快照命名模板 (naming_schema)';

  @override
  String get protRequiredWhenNoPeriodicSnapshot => '推送任务需绑定定期快照或指定命名模板';

  @override
  String get protBoundToPeriodicSnapshotTask =>
      '已绑定定期快照任务：所选快照完成后将自动触发增量推送（无需单独配置定时计划）。';

  @override
  String get protRecursive => '递归包含子数据集';

  @override
  String get protRsyncTaskSaved => 'Rsync 任务已保存';

  @override
  String get protEditRsyncTask => '编辑 Rsync 同步任务';

  @override
  String get protNewRsyncTask => '新建 Rsync 同步任务';

  @override
  String get protMode => '模式';

  @override
  String get protSshAuthKeychainCredentialRecommended => 'SSH 认证方式（推荐选择密钥链凭证）';

  @override
  String get protManualHostUserPrivateKey => '手动主机 + 执行用户私钥 (Private Key)';

  @override
  String get protSshPort => 'SSH 端口';

  @override
  String get protUser => '执行用户';

  @override
  String get protAutoScanRemoteHostKey => '自动扫描远端主机指纹 (ssh_keyscan)';

  @override
  String get protRemotePath => '远端路径';

  @override
  String get protRemoteModule => '远端模块名';

  @override
  String get protCompressTransfer => '压缩传输 (Compress)';

  @override
  String get protDeleteExtraFilesOnDestination => '同步删除目标多余文件 (Delete)';

  @override
  String get protGolden321Rule =>
      '黄金 3-2-1 法则：3 份数据副本、2 种不同介质、1 份异地/云端留存。选好目录和防线类型，我们帮您自动填好默认安全参数。';

  @override
  String get protChooseASharedSpaceAnd =>
      '选好需要保护的共享空间和备份方式，我们会自动填好安全的默认频率与保留策略。';

  @override
  String get protStep1ChooseDatasetTo => '第 1 步：选择要保护的数据集';

  @override
  String get protStep2ChooseProtectionLayer => '第 2 步：选择要补齐的防线';

  @override
  String get protLocalAutoSnapshots => '本地自动快照 (防误删 / 勒索)';

  @override
  String get protInstantZeroOverheadRollback => '零空间浪费、秒级回滚历史版本';

  @override
  String get protCloudSyncS3B2Webdav => '云端对象存储/网盘同步 (CloudSync)';

  @override
  String get protScheduledOffsiteCloudSync => '定时同步到阿里云 OSS / B2 / WebDAV 异地容灾';

  @override
  String get protEncryptedDeduplicatedCloudBackup => '端到端加密去重云备份 (Restic)';

  @override
  String get protMultiVersionEncryptedResticBackup => '自动去重并保留多版本，云服务商无法解密';

  @override
  String get protZfsPoolOffsiteReplication => 'ZFS 跨池/异地 TrueNAS 增量复制';

  @override
  String get protFastBlockLevelZfsReplication => '块级增量高速复制至另一存储池或异地 TrueNAS';

  @override
  String get protConfigureTask => '下一步配置任务';

  @override
  String get shrNativeS3ObjectBuckets => '原生 S3 对象存储桶';

  @override
  String get shrLoadingS3BucketsKeys => '正在读取 S3 存储桶与密钥…';

  @override
  String get shrEachBucketMapsDirectlyTo =>
      '每个原生 S3 存储桶直接映射到 ZFS 数据集，原生继承快照、配额与复制，并支持以只读叠加（DATASET）模式共享现有 SMB/NFS 数据。';

  @override
  String get shrNoNativeS3BucketsConfigured => '暂无原生 S3 存储桶。';

  @override
  String get shrDatasetRo => 'DATASET 只读叠加';

  @override
  String get shrBucketRw => 'BUCKET 读写';

  @override
  String get shrOwner => '归属';

  @override
  String get shrDeregisterBucket => '注销存储桶';

  @override
  String get shrCreateS3Bucket => '新建 S3 存储桶';

  @override
  String get shrS3ServiceSettings => 'S3 服务端口与全局配置';

  @override
  String get shrS3Sigv4AccessKeys => 'S3 SigV4 访问密钥';

  @override
  String shrAccessKeySS3Sigv4(String p0) {
    return '共 $p0 组密钥 • 仅用于 S3 客户端签名（不可登录 TrueNAS 管理端）';
  }

  @override
  String get shrNoS3AccessKeysIssued => '尚未签发 S3 访问密钥。';

  @override
  String get shrManageBuckets => '可管理桶';

  @override
  String get shrRevokeKey => '吊销密钥';

  @override
  String get shrIssueS3AccessKey => '签发新 S3 密钥';

  @override
  String shrDeregisteredS3BucketZfsDataset(String p0) {
    return '已注销 S3 存储桶「$p0」（底层 ZFS 数据完好保留）';
  }

  @override
  String shrRevokedS3AccessKey(String p0) {
    return '已吊销 S3 访问密钥「$p0」';
  }

  @override
  String get shrBucketNameMustBe3 => '桶名须为 3–63 位小写字母、数字、点或连字符，不能含连续点或 IP 地址';

  @override
  String get shrOwnerUsernameIsRequired => '请填写归属账号';

  @override
  String get shrDatasetLayoutRequiresAnExisting =>
      'DATASET 只读叠加模式必须指定已有 ZFS 数据集名（如 tank/photos）';

  @override
  String shrSavedS3Bucket(String p0) {
    return '已保存 S3 存储桶「$p0」';
  }

  @override
  String get shrEditS3Bucket => '编辑 S3 存储桶';

  @override
  String get shrBucketNameLowercaseDns => '存储桶名称（小写 DNS 规范）';

  @override
  String get shrBucketLayout => '存储布局模式';

  @override
  String get shrBucketStandardReadWrite => 'BUCKET（标准读写原生 S3 桶）';

  @override
  String get shrDatasetReadOnlyOverlayOn => 'DATASET（将已有 SMB/NFS 数据集暴露为只读 S3）';

  @override
  String get shrExistingZfsDatasetRequired => '已有 ZFS 数据集名（必填）';

  @override
  String get shrNewZfsDatasetPathMust => '新建 ZFS 数据集路径（不可已存在；留空则自动托管）';

  @override
  String get shrBucketOwnerUsername => '归属账号（Owner）';

  @override
  String get shrEnabled => '启用此存储桶';

  @override
  String get shrNameAndUsernameAreRequired => '请填写密钥名称与所属账号';

  @override
  String shrIssuedS3Key(String p0) {
    return '已签发 S3 密钥「$p0」';
  }

  @override
  String get shrIssueS3Sigv4AccessKey => '签发 S3 SigV4 访问密钥';

  @override
  String get shrKeyName => '密钥备注名';

  @override
  String get shrBoundUsername => '关联 TrueNAS 账号';

  @override
  String get shrAllowManagingBucketsViaS3 => '允许经 S3 协议创建/删除存储桶';

  @override
  String get shrSaveYourS3SecretShown => '请立即保存 S3 Secret（仅显示一次）';

  @override
  String get shrOnceClosedThisSecretCannot =>
      '关闭此窗口后，Secret 将不会再展示，也不会写入 PoolDeck 本地存储或日志。';

  @override
  String get shrCopyPair => '复制密钥对';

  @override
  String get shrIHaveSavedIt => '我已妥善保存';

  @override
  String get shrReactorThreadsServersMustBe => '工作线程数（servers）须为 1–12 之间的整数';

  @override
  String get shrSavedS3ServiceSettings => '已保存 S3 全局服务配置';

  @override
  String get shrNativeS3ServiceSettings => '原生 S3 服务全局配置';

  @override
  String get shrS3Region => 'S3 区域名（Region）';

  @override
  String get shrManagedRootDatasetEG => '托管根数据集（如 tank/s3，供 CreateBucket 自动建桶）';

  @override
  String get shrReactorThreads112 => 'io_uring 工作线程数（1–12）';

  @override
  String get shrNfsExports => 'NFS 网络文件系统共享';

  @override
  String get shrIdealForLinuxServersProxmox =>
      '适合 Linux 服务器、Proxmox 虚拟化宿主机及 Apple TV / 播放器高速挂载。';

  @override
  String get shrNoNfsExportsConfiguredYet => '暂无 NFS 共享导出。';

  @override
  String get shrAddNfsShare => '新建 NFS 共享';

  @override
  String get shrBlockStorageMonitorIscsiNvme => '块存储只读监控 (iSCSI / NVMe-oF)';

  @override
  String get shrBlockStorageMonitorIscsi => '块存储只读监控 (iSCSI)';

  @override
  String shrActiveSessionsTargets(String p0, String p1) {
    return '活跃会话 $p0 个 • 已配置目标 $p1 个';
  }

  @override
  String shrActive(String p0) {
    return '$p0 活跃';
  }

  @override
  String shrIscsiTargetsExtentsSessions(String p0, String p1, String p2) {
    return 'iSCSI：$p0 个 Target / $p1 个 Extent / $p2 个实时连接';
  }

  @override
  String shrNvmeOfSubsystemsNamespacesSessions(
    String p0,
    String p1,
    String p2,
  ) {
    return 'NVMe-oF：$p0 个 Subsystem / $p1 个 Namespace / $p2 个实时连接';
  }

  @override
  String get shrMonitorLiveIscsiNvmeOf =>
      '提示：iSCSI 与 NVMe-oF 块存储会话可在此实时巡检；启停服务可跳转「系统服务」，复杂 LUN/Portal/Initiator 编排建议在官方 TrueNAS WebUI 中完成。';

  @override
  String get shrManageInSystemServices => '前往系统服务启停 iSCSI / NVMe-oF';

  @override
  String get shrUnrestrictedAnyHost => '⚠️ 全网开放 (建议限制网段)';

  @override
  String get shrRo => '只读 RO';

  @override
  String get shrRw => '读写 RW';

  @override
  String get shrNfsShareDeleted => 'NFS 共享已删除';

  @override
  String get shrNfsShareSaved => 'NFS 共享已保存';

  @override
  String get shrEditNfsShare => '编辑 NFS 共享';

  @override
  String get shrNewNfsShare => '新建 NFS 共享';

  @override
  String get shrConfigureExportPathAndAllowed =>
      '配置 Linux / Proxmox / 虚拟化主机挂载路径与网段权限';

  @override
  String get shrExportPathMnt => '导出目录路径 (/mnt/...)';

  @override
  String get shrComment => '说明备注';

  @override
  String get shrEGProxmoxVmStore => '例如：Proxmox 虚拟机存储 / Apple TV 影音';

  @override
  String get shrQuickLanSubnetPresets => '快速限定访问网段（推荐，防全网暴露）';

  @override
  String get shrAuthorizedNetworksCidr => '允许网段 CIDR（逗号分隔）';

  @override
  String get shrAuthorizedHostsOptional => '允许指定主机 IP（可选，逗号分隔）';

  @override
  String get shrReadOnlyExport => '只读模式 (Read-Only)';

  @override
  String get shrProUserGroupMapping => '专业参数：身份映射 (Maproot / Mapall)';

  @override
  String get shrOptionalMaprootMapall => '留空默认按客户端 UID 映射';

  @override
  String get shrLoadingLiveSmbStatus => '正在读取实时 SMB 连接状态…';

  @override
  String shrActiveClientSOpenFile(String p0, String p1) {
    return '$p0 台活跃客户端 · $p1 个已打开文件';
  }

  @override
  String get shrActiveSmbSessionsOpenFiles => '实时 SMB 连接与文件占用';

  @override
  String get shrLiveReadOnlySmbStatus =>
      '通过官方 smb.status 实时查询局域网挂载会话与占用文件，方便排查“文件被占用无法删除”。';

  @override
  String shrConnectedClients(String p0) {
    return '已连接设备 ($p0)';
  }

  @override
  String get shrNoActiveSmbClientSessions => '当前没有活跃的 SMB 客户端连接。';

  @override
  String get shrCipher => '加密';

  @override
  String shrOpenFilesLocks(String p0) {
    return '已打开文件 / 锁 ($p0)';
  }

  @override
  String get shrNoOpenFileLocks => '当前没有被占用的打开文件。';

  @override
  String get shrDefaultShareDefaultShare => '默认通用共享 (DEFAULT_SHARE)';

  @override
  String get shrMacosTimeMachineTimemachineShare =>
      'macOS 时间机器备份 (TIMEMACHINE_SHARE)';

  @override
  String get shrMultiProtocolSmbNfs => '多协议共享 SMB+NFS (MULTIPROTOCOL_SHARE)';

  @override
  String get shrPrivateUserDatasets => '每用户独立私人目录 (PRIVATE_DATASETS_SHARE)';

  @override
  String get shrLegacyShareSupportsGuestOk => '传统兼容共享 (LEGACY_SHARE · 支持访客)';

  @override
  String get shrSmbShareSettingsUpdated => 'SMB 共享配置已更新';

  @override
  String get shrSmbShareAclSaved => 'SMB Share ACL 已保存';

  @override
  String shrEditSmbShare(String p0) {
    return '编辑 SMB 共享「$p0」';
  }

  @override
  String get shrProtectedDatasetEditsHereOnly =>
      '此共享关联受保护的复杂 ACL 数据集：此处仅编辑 SMB 共享层属性，不会改动底层文件系统 ACL。';

  @override
  String get shrShareEnabled => '启用此 SMB 共享';

  @override
  String get shrShareName => '共享名称';

  @override
  String get shrDescriptionComment => '共享备注说明';

  @override
  String get shrOfficialPurposePreset => '官方用途预设 (Purpose)';

  @override
  String get shrEnableGlobalSmbAppleSmb2 =>
      '开启时间机器共享前，需先在全局 SMB 设置中启用 Apple SMB2/3 扩展 (aapl_extensions)。';

  @override
  String get shrAppleSmb23ExtensionsEnabled => '已启用 Apple SMB2/3 协议扩展。';

  @override
  String get shrEnable => '一键开启';

  @override
  String get shrAllowGuestAccessGuestok => '允许匿名访客访问 (Guest OK)';

  @override
  String get shrDisableToPreventUnauthenticatedLan => '关闭可消除局域网免密读写安全隐患（推荐关闭）';

  @override
  String get shrGuestOkIsAvailableUnder => '仅在用途预设为 LEGACY_SHARE 时允许开启匿名访客访问';

  @override
  String get shrAccessBasedShareEnumerationAbe => '隐藏无权访问的文件与目录 (ABE)';

  @override
  String get shrBrowsableToNetworkClients => '在网络邻居中可见 (Browsable)';

  @override
  String get shrProSmbShareAcl => '专业设置：SMB 共享级权限 (Share ACL)';

  @override
  String shrEntriesSeparateFromZfsFilesystem(String p0) {
    return '$p0 条入口规则（独立于底层 ZFS 文件系统 ACL）';
  }

  @override
  String get shrSaveShareAcl => '仅保存 Share ACL';

  @override
  String get shrReviewSave => '预览并保存共享设置';

  @override
  String get shrLoadingWebshareConfiguration => '正在读取 WebShare 共享配置…';

  @override
  String get shrWebshareBrowserShares => 'WebShare 网页文件共享';

  @override
  String get shrBrowserNativeFileSharingBacked =>
      '免挂载 SMB/NFS，直接在浏览器浏览和上传文件，并原生联动 TrueSearch 索引与可选 AI MCP 助手接入。';

  @override
  String shrTruesearchReadyIndexed(String p0) {
    return 'TrueSearch 运行中 ($p0 条索引)';
  }

  @override
  String get shrTruesearchStopped => 'TrueSearch 未启动';

  @override
  String shrPasskey(String p0) {
    return 'Passkey: $p0';
  }

  @override
  String get shrAiMcpCreate => 'AI MCP (可建新文件)';

  @override
  String get shrAiMcpReadOnly => 'AI MCP (只读)';

  @override
  String get shrNoWebshareEntriesConfiguredYet => '暂无 WebShare 共享条目。';

  @override
  String get shrHomeBase => '用户主目录根';

  @override
  String get shrAddWebshare => '新建 WebShare';

  @override
  String get shrSearchPasskeyMcp => '索引 / Passkey / AI MCP 设置';

  @override
  String get shrOpenWebui => '浏览器打开';

  @override
  String shrDeletedWebshare(String p0) {
    return '已删除 WebShare 共享「$p0」';
  }

  @override
  String get shrNameIsRequired => '请填写共享名称';

  @override
  String get shrPathMustStartWithMnt => '路径必须位于 /mnt/<pool>/ 下且不能包含 ..';

  @override
  String shrSavedWebshare(String p0) {
    return '已保存 WebShare「$p0」';
  }

  @override
  String get shrEditWebshare => '编辑 WebShare 共享';

  @override
  String get shrNewWebshare => '新建 WebShare 共享';

  @override
  String get shrZfsPathMnt => 'ZFS 目录路径（/mnt/...）';

  @override
  String get shrUserHomeBase => '设为用户主目录根（is_home_base）';

  @override
  String get shrAtMostOneWebshareMay => '全系统至多可将一个 WebShare 设为用户主目录根目录';

  @override
  String get shrSavedGlobalWebshareSettings => '已保存 WebShare 全局设置';

  @override
  String get shrWebshareAiMcpSettings => 'WebShare 全局与 AI MCP 设置';

  @override
  String get shrEnableTruesearchIndexing => '启用 TrueSearch 文件索引';

  @override
  String get shrBuildsLocalSpotlightCompatibleIndex =>
      '为所有 WebShare 共享构建本地检索索引，支持毫秒级模糊搜文件';

  @override
  String get shrPasskeyPolicy => 'Passkey 通行密钥认证策略';

  @override
  String get shrEnabledOptional => '允许使用 Passkey（推荐）';

  @override
  String get shrRequired => '强制仅限 Passkey 登录';

  @override
  String get shrDisabled => '禁用 Passkey';

  @override
  String get shrEnableWebshareAiMcpServer => '启用 WebShare AI 助手 (MCP 服务)';

  @override
  String get shrLetsAuthorizedUsersConnectAn =>
      '允许授权组用户通过 Model Context Protocol 将 AI 助手连接到自己的 WebShare 文件';

  @override
  String get shrAllowAiAssistantToCreate => '允许 AI 助手新建文件/目录（默认只读）';

  @override
  String get shrEvenWhenEnabledTruenasStrictly =>
      '即使开启也只能创建新文件，TrueNAS 服务端硬性禁止 AI 覆盖、改名或删除已有文件';

  @override
  String stgPoolImportedOnline(String p0) {
    return '存储池「$p0」已成功导入上线';
  }

  @override
  String get stgImportExistingZfsPool => '导入已有 ZFS 存储池';

  @override
  String get stgScanAndImportUnmountedZfs => '扫描并上线存量 ZFS 池，保留原有数据';

  @override
  String get stgScansAttachedDrivesForExported =>
      '自动扫描本机硬盘中尚未挂载的存量 ZFS 池，按原有结构直接挂载上线，保留已有数据。';

  @override
  String get stgNoUnimportedZfsPoolsDetected => '未扫描到可导入的离线 ZFS 存储池。';

  @override
  String get stgImport => '导入池';

  @override
  String get stgRescan => '重新扫描';

  @override
  String stgAttachedToPoolMirror(String p0, String p1) {
    return '已将 $p0 附加至存储池「$p1」镜像';
  }

  @override
  String stgAttachMirrorDisk(String p0) {
    return '加盘构建 / 扩展镜像 ($p0)';
  }

  @override
  String get stgThisPoolUsesRaidzVdevs =>
      '当前池的数据 Vdev 为 RAIDZ 架构，不支持通过 pool.attach 转镜像（仅支持单盘 Stripe 或 Mirror 扩展）。';

  @override
  String get stgTargetDataVdev => '目标数据 Vdev';

  @override
  String stgNoUnusedDiskWithCapacity(String p0) {
    return '没有找到容量 >= $p0 的空闲硬盘。';
  }

  @override
  String get stgUnusedDiskCapacityVerified => '选择空闲硬盘 (容量已校验达标)';

  @override
  String get stgWarningAllExistingDataOn =>
      '高危提醒：新选中的空闲盘将被彻底格式化清空并同步镜像数据，请确认盘内无未备份文件。';

  @override
  String get stgReviewAttach => '预览并加盘镜像';

  @override
  String stgZfsFeatureFlagsUpgradedOn(String p0) {
    return '存储池「$p0」ZFS 特性已升级至最新版';
  }

  @override
  String stgUpgradeZfsFeatureFlags(String p0) {
    return '升级 ZFS 特性版本 ($p0)';
  }

  @override
  String get stgIrreversibleOneWayUpgradeOnce =>
      '单向不可逆警示：升级 ZFS 特性标志后，此存储池将无法再被旧版本 TrueNAS、FreeNAS 或较旧的 OpenZFS 系统导入。如近期不打算回滚系统版本，可安全升级。';

  @override
  String get stgIUnderstandThisUpgradeIs => '我已了解此操作单向不可逆，且不需要退回旧版 TrueNAS';

  @override
  String get stgReviewUpgrade => '预览并升级';

  @override
  String stgPoolDestroyed(String p0) {
    return '存储池「$p0」已销毁并移除';
  }

  @override
  String stgPoolExportedSafely(String p0) {
    return '存储池「$p0」已安全导出（盘上数据已保留）';
  }

  @override
  String get stgDefaultSafeModeDestroyFalse =>
      '默认安全模式（destroy=false）仅将存储池干净卸载并保留盘上所有数据，方便搬迁硬盘或维护机箱；下一步需输入池名二次确认。';

  @override
  String get stgDeleteShareConfigsOnThis => '同时清理关联的 SMB/NFS 共享配置 (cascade)';

  @override
  String get stgRestartServicesUsingThisPool =>
      '自动重启占用池的后台服务 (restart_services)';

  @override
  String get stgDestroyAllDataOnDrives => '同时永久销毁盘上全部数据 (destroy=true)';

  @override
  String get stgDangerKeepOffUnlessWiping => '高危：默认保持关闭！开启后所有数据将无法找回。';

  @override
  String get stgNextConfirmPoolName => '下一步输入池名确认';

  @override
  String get stgPoolLifecycleOperations => '存储池生命周期管理';

  @override
  String get stgExpandAttachMirrorZfsUpgrade => '在线扩容 • 加盘镜像 • ZFS 特性升级 • 安全导出';

  @override
  String get stgZfsUpgrade => '有 ZFS 升级';

  @override
  String get stgNewOpenzfsFeatureFlagsAre =>
      '检测到当前存储池支持新的 OpenZFS 特性标志（升级为单向不可逆操作，非必须）。';

  @override
  String stgPoolExpanded(String p0) {
    return '存储池「$p0」在线扩容已完成';
  }

  @override
  String get stgExpandPool => '在线扩容 (Expand)';

  @override
  String get stgAttachMirror => '加盘转镜像 (Attach)';

  @override
  String get stgUpgradeZfs => '升级 ZFS 特性';

  @override
  String get stgExportPool => '安全导出 / 断开池';

  @override
  String get stgScrutinyConfiguredButUnreachableUsing =>
      '已配置 Scrutiny 但暂不可达（已回退原生遥测）';

  @override
  String get stgNoScrutinyInstanceDetectedLink =>
      '未检测到 Scrutiny 实例；若已独立部署或经反代暴露，可手动关联只读地址查看 05/C5/C6 与 NVMe 寿命。';

  @override
  String get stgLinkUrl => '关联地址';

  @override
  String get stgPassed => 'SMART 正常';

  @override
  String get stgSmartFailed => 'SMART 故障';

  @override
  String get stgScrutinyWarn => 'Scrutiny 预警';

  @override
  String get stgCritical => '双重高危';

  @override
  String stgScrutinyDeepSmart(String p0) {
    return 'Scrutiny 深度 SMART 遥测 ($p0)';
  }

  @override
  String get stgPowerOn => '通电时长';

  @override
  String get stgPowerCycles => '通电次数';

  @override
  String get stgFirmware => '固件';

  @override
  String get stgTotalWritten => '累计写入 (TBW)';

  @override
  String get stgLoadingDetailedSmartAttributes => '正在拉取完整 SMART 属性明细…';

  @override
  String stgNvmeRemainingEnduranceUsed(String p0, String p1) {
    return 'NVMe 预估剩余寿命：$p0%（已用 $p1%）';
  }

  @override
  String get stgAvailableSpare => '可用冗余块';

  @override
  String get stgMediaErrors => '介质校验错误';

  @override
  String get stgCriticalWarn => '严重警告位';

  @override
  String get stg05Reallocated => '05 重映射扇区';

  @override
  String get stgC5Pending => 'C5 待映射扇区';

  @override
  String get stgC6Uncorrectable => 'C6 无法修正';

  @override
  String get stgBbReportedUnc => 'BB 报告不可纠错';

  @override
  String get stgBcCmdTimeout => 'BC 指令超时';

  @override
  String stgFlaggedScrutinyAttributes(String p0) {
    return 'Scrutiny 标记的异常属性 ($p0)';
  }

  @override
  String get stgSourceAutoDetectedScrutinyRead => '数据源：自动发现本机 Scrutiny 只读 API';

  @override
  String stgSourceCustomScrutiny(String p0) {
    return '数据源：自定义 Scrutiny ($p0)';
  }

  @override
  String get stgConfigure => '更改地址';

  @override
  String get stgConfigureScrutinyReadOnlyEndpoint => '配置 Scrutiny 只读数据源';

  @override
  String get stgPooldeckAutoDiscoversScrutinyInstalled =>
      'PoolDeck 默认会自动发现本机已安装的 Scrutiny 应用。若 Scrutiny 部署在自定义端口或反代 HTTPS，请填写基础地址（留空则恢复自动发现）：';

  @override
  String get stgScrutinyBaseUrl => 'Scrutiny 基础地址';

  @override
  String get stgSecurityReadOnlyGetOnly =>
      '安全策略：纯只读 GET 请求；HTTPS 遵循 TOFU 证书校验；明文 HTTP 仅限局域网 / Tailscale 地址。';

  @override
  String get stgTestSave => '测试并保存';

  @override
  String stgTriggeredNow(String p0) {
    return '已立即触发「$p0」自检';
  }

  @override
  String stgDeletedSMAR(String p0) {
    return '已删除 S.M.A.R.T. 自检计划「$p0」';
  }

  @override
  String get stgNoSchedulesYetShortLong => '暂未配置定时硬盘自检 · 支持短检 / 长检 / 运输模式';

  @override
  String stgSMART(String p0) {
    return '已配置 $p0 项 S.M.A.R.T. 自检 · 序列号锁定防盘符漂移，NVMe 自动避让';
  }

  @override
  String get stgScheduledSMAR => '定时 S.M.A.R.T. 硬盘自检（短 / 长 / 运输）';

  @override
  String get stgNone => '未设置';

  @override
  String stgActive(String p0) {
    return '$p0 项';
  }

  @override
  String get stgSchedulesShortLongAndConveyance =>
      '通过 TrueNAS 官方定时任务（cronjob.*）按硬盘序列号调度 smartctl 自检，支持短检、长检与运输模式。';

  @override
  String get stgLockedApiDrift => '接口变动已锁定';

  @override
  String get stgAddSMAR => '新建 S.M.A.R.T. 自检计划';

  @override
  String get stgInstallScrutinyForHistory => '去应用市场装 Scrutiny 看历史曲线';

  @override
  String stgScrutinyLinked(String p0) {
    return 'Scrutiny 已融合 ($p0 盘)';
  }

  @override
  String get stgLinkScrutinyUrl => '关联 Scrutiny 地址';

  @override
  String get stgNoticeBreakingCronjobSchemaDrift =>
      '提示：检测到当前 TrueNAS 版本的 cronjob.* 写接口存在破坏性参数变动，相关写按钮已自动置灰加锁保护。';

  @override
  String get stgRecommendedScheduleAWeeklyShort =>
      '建议至少配置一条「每周短检」与一条「每月长检（避开 Scrub 日）」，新买机械硬盘到货后可运行一次「运输检测 (Conveyance)」。';

  @override
  String get stgSystemCronTask => '系统定时任务';

  @override
  String get stgRunNow => '立即自检一次';

  @override
  String get stgPleaseSelectAtLeast1 => '请至少勾选 1 块目标硬盘。';

  @override
  String stgSavedSMAR(String p0) {
    return 'S.M.A.R.T. 自检计划（$p0）已保存';
  }

  @override
  String get stgScheduleSMAR => '新建定时 S.M.A.R.T. 硬盘自检';

  @override
  String get stgEditSMAR => '编辑 S.M.A.R.T. 硬盘自检';

  @override
  String get stgPoweredByOfficialTruenasCron =>
      '基于 TrueNAS 官方定时任务与内置 smartctl，盘符变动不跑偏';

  @override
  String get stgSelfTestMode => '选择自检模式';

  @override
  String get stgTargetDrives => '检测目标盘位';

  @override
  String get stgNoPhysicalDisksAvailable => '未获取到物理硬盘列表。';

  @override
  String get stgNvmeDoesNotSupportConveyance => 'NVMe 不支持运输检测，已自动跳过';

  @override
  String get stgCustomLabelOptional => '自定义备注（可选）';

  @override
  String get stgEGWeeklyDataPool => '例如：主力数据池每周短检';

  @override
  String get stgWeeklySun0200 => '每周日 02:00';

  @override
  String get stgMonthly15th0300 => '每月 15 日 03:00（错峰）';

  @override
  String get stgEnabled => '启用此定时自检';

  @override
  String get stgHideStdoutAvoidMailNoise => '静默标准输出（避免成功日志刷屏邮件）';

  @override
  String get stgTransparentCommandPreview => '将写入 TrueNAS 的透明命令预览';

  @override
  String get stgPreviewSaveSchedule => '预览并保存自检计划';

  @override
  String get stgEncryptedLocked => '已加密锁定';

  @override
  String get stgEncrypted => '已加密解锁';

  @override
  String stgShareS(String p0) {
    return '$p0 项共享';
  }

  @override
  String stgChildRen(String p0) {
    return '$p0 个子数据集';
  }

  @override
  String get stgUnlockDataset => '解锁加密数据集';

  @override
  String get stgLockDataset => '锁定加密数据集';

  @override
  String get stgBrowse => '浏览文件';

  @override
  String get stgSnapshots => '版本历史';

  @override
  String get stgProperties => 'ZFS 属性';

  @override
  String stgZfsDatasets(String p0) {
    return 'ZFS 数据集层级 ($p0)';
  }

  @override
  String get stgManageQuotasCompressionEncryptedUnlock =>
      '管理目录配额、压缩算法、加密卷解锁及底层子数据集';

  @override
  String get stgNewSpaceDataset => '新建空间 / 数据集';

  @override
  String get stgNoUserDatasetsFoundOn => '当前存储池下尚无用户数据集。';

  @override
  String get stgIxAppsSystemReadOnly => 'ix-apps / .system（只读保护，防误删系统元数据）';

  @override
  String get stgNoZvolBlockVolumesPresent =>
      '暂无 ZVOL 块存储卷（通常由虚拟机磁盘或 iSCSI 块设备创建）。';

  @override
  String virtStartedLxcContainer(String p0) {
    return '已启动 LXC 容器「$p0」';
  }

  @override
  String virtStoppedLxcContainer(String p0) {
    return '已停止 LXC 容器「$p0」';
  }

  @override
  String get virtSafeDefaultKeepsRecursiveFalse =>
      '安全默认关闭递归删除（recursive=false）：若容器根数据集下存在子数据集或快照，服务端将拒绝删除以防误毁数据。';

  @override
  String get virtForceStopIfStillRunning => '若容器仍在运行则先强制停止（force）';

  @override
  String get virtAlsoPermanentlyDestroyChildDatasets =>
      '同时永久销毁子数据集、快照与克隆（recursive，不可恢复）';

  @override
  String get virtContinue => '继续预览';

  @override
  String virtDeletedLxcContainer(String p0) {
    return '已删除 LXC 容器「$p0」';
  }

  @override
  String get virtLxcSystemContainers => 'LXC 系统容器';

  @override
  String get virtGlobalLxcSettings => '全局 LXC 存储池与网桥设置';

  @override
  String get virtDeployImageInWebui => '前往 WebUI 拉镜像新建';

  @override
  String get virtNoLxcSystemContainersOn =>
      '当前尚未创建 LXC 系统容器。可点击上方前往原生 WebUI 从镜像库创建后回到此处统一运维。';

  @override
  String get virtUnlimitedRam => '不限内存';

  @override
  String get virtForceKill => '强杀';

  @override
  String get virtEdit => '编辑资源';

  @override
  String get virtMemoryCapMustBeAn => '内存上限需为 ≥ 20 的整数（MiB），留空表示不限制';

  @override
  String get virtShutdownTimeoutMustBeBetween => '关机超时需在 5 ~ 300 秒之间';

  @override
  String virtUpdatedContainer(String p0) {
    return '已更新容器「$p0」配置';
  }

  @override
  String virtEditLxcContainer(String p0) {
    return '编辑 LXC 容器 · $p0';
  }

  @override
  String get virtDescription => '容器描述';

  @override
  String get virtMemoryLimitMibBlankUnlimited => '内存硬上限（MiB，留空为不限）';

  @override
  String get virtCpuSetOptionalEG => 'CPU 核心绑定（可选，如 0-3）';

  @override
  String get virtShutdownTimeout5300s => '优雅关机超时（5–300 秒）';

  @override
  String get virtAutostartOnBoot => '随宿主机开机自动启动';

  @override
  String get virtUpdatedGlobalLxcSettings => '已更新全局 LXC 设置';

  @override
  String get virtPreferredPool => '默认容器存储池';

  @override
  String get virtUnset => '未指定';

  @override
  String get virtDefaultBridge => '默认网络网桥';

  @override
  String get virtAutoUnset => '自动 / 未指定';

  @override
  String get virtIpv4BridgeCidr => '默认 IPv4 网桥 CIDR';

  @override
  String get virtIpv6BridgeCidr => '默认 IPv6 网桥 CIDR';

  @override
  String virtSentCommandTo(String p0, String p1) {
    return '已向虚拟机「$p1」发送指令 ($p0)';
  }

  @override
  String virtWebConsoleUnavailableFor(String p0, String p1) {
    return '无法打开「$p0」的网页控制台：$p1（请在虚拟机 DISPLAY 设备中开启 Web 接口）';
  }

  @override
  String virtNoLiveNovncWebConsole(String p0) {
    return '未获取到「$p0」的 noVNC 网页控制台地址（请确认已开机并挂载已启用 Web 的 DISPLAY 设备）。';
  }

  @override
  String virtOpenedNovncConsoleFor(String p0) {
    return '已拉起「$p0」的 noVNC 网页控制台';
  }

  @override
  String virtCouldNotOpenBrowserAutomatically(String p0) {
    return '无法自动打开浏览器，可复制地址手动访问：$p0';
  }

  @override
  String get virtCopyUrl => '复制地址';

  @override
  String virtClonedVmAs(String p0) {
    return '已克隆虚拟机「$p0」';
  }

  @override
  String get virtAlsoPermanentlyDestroyAttachedZvol =>
      '同时永久销毁关联 ZVOL 虚拟磁盘（默认保留磁盘以防误删）';

  @override
  String virtDeletedVm(String p0) {
    return '已删除虚拟机「$p0」';
  }

  @override
  String get virtKvmReady => 'KVM 硬件虚拟化就绪';

  @override
  String get virtKvmUnavailable => '未检测到硬件虚拟化';

  @override
  String virtFreeRamGib(String p0) {
    return '可用内存 $p0 GiB';
  }

  @override
  String virtRunning(String p0, String p1) {
    return '运行中 $p0 / $p1';
  }

  @override
  String get virtNewVm => '新建虚拟机';

  @override
  String get virtNoKvmVirtualMachinesYet => '当前尚未创建 KVM 虚拟机';

  @override
  String get virtDeployHomeAssistantUbuntuWindows =>
      '支持 Home Assistant、Ubuntu、Windows 11 与软路由向导一键部署，并内置 noVNC 网页控制台入口。';

  @override
  String get virtIncusInstancesReadOnly => 'Incus 实例（只读）';

  @override
  String virtExperimentalInstanceSStrictlyRead(String p0) {
    return '检测到 $p0 个实验性实例 · 仅记录与只读观测，不执行写入';
  }

  @override
  String get virtReadOnly => '只读记录';

  @override
  String get virtIncusInstancesOnThisTruenas =>
      '当前系统的 Incus 实例处于实验阶段，此处以只读方式展示运行状态。';

  @override
  String get virtNoIncusInstancesDetectedOn => '当前 NAS 上未发现 Incus 实例。';

  @override
  String get virtStopped => '已关机';

  @override
  String get virtError => '异常';

  @override
  String get virtAutostart => ' · 开机自启';

  @override
  String get virtWebConsoleNovnc => '网页控制台 (noVNC)';

  @override
  String get virtShutdown => '优雅关机';

  @override
  String get virtStart => '开机';

  @override
  String get virtPowerOff => '强行断电';

  @override
  String virtDevices(String p0) {
    return '硬件设备 ($p0)';
  }

  @override
  String get virtAttachedVirtualHardware => '已挂载虚拟硬件';

  @override
  String get virtNewVmName => '新虚拟机名称';

  @override
  String virtMacGenerationFailed(String p0) {
    return '生成 MAC 失败：$p0';
  }

  @override
  String virtVmCreatedWithDeviceS(String p0, String p1) {
    return '虚拟机「$p0」已创建（含 $p1 个硬件设备）';
  }

  @override
  String get virtCreateKvmVirtualMachine => '新建 KVM 虚拟机';

  @override
  String get virtStartFromAPlainLanguage => '选择大白话场景预设一键配齐，也可按需微调虚拟硬件参数';

  @override
  String get virtQuickOsPresets => '快捷系统预设';

  @override
  String get virtVmName => '虚拟机名称';

  @override
  String get virtPleaseEnterAVmName => '请输入虚拟机名称';

  @override
  String get virtLettersDigitsHyphensAndUnderscores => '仅支持字母、数字、横杠和下划线';

  @override
  String get virtDescriptionOptional => '用途备注（可选）';

  @override
  String get virtVcpus => '虚拟 CPU 插槽';

  @override
  String get virtMin1 => '至少 1';

  @override
  String get virtCores => '核心数';

  @override
  String virtMax(String p0) {
    return '上限 $p0';
  }

  @override
  String get virtThreads => '线程数';

  @override
  String get virtMemoryMib => '内存大小 (MiB)';

  @override
  String virtHostAvailableRamGibMib(String p0, String p1) {
    return '宿主机当前可用空闲内存约 $p0 GiB ($p1 MiB)';
  }

  @override
  String get virtMinimum256Mib => '至少需要 256 MiB 内存';

  @override
  String virtExceedsHostAvailableRamMib(String p0) {
    return '超出宿主机当前空闲内存 ($p0 MiB)';
  }

  @override
  String get virtBootloader => '引导固件 (Bootloader)';

  @override
  String get virtStartAutomaticallyOnNasBoot => '随 TrueNAS 开机自动启动';

  @override
  String get virtInitialVirtualHardware => '一步挂载初始虚拟硬件';

  @override
  String get virtAttachExistingZvolDiskOptional => '挂载现有 ZVOL 虚拟磁盘（可选）';

  @override
  String get virtNoneForNowAttachLater => '暂不挂载磁盘（稍后在设备管理中添加）';

  @override
  String get virtInstallationIsoPathOptional => '系统安装 ISO 镜像路径（可选）';

  @override
  String get virtAttachVirtioNetworkAdapter => '挂载 VirtIO 虚拟网卡';

  @override
  String get virtAttachToHostNicBridge => '桥接/绑定物理网卡或网桥';

  @override
  String get virtRecommendedAttachToBr0Bridge =>
      '推荐绑定网桥 br0 以让虚拟机与 NAS 宿主机直接互通';

  @override
  String get virtMacAddressAutoIfEmpty => 'MAC 地址（留空自动生成）';

  @override
  String get virtRandom => '随机生成';

  @override
  String get virtAttachNovncWebDisplayDevice => '启用 noVNC 网页显示设备';

  @override
  String get virtAllowsOpeningTheLiveWeb => '开机后可直接点击「网页控制台」远程操作虚拟机屏幕';

  @override
  String get virtPreviewCreateVm => '预览并创建虚拟机';

  @override
  String virtVmUpdated(String p0) {
    return '虚拟机「$p0」配置已更新';
  }

  @override
  String get virtEditVirtualMachine => '编辑虚拟机配置';

  @override
  String get virtVmDeviceSaved => '虚拟硬件设备已保存';

  @override
  String virtDetached(String p0) {
    return '已解除挂载设备 ($p0)';
  }

  @override
  String get virtVmHardwareDevices => '虚拟硬件设备管理';

  @override
  String get virtNoVirtualDevicesAttachedYet => '当前尚未挂载硬件设备。';

  @override
  String get virtRemoveDevice => '移除设备';

  @override
  String get virtAttachNewDevice => '挂载新硬件设备';

  @override
  String get virtAttachDevice => '新增硬件设备';

  @override
  String virtEditDevice(String p0) {
    return '编辑硬件设备 #$p0';
  }

  @override
  String get virtDeviceType => '设备类型';

  @override
  String get virtSelectZvolDisk => '选择 ZVOL 磁盘';

  @override
  String get virtDiskPath => '设备路径';

  @override
  String get virtIsoImagePath => 'ISO 镜像路径';

  @override
  String get virtHostNicBridge => '宿主机网卡 / 网桥';

  @override
  String get virtMacAddress => 'MAC 地址';

  @override
  String get virtEnableNovncWeb => '开启 noVNC 网页访问';

  @override
  String get virtPreviewSaveDevice => '预览并保存设备';

  @override
  String get langOptionChinese => '中文';

  @override
  String uptimeDaysHours(String p0, String p1) {
    return '$p0 天 $p1 小时';
  }

  @override
  String uptimeHoursMinutes(String p0, String p1) {
    return '$p0 小时 $p1 分钟';
  }

  @override
  String uptimeMinutesOnly(String p0) {
    return '$p0 分钟';
  }

  @override
  String get refreshBadge5s => '5s 自动';

  @override
  String get refreshBadge15s => '15s 自动';

  @override
  String get refreshBadge30s => '30s 自动';

  @override
  String get refreshBadge60s => '60s 自动';

  @override
  String get refreshBadgeManual => '仅手动';

  @override
  String get refreshTitle5s => '实时（5 秒脉搏 / 30 秒全量）';

  @override
  String get refreshTitle15s => '标准（15 秒脉搏 / 60 秒全量，推荐）';

  @override
  String get refreshTitle30s => '节能（30 秒脉搏 / 2 分钟全量）';

  @override
  String get refreshTitle60s => '低频（60 秒脉搏 / 5 分钟全量）';

  @override
  String get refreshTitleManual => '仅手动刷新（仍保留实时告警推送）';

  @override
  String get catLabelMedia => '影音娱乐';

  @override
  String get catLabelPhotos => '相册影像';

  @override
  String get catLabelPhotography => '相册影像';

  @override
  String get catLabelStorage => '文件与存储';

  @override
  String get catLabelDownloads => '下载工具';

  @override
  String get catLabelNetworking => '网络与穿透';

  @override
  String get catLabelNetwork => '网络与穿透';

  @override
  String get catLabelSecurity => '安全与密钥';

  @override
  String get catLabelAuth => '身份认证';

  @override
  String get catLabelHomeAuto => '智能家居';

  @override
  String get catLabelHome => '家庭生活';

  @override
  String get catLabelProductivity => '效率笔记';

  @override
  String get catLabelAi => 'AI 与智能';

  @override
  String get catLabelDatabases => '数据库';

  @override
  String get catLabelDatabase => '数据库';

  @override
  String get catLabelMonitoring => '监控与日志';

  @override
  String get catLabelCameras => '安防监控';

  @override
  String get catLabelFinancial => '记账财务';

  @override
  String get catLabelFinance => '记账财务';

  @override
  String get catLabelDeveloper => '开发工具';

  @override
  String get catLabelDevelopment => '开发工具';

  @override
  String get catLabelGames => '游戏服务';

  @override
  String get catLabelGaming => '游戏服务';

  @override
  String get catLabelBooks => '电子书库';

  @override
  String get catLabelMusic => '音乐库';

  @override
  String get catLabelCommunication => '即时通讯';

  @override
  String get catLabelTools => '实用工具';

  @override
  String get catLabelUtilities => '实用工具';

  @override
  String get catLabelWeb => '网页服务';

  @override
  String get catLabelCloud => '私有云盘';

  @override
  String get catLabelAnalytics => '数据分析';

  @override
  String get catLabelEducation => '学习知识';

  @override
  String get catLabelCustom => '自定义应用';

  @override
  String get catLabelFitness => '运动健身';

  @override
  String get catLabelHealth => '健康医疗';

  @override
  String get catLabelManagement => '运维管理';

  @override
  String get catLabelSocial => '社交与社区';

  @override
  String get catLabelOthers => '其他应用';

  @override
  String get catLabelFallback => '社区工具';

  @override
  String get signpostNotificationsPro =>
      '需要自定义 SMTP 底层参数、接入 Telegram/Slack/Webhook 通道或按告警类别静音？';

  @override
  String get signpostSecurityPro =>
      '需要配置 ACME DNS 自动续签、修改静态 IP/网桥、NTP 服务器、API 密钥或启动环境回滚？';

  @override
  String get signpostProtectionPro =>
      '需要 Restic 去重加密库、ZFS 跨池/SSH 异地复制、Rsync 或 SSH 密钥链管理？';

  @override
  String get signpostStoragePro =>
      '需要查看底层 ZFS 数据集与块存储卷 (ZVOL) 或精细调整 S.M.A.R.T. 硬盘自检计划？';

  @override
  String get signpostSpacesPro =>
      '需要查看底层 ZFS 数据集树、解锁加密卷、配置 Linux/播放器 NFS 或管理用户组 GID？';

  @override
  String get signpostMobileOpsPro =>
      '需要管理系统服务 (SSH/NFS)、定时脚本、启动环境回滚、API 密钥或接口兼容诊断？';

  @override
  String get signpostAppsPro =>
      '需要运行独立虚拟机（软路由 / Home Assistant OS）、手动导入 Docker Compose 或管理第三方社区源？';

  @override
  String get svcTitleSmb => 'SMB 文件共享';

  @override
  String get svcDescSmb => 'Windows / macOS / 手机局域网共享访问';

  @override
  String get svcTitleSsh => 'SSH 远程终端';

  @override
  String get svcDescSsh => '命令行运维与 SFTP 传输（建议禁用密码登录）';

  @override
  String get svcTitleUps => 'UPS 断电保护';

  @override
  String get svcDescUps => '市电停电时自动安全刷盘关机，守护 ZFS 阵列';

  @override
  String get svcTitleNfs => 'NFS 网络文件系统';

  @override
  String get svcDescNfs => 'Linux / Proxmox / K8s / 影音播放器高速挂载';

  @override
  String get svcTitleFtp => 'FTP 文件传输';

  @override
  String get svcDescFtp => '传统 FTP / FTPS 传输服务（局域网按需启用）';

  @override
  String get svcTitleIscsi => 'iSCSI 块存储目标';

  @override
  String get svcDescIscsi => 'SAN 块级存储共享';

  @override
  String get svcTitleNvmeof => 'NVMe-oF 块存储';

  @override
  String get svcDescNvmeof => '高速 NVMe 网络块存储（NVMe-oF）';

  @override
  String get svcDescGeneric => 'TrueNAS 系统守护服务';

  @override
  String svcSshConfigBrief(String p0, String p1, String p2) {
    return '端口 $p0 · 密码登录：$p1 · Root:$p2';
  }

  @override
  String svcToggleStarted(String p0) {
    return '服务「$p0」已启动。';
  }

  @override
  String svcToggleStopped(String p0) {
    return '服务「$p0」已停止。';
  }

  @override
  String svcAutostartOn(String p0) {
    return '已将「$p0」开机自启设为开启。';
  }

  @override
  String svcAutostartOff(String p0) {
    return '已将「$p0」开机自启设为关闭。';
  }

  @override
  String get sysNavGroupAlerts => '告警与保护';

  @override
  String get sysNavGroupSecurity => '安全与体检';

  @override
  String get sysNavGroupNetwork => '网络与服务';

  @override
  String get sysNavGroupAutomation => '系统与自动化';

  @override
  String get sysTabTitleServices => '系统服务';

  @override
  String get sysTabTitleAutomation => '自动化与系统启动环境';

  @override
  String get sysTabTitleGeneral => '系统常规、密钥与接口诊断';

  @override
  String get sysTabTitleDefault => '系统管理';

  @override
  String get vmPresetHintHaos => '智能家居中枢推荐：2 vCPU / 4 GiB / UEFI / noVNC';

  @override
  String get vmPresetHintUbuntu => '通用 Linux 服务：2 vCPU / 4 GiB / UEFI / VirtIO';

  @override
  String get vmPresetHintWindows => '桌面/办公虚拟机：4 vCPU / 8 GiB / UEFI / noVNC';

  @override
  String get vmPresetTitleOpenwrt => '软路由 OpenWrt';

  @override
  String get vmPresetHintOpenwrt => '轻量旁路由：2 vCPU / 1 GiB / UEFI / VirtIO 网卡';

  @override
  String get auditGroupStorage => '存储与硬件健康';

  @override
  String get auditGroupProtection => '数据保护与灾备';

  @override
  String get auditGroupSecurity => '账号与网络安全';

  @override
  String get auditGroupRuntime => '应用与虚拟化运行时';

  @override
  String auditSummaryOkOnly(String p0, String p1) {
    return '$p0/$p1 项达标';
  }

  @override
  String auditSummaryOkWarn(String p0, String p1, String p2) {
    return '$p0/$p1 项达标 • $p2 项待处理';
  }

  @override
  String get auditSecPools => '存储池';

  @override
  String get auditSecSpaces => '共享空间';

  @override
  String get auditSecUsers => '家庭成员';

  @override
  String get auditSecSnapshots => '时光机快照';

  @override
  String get auditSecApps => '云应用';

  @override
  String get auditSecServices => '系统服务';

  @override
  String get auditSecSecurity => '安全防护';

  @override
  String get auditSecVms => '虚拟机';

  @override
  String get auditSecNetwork => '网络接口';

  @override
  String get auditSecCron => '定时任务';

  @override
  String get auditSecScripts => '启停脚本';

  @override
  String get auditSecNfs => 'NFS 共享';

  @override
  String get auditSecSystem => '系统';

  @override
  String get spacePresetPhotos => '家庭照片';

  @override
  String get spacePresetMedia => '影音库';

  @override
  String get spacePresetDocs => '文档资料';

  @override
  String get spacePresetBackup => '设备备份';

  @override
  String get spaceQuickCreateCollapse => '收起快速创建';

  @override
  String get spaceQuickCreateExpand => '先创建第一个家庭账号';

  @override
  String get spaceQuickUserHint => '登录名（如 xiaoming）';

  @override
  String get spaceQuickNickHint => '昵称（可选，如 小明）';

  @override
  String get spaceQuickPwdHint => '密码（至少 4 位）';

  @override
  String apiCompatRbacHiddenReason(String p0) {
    return '受当前只读/受限账号权限隐藏（非 $p0 版本 API 不兼容）';
  }

  @override
  String cronJobEnabledToast(String p0) {
    return '定时任务「$p0」已启用';
  }

  @override
  String cronJobPausedToast(String p0) {
    return '定时任务「$p0」已停用';
  }

  @override
  String poolAutoTrimOnToast(String p0) {
    return '已将「$p0」的 SSD Auto-TRIM 设为开启。';
  }

  @override
  String poolAutoTrimOffToast(String p0) {
    return '已将「$p0」的 SSD Auto-TRIM 设为关闭。';
  }

  @override
  String sec2faUserBound(String p0) {
    return '当前账号 ($p0)：已绑定 TOTP 密钥';
  }

  @override
  String sec2faUserUnbound(String p0) {
    return '当前账号 ($p0)：未绑定密钥';
  }

  @override
  String secTimezoneChip(String p0) {
    return '时区：$p0';
  }

  @override
  String get secTimezoneAuto => '自动';

  @override
  String genTimezoneHttpsSummary(String p0, String p1) {
    return '时区：$p0 · 强制 HTTPS：$p1';
  }

  @override
  String tlsCertSummaryActive(String p0, String p1, String p2) {
    return '当前 WebUI 证书：$p0$p1 · 共 $p2 张证书';
  }

  @override
  String tlsCertExpiredSuffix(String p0) {
    return '（已过期 $p0 天）';
  }

  @override
  String tlsCertDaysLeftSuffix(String p0) {
    return '（剩余 $p0 天）';
  }

  @override
  String get scrutinyUrlHint =>
      'http://192.168.1.50:30080 或 https://scrutiny.home.arpa';

  @override
  String protLifetimeKeep(String p0, String p1) {
    return '保留 $p0 $p1';
  }

  @override
  String get protUnitHour => '小时';

  @override
  String get protUnitDay => '天';

  @override
  String get protUnitWeek => '周';

  @override
  String get protUnitMonth => '个月';

  @override
  String get protUnitYear => '年';

  @override
  String protSnapTaskEnabled(String p0) {
    return '快照计划「$p0」已启用';
  }

  @override
  String protSnapTaskPaused(String p0) {
    return '快照计划「$p0」已暂停';
  }

  @override
  String protSnapTaskMeta(String p0, String p1) {
    return '递归包含子数据集：$p0 • 命名模板：$p1';
  }

  @override
  String protCloudSyncEnabled(String p0) {
    return '云同步「$p0」已启用';
  }

  @override
  String protCloudSyncPaused(String p0) {
    return '云同步「$p0」已暂停';
  }

  @override
  String get protWebdavOtherLabel => 'Other / Alist / 坚果云';

  @override
  String get protResticPwdRequired => '仓库加密密码 (必填，自动脱敏)';

  @override
  String get protResticPwdReset => '重置仓库密码 (留空保持)';

  @override
  String lxcSummaryBasic(String p0, String p1) {
    return '共 $p0 个容器 • $p1 个运行中';
  }

  @override
  String lxcSummaryWithPool(String p0, String p1, String p2) {
    return '共 $p0 个容器 • $p1 个运行中 • 默认池 $p2';
  }

  @override
  String s3SummaryBasic(String p0, String p1) {
    return '$p0 个存储桶 • 监听 $p1';
  }

  @override
  String s3SummaryWithRegion(String p0, String p1, String p2) {
    return '$p0 个存储桶 • 监听 $p1 • 区域 $p2';
  }

  @override
  String nfsSummaryRestricted(String p0) {
    return '共 $p0 条导出 • 均已设访问控制';
  }

  @override
  String nfsSummaryUnrestricted(String p0, String p1) {
    return '共 $p0 条导出 • ⚠️ $p1 条未限网段';
  }

  @override
  String nfsNetworksHostsMeta(String p0, String p1) {
    return '允许网段：$p0 • 允许主机：$p1';
  }

  @override
  String webshareSummaryCount(String p0, String p1, String p2) {
    return '$p0 个网页共享$p1$p2';
  }

  @override
  String get webshareTrueSearchTag => ' • TrueSearch 已启';

  @override
  String get webshareMcpTag => ' • AI MCP 已启';

  @override
  String acctUserProMeta(String p0, String p1, String p2) {
    return '登录 Shell：$p0 • SMB 认证：$p1 • SSH 公钥：$p2';
  }

  @override
  String acctUserSimpleMeta(String p0, String p1) {
    return '文件共享访问：$p0 • 账号状态：$p1';
  }

  @override
  String get acctUserSshSet => '已配置';

  @override
  String get acctUserSshNone => '未配置';

  @override
  String get acctUserLocked => '已停用';

  @override
  String get acctUserActive => '正常';

  @override
  String acctGroupSummary(String p0, String p1, String p2) {
    return '$p0 名成员$p1$p2';
  }

  @override
  String get acctGroupSmbTag => ' • SMB 组';

  @override
  String get acctGroupBuiltinTag => ' • 系统内置';

  @override
  String get acctGroupMembersNone => '暂无';

  @override
  String get statusEnabled => '已开启';

  @override
  String get statusClosed => '已关闭';

  @override
  String get statusOff => '关闭';

  @override
  String get statusDefault => '默认';

  @override
  String acctGroupMembersList(String p0) {
    return '组成员：$p0';
  }

  @override
  String get appsDescQbittorrent =>
      '纯净 BT / PT 下载器，直接保存到你的共享空间（底层走 TrueNAS 官方目录）。';

  @override
  String get appsDescOpenlist => '多网盘聚合与 WebDAV 挂载入口，将本地 NAS 文件夹与云盘统一展示。';

  @override
  String get syncCustomFolderIdHide => '收起';

  @override
  String get syncCustomFolderIdShow => '自定义 ID';

  @override
  String composeBlockedProtectedMount(String p0) {
    return '已拦截：挂载路径 $p0 属于「只读安全保护」数据集（含复杂原生 ACL），禁止自动改权。请改选可写空间或转为 Docker 命名卷。';
  }

  @override
  String get connLanHostHint => '192.168.1.50 或 192.168.1.50:8443';

  @override
  String get connRemoteHostHint => 'nas.tailnet.ts.net 或 nas.example.com:8443';

  @override
  String appEditProtectedBindWarn(String p0) {
    return '提示：检测到挂载受只读保护数据集（$p0），本次更新不会自动修改其原生 ACL。';
  }

  @override
  String get catFieldHintPrivatePwd => '已自动生成高强度随机密码供应用内部托管，通常无需手动记录。';

  @override
  String get catFieldHintImageVer => '保持官方默认推荐版本即可，切勿随意跨大版本降级。';

  @override
  String get catFieldHintMl => '开启本地人脸识别与智能搜图（会占用部分内存与 CPU/核显）。';

  @override
  String get dryRunConfirmDestructive => '确认高危执行';

  @override
  String get cmdSecAssets => '当前 NAS 资产';

  @override
  String get cmdSecActions => '快捷运维命令';

  @override
  String get cmdSecPages => '功能页面';

  @override
  String get cmdSearchPlaceholder => '搜索池、共享、虚拟机、网卡、快捷命令或页面…';

  @override
  String get cmdClearSearch => '清空搜索词';

  @override
  String get cmdCloseEsc => '关闭 (Esc)';

  @override
  String get cmdNoMatches => '未找到匹配资产或功能，试试「存储」「备份」「只读」「虚拟机」「网络」';

  @override
  String get cmdBadgePro => '专业';

  @override
  String get cmdHintMove => '选择';

  @override
  String get cmdHintRun => '执行';

  @override
  String cmdMatchCount(String p0) {
    return '$p0 项匹配';
  }

  @override
  String get cmdDiskUnused => '空闲盘';

  @override
  String cmdAssetPoolTitle(String p0) {
    return '存储池 · $p0';
  }

  @override
  String cmdAssetPoolSub(String p0, String p1) {
    return '$p0 · 已用 $p1% · 点击定位盘位';
  }

  @override
  String cmdAssetPoolKw(String p0, String p1) {
    return 'pool zfs storage $p0 $p1 存储池 硬盘';
  }

  @override
  String cmdAssetDiskTitle(String p0, String p1) {
    return '硬盘 · $p0 ($p1)';
  }

  @override
  String cmdAssetDiskKw(String p0) {
    return 'disk drive bay smart nvme hdd ssd $p0 硬盘 盘位';
  }

  @override
  String cmdAssetShareTitle(String p0) {
    return '共享空间 · $p0';
  }

  @override
  String cmdAssetShareKw(String p0) {
    return 'share smb folder $p0 共享 文件夹';
  }

  @override
  String cmdAssetAppTitle(String p0) {
    return '应用 · $p0';
  }

  @override
  String get cmdAssetAppUpgradeTag => ' · 有新版可升级';

  @override
  String cmdAssetAppKw(String p0) {
    return 'app docker container $p0 应用';
  }

  @override
  String cmdAssetVmTitle(String p0) {
    return '虚拟机 · $p0';
  }

  @override
  String cmdAssetVmKw(String p0) {
    return 'vm kvm $p0 虚拟机';
  }

  @override
  String cmdAssetLxcTitle(String p0) {
    return 'LXC 容器 · $p0';
  }

  @override
  String cmdAssetLxcKw(String p0) {
    return 'lxc container $p0 容器';
  }

  @override
  String cmdAssetNicTitle(String p0) {
    return '网卡 · $p0';
  }

  @override
  String cmdAssetNicKw(String p0) {
    return 'nic interface network ip $p0 网卡 网络';
  }

  @override
  String cmdAssetSvcTitle(String p0) {
    return '系统服务 · $p0';
  }

  @override
  String cmdAssetSvcKw(String p0) {
    return 'service daemon $p0 服务';
  }

  @override
  String get cmdActCareTitle => '打开一键系统护航包';

  @override
  String get cmdActCareSub => '一次配齐时区、NTP、强制 HTTPS、月度校验与 SSD TRIM';

  @override
  String get cmdActCareKw => 'care pack scrub trim smart ntp https 一键 护航 养护 自动';

  @override
  String get cmdActRefreshTitle => '立即刷新全部 NAS 状态';

  @override
  String get cmdActRefreshSub => '强制重新拉取存储池、共享、应用与系统告警';

  @override
  String get cmdActRefreshKw => 'refresh reload sync 刷新 同步';

  @override
  String get cmdActLockRoTitle => '锁定为只读保护模式';

  @override
  String get cmdActUnlockRoTitle => '解锁完整管理权限';

  @override
  String get cmdActLockRoSub => '本地立即锁定所有写操作（保留当前页面缓存，不重载）';

  @override
  String get cmdActUnlockRoSub => '恢复对当前 TrueNAS 服务器的写入控制';

  @override
  String get cmdActRoKw => 'readonly lock unlock safe 只读 锁定 解锁 安全';

  @override
  String get cmdActRestartSmbTitle => '重启 SMB 文件共享服务';

  @override
  String get cmdActRestartSmbSub => '预览并重启 SMB 守护进程以刷新网络共享会话';

  @override
  String get cmdActRestartSmbKw => 'restart smb cifs service 重启 共享 服务';

  @override
  String get cmdActRestartSmbOk => 'SMB 服务已重启';

  @override
  String cmdActScrubTitle(String p0) {
    return '前往校验存储池「$p0」';
  }

  @override
  String get cmdActScrubSub => '直达存储池盘位并执行数据完整性校验 (Scrub)';

  @override
  String cmdActScrubKw(String p0) {
    return 'scrub pool verify $p0 校验 体检 存储池';
  }

  @override
  String get cmdActActivityTitle => '打开活动中心（告警与后台任务）';

  @override
  String get cmdActActivitySub => '查看系统告警、实时进度任务与失败报错详情';

  @override
  String get cmdActActivityKw => 'activity alert job task queue 告警 任务 活动 中心 队列';

  @override
  String get cmdActThemeTitle => '切换浅色 / 深色外观主题';

  @override
  String get cmdActThemeSub => '即时在浅色工作台与深色夜间模式之间切换';

  @override
  String get cmdActThemeKw => 'theme dark light mode appearance 主题 深色 浅色 夜间 外观';

  @override
  String get cmdActWebuiTitle => '在浏览器中打开 TrueNAS 原生管理界面';

  @override
  String get cmdActWebuiKw => 'native webui truenas browser 原生 管理 界面 网页';

  @override
  String get cmdActModeTitle => '切换「简洁模式 / 专业模式」';

  @override
  String get cmdActModeSub => '立即在轻量大白话界面与完整 TrueNAS 专业运维台之间切换';

  @override
  String get cmdActModeKw => 'mode simple pro technical toggle 简洁 专业 模式 切换';

  @override
  String get cmdNavOverviewTitle => '总览与系统脉搏';

  @override
  String get cmdNavOverviewSub => '健康状态、CPU/内存/网速实时监控与告警';

  @override
  String get cmdNavOverviewKw =>
      'overview dashboard pulse cpu ram arc alerts 总览 监控 告警';

  @override
  String get cmdNavPoolsTitle => '存储池与硬盘盘位';

  @override
  String get cmdNavPoolsSub => '容量环、硬盘温度、四步换盘与数据健康校验';

  @override
  String get cmdNavPoolsKw =>
      'storage pool disk bay scrub trim zfs 存储 硬盘 盘位 换盘 扩容';

  @override
  String get cmdNavDatasetsTitle => '数据集树与 ZVOL（含加密卷解锁）';

  @override
  String get cmdNavDatasetsSub => '查看 ZFS 父子数据集、调整配额压缩及解锁加密数据集';

  @override
  String get cmdNavDatasetsKw =>
      'dataset zvol zfs tree quota unlock lock encryption 数据集 加密 解锁 配额';

  @override
  String get cmdNavBackupTitle => '备份与同步（数据保护 3-2-1）';

  @override
  String get cmdNavBackupSub => '本地防误删快照、云端加密备份、ZFS 复制与 Rsync';

  @override
  String get cmdNavBackupKw =>
      'backup snapshot cloudsync restic replication rsync 321 备份 快照 云同步 网盘';

  @override
  String get cmdNavSmartTitle => '硬盘定期体检（S.M.A.R.T. 短/长/运输检）';

  @override
  String get cmdNavSmartSub => '短检、长检、新盘运输验盘与立即运行';

  @override
  String get cmdNavSmartKw =>
      'smart smartctl short long conveyance disk health 硬盘 体检 自检 运输 短检 长检';

  @override
  String get cmdNavSpacesTitle => '共享文件夹（SMB）';

  @override
  String get cmdNavSpacesSub => '家庭共享空间、文件速览、连接卡片与文件版本历史';

  @override
  String get cmdNavSpacesKw =>
      'smb share folder space time machine file browser 共享 文件夹 版本历史 挂载';

  @override
  String get cmdNavAccountsTitle => '家庭成员 / 用户与用户组';

  @override
  String get cmdNavAccountsSub => '增删成员、修改密码、SSH 公钥绑定与用户组 GID';

  @override
  String get cmdNavAccountsKw =>
      'user group account family member ssh key gid pgid 成员 用户 账号 密码 公钥';

  @override
  String get cmdNavNfsTitle => 'NFS 共享、块存储与 S3';

  @override
  String get cmdNavNfsSub => '管理 Linux/Proxmox/播放器 NFS 导出、iSCSI/NVMe-oF 与原生 S3';

  @override
  String get cmdNavNfsKw =>
      'nfs iscsi nvme block s3 minio proxmox linux export 块存储 共享';

  @override
  String get cmdNavAppsTitle => '应用中心（我的应用与精选场景）';

  @override
  String get cmdNavAppsSub => '远程回家 Tailscale/ZeroTier、Immich、Jellyfin 与官方应用市场';

  @override
  String get cmdNavAppsKw =>
      'app docker jellyfin immich tailscale zerotier qbittorrent syncthing 应用 相册 影院 远程';

  @override
  String get cmdNavVmsTitle => '虚拟化控制台（KVM 虚拟机 & LXC 容器）';

  @override
  String get cmdNavVmsSub => '管理软路由/HAOS/Windows 虚拟机、noVNC 控制台与 27.0 LXC 容器';

  @override
  String get cmdNavVmsKw =>
      'vm kvm qemu lxc container virtual machine haos openwrt windows novnc incus 虚拟机 容器 软路由';

  @override
  String get cmdNavNotifTitle => '告警通知与 UPS 停电保护';

  @override
  String get cmdNavNotifSub => '一键配置 QQ/163/Gmail 告警通知、Telegram 与 USB UPS 自动关机';

  @override
  String get cmdNavNotifKw =>
      'mail email smtp alert telegram slack ups battery power 通知 邮箱 告警 停电 断电';

  @override
  String get cmdNavAuditTitle => '安全体检（21 项）与配置保险箱';

  @override
  String get cmdNavAuditSub => '全机安全体检、一键备份/恢复 TrueNAS 系统配置与历史变动对比';

  @override
  String get cmdNavAuditKw =>
      'audit security score config vault backup restore diff 体检 安全 保险箱 配置备份 恢复';

  @override
  String get cmdNavServicesTitle => '系统服务（SMB / SSH / UPS / NFS / FTP）';

  @override
  String get cmdNavServicesSub => '管理后台服务启停、自启动与 SSH 防锁死安全配置';

  @override
  String get cmdNavServicesKw =>
      'service daemon ssh smb nfs ftp ups iscsi 服务 终端 守护进程';

  @override
  String get cmdNavNetworkTitle => '网络设置（静态 IP / DNS / 60 秒防失联）';

  @override
  String get cmdNavNetworkSub => '修改网卡静态 IP、网关 DNS 与虚拟机网桥 br0，60 秒断连自动回滚';

  @override
  String get cmdNavNetworkKw =>
      'network ip static dhcp dns gateway bridge br0 vlan route 网络 网卡 静态 网桥';

  @override
  String get cmdNavAutoTitle => '自动化脚本与系统启动环境（升级回滚）';

  @override
  String get cmdNavAutoSub => '定时任务 Cron、开关机脚本、系统启动盘 Scrub 与版本回滚';

  @override
  String get cmdNavAutoKw =>
      'cron init shutdown script boot environment rollback wol 定时任务 脚本 启动环境 回滚 升级';

  @override
  String get cmdNavSecurityTitle => '账号安全、2FA 与 TLS/ACME 证书';

  @override
  String get cmdNavSecuritySub => '双重验证二维码绑定、WebUI TLS 证书到期续签与 ACME DNS 认证器';

  @override
  String get cmdNavSecurityKw =>
      '2fa totp qr tls ssl cert certificate acme cloudflare 安全 双重验证 证书 续签';

  @override
  String get cmdNavGeneralTitle => '系统常规、电源、API 密钥与接口兼容诊断';

  @override
  String get cmdNavGeneralSub => '时区、NTP、强制 HTTPS、重启关机、API Key 与接口兼容矩阵';

  @override
  String get cmdNavGeneralKw =>
      'general timezone ntp https port api key compat reboot shutdown 基础 时区 校时 密钥 兼容 诊断';

  @override
  String get cmdNavSettingsTitle => '客户端偏好设置';

  @override
  String get cmdNavSettingsSub => '工作模式、自动刷新频率、外观语言、生物锁与已保存服务器/TOFU';

  @override
  String get cmdNavSettingsKw =>
      'settings preferences theme dark language refresh tofu 设置 偏好 深色 刷新';

  @override
  String get opsOn => '开启';

  @override
  String get poolStatusSuspended => '已挂起 / I/O 中断';

  @override
  String get jobProgressStreamInterrupted =>
      '在 TrueNAS 返回最终结果前连接已中断，请查看活动中心或刷新页面以确认任务状态。';

  @override
  String get tofuKeychainUnavailableTitle => '系统钥匙串暂不可用 — 请核对证书指纹';

  @override
  String get tofuKeychainUnavailableBody =>
      'PoolDeck 无法从本机钥匙串读取已保存的证书指纹。为防止中间人劫持，应用不会静默回退到系统根证书。请先核对下方服务器 SHA-256 指纹后再继续。';

  @override
  String get tofuKeychainLinuxHint =>
      '在 Linux 桌面上，请确认钥匙串服务（如 gnome-keyring / Secret Service）已解锁后重试。';

  @override
  String get tofuRetryKeychainButton => '重试读取钥匙串';

  @override
  String get tofuTrustSessionOnlyButton => '仅本次会话手动信任';

  @override
  String get vaultKeychainUnavailableTitle => '配置保险库已锁定（钥匙串不可用）';

  @override
  String get vaultKeychainUnavailableBody =>
      '当前系统钥匙串不可用，PoolDeck 无法校验保险库签名或写入新条目。您可以重试解锁钥匙串，或直接下载备份并另存到本地文件。';

  @override
  String get vaultDirectSaveBackupAction => '直接下载并另存为本地文件';

  @override
  String get vaultIntegrityRestoreFromFileAction => '从本地 .tar / .db 文件直接恢复';

  @override
  String get vaultOpenFolderAction => '复制保险库目录路径';

  @override
  String get protNoDatasetsAvailableHint => '当前尚无可用的存储池或数据集。请先创建存储池后再新建此任务。';

  @override
  String get vaultNoTargetsForNoteHint => '当前尚无可用的存储池、空间或应用可附加备注。';

  @override
  String get manageDeleteProfileConfirmTitle => '删除已保存的服务器配置？';

  @override
  String manageDeleteProfileConfirmBody(String p0) {
    return '此操作将永久移除「$p0」、本机钥匙串中保存的 API 密钥以及本机配置保险库数据。TrueNAS 服务器上的数据不受影响。';
  }

  @override
  String get tofuForgetPinConfirmTitle => '遗忘已信任的证书指纹？';

  @override
  String tofuForgetPinConfirmBody(String p0) {
    return '下次连接「$p0」时，您需要重新核对并信任其 TLS SHA-256 证书指纹。';
  }

  @override
  String get extStoreRemoveConfirmTitle => '移除外部应用商店？';

  @override
  String extStoreRemoveConfirmBody(String p0) {
    return '确定要将「$p0」从外部商店列表中移除吗？已在 TrueNAS 上安装的应用不受影响。';
  }

  @override
  String get copiedToClipboard => '已复制到剪贴板';

  @override
  String get opsNetmaskInvalidError => '请输入合法的掩码位数（IPv4 为 1–32，IPv6 为 1–128）。';

  @override
  String get vmInvalidNumericError => '请输入有效的正整数。';

  @override
  String get bayReadCacheSimple => '读缓存盘';

  @override
  String get bayWriteLogSimple => '写加速盘';

  @override
  String get bayDedupSimple => '去重索引盘';

  @override
  String get bayHotSpareSimple => '热备盘';

  @override
  String get mobNoDataLoaded => '暂未加载到数据';

  @override
  String get syncthingApiKeyRequired => '请输入 Syncthing REST API 密钥。';

  @override
  String get syncthingHttpsTofu => 'HTTPS（证书校验）';

  @override
  String syncthingActiveVaultsCount(String p0) {
    return '已配置同步保险库（$p0）';
  }

  @override
  String get spaceCreatePoolFirst => '请先创建存储池。';

  @override
  String appUpgradeTargetVersion(String p0) {
    return '目标版本：$p0';
  }

  @override
  String driveIoErrorsSummary(String p0, String p1, String p2) {
    return '读取：$p0 • 写入：$p1 • 校验：$p2';
  }

  @override
  String poolRawCapacityLabel(String p0) {
    return '原始容量 $p0';
  }

  @override
  String extStoreAppsCount(String p0, String p1) {
    return '$p0 个应用 · $p1';
  }

  @override
  String get datasetEncryptedLocked => '已加密（锁定）';

  @override
  String datasetRecordSizeLabel(String p0) {
    return '块大小：$p0';
  }

  @override
  String lxcDatasetLabel(String p0) {
    return '数据集：$p0';
  }

  @override
  String get poolDeckLogoSemantics => 'PoolDeck 标志';

  @override
  String get demoServerDefaultName => '家庭 TrueNAS（演示）';

  @override
  String diskReplacementTooSmall(String p0, String p1) {
    return '容量不足（$p0 < 最低要求 $p1）';
  }

  @override
  String svcSmbBrief(String p0, String p1) {
    return '苹果兼容：$p0 • 多通道：$p1';
  }

  @override
  String svcNfsBrief(String p0) {
    return '非 Root 挂载：$p0';
  }

  @override
  String svcFtpBrief(String p0, String p1) {
    return '端口 $p0 • TLS 加密：$p1';
  }

  @override
  String vmMaxSupportedVcpus(String p0) {
    return '最高支持 $p0 vCPU';
  }

  @override
  String get tlsStatusValid => '有效';

  @override
  String tlsDaysShort(String p0) {
    return '$p0 天';
  }

  @override
  String get opsAwsAccessKeyId => 'AWS 访问密钥 ID';

  @override
  String get opsOvhAppKey => 'OVH 应用密钥（Application Key）';

  @override
  String get opsCloudflareApiToken => 'Cloudflare API 令牌';

  @override
  String get opsSecretAccessKey => '访问密钥（Secret Access Key）';

  @override
  String get opsOvhConsumerKey => 'OVH 消费者密钥（Consumer Key）';

  @override
  String get opsSmtpSsl465 => 'SSL / 隐式 TLS（端口 465）';

  @override
  String get opsSmtpTls587 => 'STARTTLS / TLS（端口 587）';

  @override
  String get opsSmtpPlain25 => '明文传输（端口 25 — 仅限局域网）';

  @override
  String get opsWarningRecommended => '警告及以上（推荐）';

  @override
  String get opsIncomingWebhookUrl => 'Webhook 回调地址';

  @override
  String get opsDefaultLabel => '默认';

  @override
  String get opsTotpWindowStrict => '0（严格 30 秒）';

  @override
  String get opsTotpWindowRecommended => '1（容错 ±30 秒，推荐）';

  @override
  String get opsHttpPortLabel => 'HTTP 端口';

  @override
  String get opsHttpsPortLabel => 'HTTPS 端口';

  @override
  String get opsNtpPreferPrefix => '首选 • ';

  @override
  String get opsStandardLabel => '标准';

  @override
  String opsGatewayPrefix(String p0) {
    return '网关 $p0';
  }

  @override
  String get opsIpv4Dhcp => 'IPv4 自动获取（DHCP）';

  @override
  String get s3AccessKeyIdLabel => '访问密钥 ID（Access Key ID）';

  @override
  String get s3SecretAccessKeyLabel => '私密访问密钥（Secret Access Key）';

  @override
  String get smbDefaultShareParams => '标准共享参数';

  @override
  String get smbLegacyShareParams => '传统兼容参数';

  @override
  String get smbMultiUserTimeMachine => '多用户时间机器（Time Machine）';

  @override
  String get smbPermFull => '完全控制';

  @override
  String get smbPermChange => '读写修改';

  @override
  String get tooltipShowPassword => '显示密码';

  @override
  String get tooltipHidePassword => '隐藏密码';

  @override
  String get tooltipClearSearch => '清空搜索';

  @override
  String get tooltipCopyDeviceId => '复制设备 ID';

  @override
  String get tooltipCloseSheet => '关闭面板';

  @override
  String get opsActionFailedFallback => '操作执行失败';

  @override
  String get opsServiceDown => '未连接';

  @override
  String get opsInterfacePhysical => '物理网卡';

  @override
  String get acctDeleteAction => '删除';

  @override
  String acctResetPasswordTitle(String p0) {
    return '重置密码：$p0';
  }

  @override
  String get actAbortJobConfirm => '确认中止';

  @override
  String get appEdInvalidComposeYamlHint => 'YAML 语法有误';

  @override
  String get appHubCuratedTab => '精选场景';

  @override
  String get appHubOfficialTruenasCatalogBadge => 'TrueNAS 官方目录认证';

  @override
  String appHubStoresCount(String p0) {
    return '商店源 ($p0)';
  }

  @override
  String get appHubSyncOfficialCatalogAction => '立即同步官方目录';

  @override
  String appHubTruenasOfficialCount(String p0) {
    return 'TrueNAS 官方 ($p0)';
  }

  @override
  String get appWizDismissBanner => '关闭提示';

  @override
  String get appWizEnterAValidTailscaleMagicdnsHint =>
      '请先输入有效的 Tailscale MagicDNS 域名或 100.x IP。';

  @override
  String get auditCheckStatusActive => '已启用';

  @override
  String auditCheckActiveChannelsCount(Object p0) {
    return '$p0 个通道';
  }

  @override
  String auditCheckHealthyVmsCount(Object p0) {
    return '$p0 台正常';
  }

  @override
  String auditCheckHealthyAppsCount(Object p0) {
    return '$p0 个应用正常';
  }

  @override
  String auditCheckUpToDateVersion(Object p0) {
    return '已是最新（$p0）';
  }

  @override
  String bayFreeAmount(String p0) {
    return '可用 $p0';
  }

  @override
  String get connSavePasswordInOsKeychainZeroNas => '在系统钥匙串中记住密码（不修改 NAS）';

  @override
  String get connLoginUsername => '登录用户名';

  @override
  String get deskCheckingUpdates => '检查更新中…';

  @override
  String deskCritCount(String p0) {
    return '$p0 故障';
  }

  @override
  String get deskManageAction => '查看 / 一键配置';

  @override
  String deskSharesAppsSummary(String p0, String p1) {
    return '$p0 共享 · $p1 应用';
  }

  @override
  String get fbrUploadFileAction => '上传文件';

  @override
  String get mobAlertsUpsItem => '告警与 UPS';

  @override
  String get mobImportPoolAction => '导入旧池';

  @override
  String get netPlanCloneBootEnvironmentStep => '克隆启动环境';

  @override
  String netPlanCreateCronJobStep(Object p0) {
    return '新建定时任务「$p0」';
  }

  @override
  String netPlanDeleteCronJobStep(Object p0) {
    return '删除定时任务 #$p0';
  }

  @override
  String netPlanUpdateCronJobStep(Object p0) {
    return '更新定时任务 #$p0';
  }

  @override
  String get opsStatusActive => '已开启';

  @override
  String get opsAddInitShutdownScriptAction => '新增开关机脚本';

  @override
  String get opsAlertChannelName => '频道名称';

  @override
  String opsCompatibleCount(String p0) {
    return '兼容 ($p0)';
  }

  @override
  String get opsConfigureParams => '配置参数';

  @override
  String opsDaysLeftInline(String p0) {
    return ' · 剩余 $p0 天';
  }

  @override
  String get opsDescriptionNote => '备注说明';

  @override
  String get opsDescriptionDetail => '描述信息';

  @override
  String get opsDescriptionInterface => '接口说明';

  @override
  String get opsDomShort => '每月日期（日）';

  @override
  String get opsDowShort => '每周星期（周）';

  @override
  String get opsEnabledStatus => '已启用';

  @override
  String get opsEnabledScript => '启用脚本';

  @override
  String get opsHourlySummary => '每小时汇总 (HOURLY)';

  @override
  String opsLockedCount(String p0) {
    return '不兼容已锁 ($p0)';
  }

  @override
  String get opsMgmtNicLabel => '当前管理通道';

  @override
  String get opsStatusOff => '未开启';

  @override
  String get opsPlanCreateAlertServiceStep => '创建告警推送服务';

  @override
  String get opsPlanDeleteAlertServiceStep => '删除告警推送服务';

  @override
  String get opsPlanDeleteNtpServerStep => '删除 NTP 服务器';

  @override
  String get opsPlanUpdateAlertServiceStep => '更新告警推送服务';

  @override
  String get opsPlanUpdateNtpServerStep => '更新 NTP 服务器';

  @override
  String get opsFieldRequired => '不能为空';

  @override
  String get opsStaticIpRequired => '请填写静态 IP';

  @override
  String get opsTargetNetworkRequired => '请输入目标网段';

  @override
  String get opsGatewayIpRequired => '请输入网关 IP';

  @override
  String get opsScriptPathRequired => '请输入脚本路径';

  @override
  String get opsShellCommandLabel => 'Shell 命令';

  @override
  String get opsTimeoutSecondsShort => '超时（秒）';

  @override
  String get opsTimeoutSecondsLabel => '命令超时（秒）';

  @override
  String get prot321BackupWizardTitle => '3-2-1 数据保护向导';

  @override
  String get protAddSshCredential => '新增 SSH 凭证';

  @override
  String protCloudCredentialsSshKeychainSummary(String p0, String p1) {
    return '云凭证 $p0 个 • SSH 密钥链 $p1 个';
  }

  @override
  String get protReplicationDirection => '方向';

  @override
  String get protEnabledReplication => '启用此复制任务';

  @override
  String get protEnabledTask => '启用此任务';

  @override
  String get protEnabledScheduled => '启用定时任务';

  @override
  String get protEncryptedCloudBackupOption => '云端网盘加密同步备份';

  @override
  String get protPausedBadge => '已暂停';

  @override
  String protPlanCreateRsyncTaskStep(Object p0) {
    return '新建 Rsync 任务「$p0」';
  }

  @override
  String protPlanDeleteCloudCredentialStep(Object p0) {
    return '删除云凭证 #$p0';
  }

  @override
  String protPlanDeleteRsyncTaskStep(Object p0) {
    return '删除 Rsync 任务 #$p0';
  }

  @override
  String protPlanUpdateRsyncTaskStep(Object p0) {
    return '更新 Rsync 任务 #$p0';
  }

  @override
  String get protRemoteHostIp => '远端主机 IP';

  @override
  String get protRunNowSync => '立即同步';

  @override
  String get protRunNowReplicate => '立即复制';

  @override
  String get protSshConnectionCred => 'SSH 连接凭证';

  @override
  String get protTargetDatasetPath => '目标数据集路径';

  @override
  String get protTaskEnabledSchedule => '启用定期计划';

  @override
  String get psWizPasswordMinLengthError => '密码至少需要 4 位字符。';

  @override
  String sharePlanCreateGroupStep(Object p0) {
    return '新建用户组「$p0」';
  }

  @override
  String get sharePlanCreateS3BucketStep => '创建 S3 存储桶';

  @override
  String sharePlanDeleteGroupStep(Object p0) {
    return '删除用户组 #$p0';
  }

  @override
  String get sharePlanDeleteS3AccessKeyStep => '删除 S3 访问密钥';

  @override
  String get sharePlanDeregisterS3BucketStep => '注销 S3 存储桶注册';

  @override
  String sharePlanExpandPoolStep(Object p0) {
    return '在线扩容池「$p0」';
  }

  @override
  String sharePlanUpdateGroupStep(Object p0) {
    return '更新用户组 #$p0';
  }

  @override
  String get sharePlanUpdateS3BucketStep => '更新 S3 存储桶';

  @override
  String sharePlanUpdateSmbShareStep(Object p0) {
    return '更新 SMB 共享 #$p0';
  }

  @override
  String sharePlanUpdateUserStep(Object p0) {
    return '更新用户「$p0」';
  }

  @override
  String get shrEnabledShare => '启用此共享';

  @override
  String get vaultExportBackupAction => '导出备份文件';

  @override
  String get vaultIgnoredBadge => '已忽略';

  @override
  String vaultNoteWithValue(String p0) {
    return '本地备注：$p0';
  }

  @override
  String vaultUploadedToTruenasSystemWillReboot(String p0) {
    return '配置归档「$p0」已上传至 TrueNAS，系统将自动重启生效';
  }

  @override
  String get virtAutostartOnBootLabel => '随 NAS 开机自启';

  @override
  String get virtBootloaderMode => '引导模式';

  @override
  String get virtCoresField => '核心';

  @override
  String get virtDevicesUnit => '项设备';

  @override
  String get virtEditConfig => '编辑配置';

  @override
  String get virtGlobalLxcSettingsTitle => '全局 LXC 容器设置';

  @override
  String get virtMemoryMibField => '内存 (MiB)';

  @override
  String get virtThreadsField => '线程';

  @override
  String get virtVcpusField => 'vCPU';

  @override
  String vmPlanCloneVmStep(Object p0, Object p1) {
    return '克隆虚拟机 #$p0 → $p1';
  }

  @override
  String vmPlanDeleteVmStep(Object p0) {
    return '删除虚拟机 #$p0';
  }

  @override
  String get vmPlanForceKillContainerStep => '强制终止容器';

  @override
  String get vmPlanGracefullyStopContainerStep => '优雅停止容器';

  @override
  String vmPlanUpdateVmStep(Object p0) {
    return '更新虚拟机 #$p0';
  }

  @override
  String get accessLockBannerClientReadOnly =>
      '当前处于只读巡检模式：可安全查看所有配置，写入与变更按钮已锁定；如需修改请从顶部解锁完整管理。';

  @override
  String get accessLockBannerServerReadOnly =>
      '当前为 TrueNAS 服务端只读账号：所有写入与修改操作均受服务端权限限制而禁用，请切换具备管理权限的账号重新登录。';

  @override
  String get accessLockBannerServerRbacDenied =>
      '当前 TrueNAS 账号角色未授予此项写入权限，请使用管理员账号登录或在 TrueNAS 中授予对应角色。';

  @override
  String get accessLockBannerApiIncompatible =>
      '检测到当前 TrueNAS 版本的接口结构存在不兼容变更，已自动锁定此写入操作，请前往原版 TrueNAS WebUI 执行。';

  @override
  String get accessLockBadgeClientReadOnly => '只读保护';

  @override
  String get accessLockBadgeServerReadOnly => '服务端只读';

  @override
  String get accessLockBadgeServerRbacDenied => '角色无写权限';

  @override
  String get accessLockBadgeApiIncompatible => '接口不兼容已锁';

  @override
  String get readOnlyDowngradedUnlockTooltip =>
      '已启用服务端只读隔离，点击可重新验证身份并解锁完整管理权限。';

  @override
  String get opsRbacScopedOk => '当前角色接口兼容';

  @override
  String opsConnectedWithDelegatedRole(String p0) {
    return '当前使用的是 TrueNAS 分权角色账号，core.get_methods 仅返回已授权的读写接口。下方标为「权限未开放」的接口受角色策略限制，并非与 $p0 不兼容。';
  }

  @override
  String get sysUpdateSheetTitle => '系统更新状态';

  @override
  String get sysUpdateCurrentVersionLabel => '当前版本';

  @override
  String get sysUpdateTargetVersionLabel => '可用新版本';

  @override
  String get sysUpdateReleaseNotesTitle => '官方发行说明';

  @override
  String get sysUpdateReleaseNotesEmpty => 'TrueNAS 未返回该版本的发行说明。';

  @override
  String get sysUpdateUpToDateDetail => '当前 TrueNAS 设备已运行所选更新通道的最新官方版本。';

  @override
  String get sysUpdateRecheckAction => '重新检查更新';

  @override
  String get sysUpdatePreviewInstallAction => '预览并安装更新';

  @override
  String appEdInspectComposeTitle(String p0) {
    return '查看应用编排：$p0';
  }

  @override
  String get tmSafeCloneReadOnlyHint =>
      '当前写入已锁定，暂不可执行安全克隆；如需恢复文件请切换至具备权限的管理会话。';

  @override
  String get appUpgradeChangelogTitle => '升级变更日志';

  @override
  String get fbrMarkdownRendered => '渲染预览';

  @override
  String get fbrMarkdownSource => '源码';

  @override
  String mdPreviewTruncatedNotice(String p0) {
    return '内容超过安全预览上限（最多 $p0 KB），当前仅渲染前段内容。';
  }

  @override
  String appHubMoreCategories(String p0) {
    return '更多分类 (+$p0)';
  }

  @override
  String get uiScrollLeft => '向左滚动';

  @override
  String get uiScrollRight => '向右滚动';

  @override
  String actOpenDestination(String p0) {
    return '前往$p0';
  }

  @override
  String get appKeychainDiagnosticHint =>
      '请确认系统钥匙串服务已解锁且可访问（macOS 钥匙串访问、Linux Secret Service / gnome-keyring 或 Android/Windows 系统凭据库），然后重试。';

  @override
  String get extStUnsafeSymlinkRejected => '已拒绝商店压缩包：外部应用商店 ZIP 归档中禁止包含符号链接条目。';

  @override
  String get extStArchiveSecurityRejected =>
      '商店压缩包未通过安全校验（存在不安全路径、条目过多或超出解压安全上限）。';

  @override
  String get composeRiskBuildDirectiveTitle => '高危：包含宿主机本地镜像构建指令 (build:)';

  @override
  String composeRiskBuildDirectiveDesc(Object p0, Object p1) {
    return '服务「$p0」声明了本地构建上下文$p1，可能在 TrueNAS 宿主机上读取任意文件或执行构建命令。';
  }

  @override
  String get composeRiskExtendsDirectiveTitle => '高危：引用外部编排文件继承配置 (extends:)';

  @override
  String composeRiskExtendsDirectiveDesc(Object p0, Object p1) {
    return '服务「$p0」使用 extends$p1 继承外部编排配置，部署前无法完整审计其真实权限与挂载路径。';
  }

  @override
  String get composeRiskWritableVarLogTitle => '高危：以可写方式挂载宿主机日志目录 (/var/log)';

  @override
  String composeRiskWritableVarLogDesc(Object p0, Object p1) {
    return '服务「$p0」未以只读（:ro）方式挂载宿主机日志路径$p1，容器可能篡改或写满 TrueNAS 系统日志。';
  }

  @override
  String get appLogsStreamDisconnected => '实时日志流已断开连接。';

  @override
  String get appLogsReconnect => '重新连接';

  @override
  String get bioErrCanceled => '已取消生物识别验证。';

  @override
  String get bioErrNotEnrolled => '当前设备尚未录入生物识别或系统锁屏凭据，请先在系统设置中完成配置。';

  @override
  String get bioErrLockedOut => '尝试次数过多，生物识别已被系统暂时锁定，请稍后再试或先解锁设备。';

  @override
  String get bioErrUnavailable => '当前设备的生物识别服务暂不可用。';

  @override
  String get shortcutReadOnlyLockedNotice => '已切换至只读安全模式。';

  @override
  String get readOnlyUnlockedNotice => '已解锁完整管理模式';

  @override
  String tmPolicySavedNotice(String preset) {
    return '已更新自动快照策略：$preset';
  }

  @override
  String get shortcutServerReadOnlyCannotUnlock =>
      '当前会话由 TrueNAS 服务端强制限制为只读，请使用管理员账号重新登录以解锁写入操作。';

  @override
  String get settingsAppVersionLabel => '应用版本';

  @override
  String get settingsCheckForUpdates => '检查更新';

  @override
  String get settingsCheckingForUpdates => '正在检查更新…';

  @override
  String get settingsUpdateZeroTelemetryNote => '仅手动点击时检测 — 绝不后台联网，也不发送任何设备标识。';

  @override
  String get settingsUpToDate => '当前已是最新版本的 PoolDeck。';

  @override
  String get settingsUpdateAvailableTitle => '发现 PoolDeck 新版本';

  @override
  String settingsUpdateAvailableSubtitle(String version) {
    return 'GitHub Releases 已发布新版本 $version。';
  }

  @override
  String get settingsOpenGithubRelease => '前往 GitHub 发布页';

  @override
  String get settingsUpdatesManagedByPlay => '应用更新由 Google Play 统一管理。';

  @override
  String get settingsUpdateRateLimited => '已达到 GitHub 请求频率限制，请稍后再试。';

  @override
  String get settingsUpdateCheckFailed => '检查更新失败，请检查网络连接后重试。';

  @override
  String settingsUpdateCurrentVersion(String version) {
    return '当前版本：$version';
  }

  @override
  String settingsUpdateLatestVersion(String version) {
    return '最新版本：$version';
  }

  @override
  String settingsUpdatePublishedAt(String date) {
    return '发布日期：$date';
  }

  @override
  String get settingsUpdateReleaseNotes => '版本更新说明';

  @override
  String get wireJobStateDetached => '已转交后台';

  @override
  String get jobProgressRunInBackground => '转后台运行';

  @override
  String get jobProgressViewBackgroundJobs => '查看后台任务';

  @override
  String get jobProgressCopyErrorDetail => '复制错误详情';

  @override
  String get jobProgressFailedGenericDetail =>
      'TrueNAS 返回了任务失败，但未附带更多错误说明。请前往「后台任务」查看完整日志。';

  @override
  String get jobProgressDetachedNotice =>
      '该任务已由 TrueNAS 后台接管或已快速结束，请前往「活动中心 → 后台任务」查看最终结果。';

  @override
  String jobMovedToBackgroundToast(String title) {
    return '「$title」已在 TrueNAS 后台运行，可在「活动中心 → 后台任务」查看进度。';
  }

  @override
  String jobBackgroundCompletedToast(String title) {
    return '后台任务「$title」已完成。';
  }

  @override
  String jobBackgroundFinishedCheckToast(String title) {
    return '后台任务「$title」已结束或转交服务端，请在「后台任务」查看详情。';
  }

  @override
  String jobScrubDispatchedToast(String poolName) {
    return '已在后台启动存储池「$poolName」的 ZFS 在线校验（Scrub）。';
  }

  @override
  String get uiScrollForMore => '向下滚动查看更多';

  @override
  String get bannerAuthFailedTitle => '保存的凭据已被 TrueNAS 拒绝';

  @override
  String get bannerUpdateCredentialsAction => '更新凭据';

  @override
  String get tofuMismatchMitmRisk =>
      '如果刚才不是你本人重装了系统或更换了证书，切勿点击继续——局域网内可能存在冒充你 NAS 的中间人风险。';

  @override
  String get tofuFingerprintCopied => '已复制证书指纹。';

  @override
  String get connHostRequiredError => '请输入局域网 IP 或主机名。';

  @override
  String get connPasswordRequiredError => '请输入登录密码。';

  @override
  String get connApiKeyRequiredError => '请输入 API 密钥。';

  @override
  String get acctGroupNameRequiredError => '请输入用户组名称。';

  @override
  String get acctInvalidGidError => '自定义 GID 必须为正整数（例如 3000）。';

  @override
  String get catFieldHintAdminPwd => '已自动生成初始登录密码，请点击小眼睛查看并复制保存，或改为你自己的密码。';

  @override
  String get catAdditionalMountRequiredHint => '此应用安装前至少需要挂载 1 个宿主机共享目录。';

  @override
  String get catAdditionalMountRequiredError => '请至少添加 1 个共享目录挂载。';

  @override
  String get healthOfflineStaleTitle => '当前展示离线缓存快照';

  @override
  String get healthOfflineStaleSubtitle => '重新连接后将自动刷新实时存储池、硬盘与告警状态。';

  @override
  String healthAllGoodWithInfoSubtitle(int count) {
    return '存储池与硬盘状态正常 · 有 $count 条一般提醒待查看。';
  }

  @override
  String get guardrailSessionReadOnlyLabel => '当前会话只读';

  @override
  String get diskHealthBadgeRemoved => '硬盘已移除';

  @override
  String get diskHealthBadgeOffline => '硬盘已离线';

  @override
  String bayIoErrorsCompact(int r, int w, int c) {
    return '读:$r 写:$w 校验:$c';
  }

  @override
  String datasetCompressionLabel(String val) {
    return '压缩: $val';
  }

  @override
  String get lxcBridgeAutoLabel => '自动（系统托管网桥）';

  @override
  String get tmLabelAsciiHint => '可选英文备注（例如 before-cleanup）';

  @override
  String get tmLabelNonAsciiNotice =>
      'ZFS 快照名仅支持英文字母、数字、\'-\' 与 \'_\'，中文或符号会被自动忽略。';

  @override
  String auditBaselineApplicableCount(int applicable, int total) {
    return '家用安全基线（适用 $applicable/$total 项）';
  }

  @override
  String get nicLinkStateUnknown => '状态未知';

  @override
  String get sec2faStep2PlaceholderTitle => '第 2 步：扫描二维码并核验 6 位动态码';

  @override
  String get sec2faStep2PlaceholderBody =>
      '请先完成第 1 步生成个人密钥，随后用验证器 App 扫码并核对动态码，再开启全局双因素认证。';

  @override
  String get serverSwitcherDangerPowerSection => '主机电源操作（重启 / 关机）';

  @override
  String get alertLocalizedSystemUpdateAvailable =>
      '检测到 TrueNAS 系统更新可用，可前往「系统」查看更新详情并安装。';

  @override
  String alertLocalizedPoolDegraded(String pool) {
    return '存储池「$pool」处于降级状态（有硬盘缺失或异常）。当前数据仍可读写，但容错保护已下降，请尽快核对序列号并更换硬盘。';
  }

  @override
  String alertLocalizedDemoScrubPending(String pool) {
    return '存储池「$pool」已超过 30 天未执行月度数据校验（ZFS Scrub），建议开启自动定期校验。';
  }

  @override
  String alertLocalizedDemoSmartTemp(String disk) {
    return '硬盘 $disk 检测到高温或健康预警，请点开硬盘详情核查并做好重要数据备份。';
  }

  @override
  String get catHostNetworkingPlainHint => '直接使用宿主机网络（与 NAS 共用 IP 和端口）';
}
