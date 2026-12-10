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
  String get appTagline => '面向 TrueNAS 的开源纯本地大白话控制台';

  @override
  String get navOverview => '总览';

  @override
  String get navSpaces => '共享空间';

  @override
  String get navApps => '精选应用';

  @override
  String get navDevice => '设备';

  @override
  String get navStorage => '存储与盘位';

  @override
  String get navSettings => '设置';

  @override
  String get onboardingWelcomeTitle => '你好，PoolDeck';

  @override
  String get onboardingWelcomeSubtitle =>
      '用大白话轻松驾驭官方原版 TrueNAS 25.04+ —— 100% 纯本地运行、零系统篡改、随时直吃官方更新。';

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
  String get onboardingRemoteHostLabel => '远程地址（可选 — VPN IP / 域名 / DDNS）';

  @override
  String get onboardingRemoteHostHint => '例如 100.x.x.x 或 nas.example.com:8443';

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
      '密码仅在首次登录时用于向 TrueNAS 申请本设备专属 API Key，随后立即丢弃，绝不落地保存。';

  @override
  String get onboardingConnectButton => '连接我的 NAS';

  @override
  String get onboardingTryDemoButton => '体验内置模拟 TrueNAS';

  @override
  String get onboardingDemoSubtitle =>
      '一键连接本地模拟的 TrueNAS 25.10 沙盒，零风险体验完整界面与安全围栏。';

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
  String get connBadgeOffline => '重连中...';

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
  String get dashboardMemoryLabel => '内存容量';

  @override
  String get dashboardVersionLabel => 'TrueNAS 版本';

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
  String get dashboardDrivesTitle => '硬盘健康与温度';

  @override
  String get dashboardAlertsTitle => '健康提醒';

  @override
  String get dashboardNoAlerts => '当前无任何异常提醒，NAS 运行平稳安静。';

  @override
  String get dashboardUpdateAvailableTitle => '发现 TrueNAS 官方新版本';

  @override
  String dashboardUpdateAvailableBody(String version) {
    return '官方版本 $version 已就绪。由于 PoolDeck 零侵入系统底层，你可以放心直接应用官方升级。';
  }

  @override
  String get dashboardPreviewUpdateAction => '预览并升级';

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
  String get poolStatusUnknown => '状态未知';

  @override
  String poolUsedOfTotal(String used, String total) {
    return '已用 $used / 共 $total';
  }

  @override
  String get poolTermHint => '底层概念：ZFS Storage Pool';

  @override
  String get driveTempUnknown => '暂无';

  @override
  String get driveStatusHealthy => '健康';

  @override
  String get driveStatusHot => '偏热';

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
  String get dryRunSubtitle =>
      '透明可控：在真正改动 NAS 前，你可以逐条审阅 PoolDeck 即将发送的 TrueNAS JSON-RPC 指令。';

  @override
  String dryRunStepCount(int count) {
    return '共 $count 条 TrueNAS 操作';
  }

  @override
  String get dryRunConfirm => '确认执行';

  @override
  String get dryRunCancel => '取消';

  @override
  String get transparencyToggleLabel => '专业透视模式';

  @override
  String get transparencyToggleHint =>
      '在大白话旁边同步展示对应的 ZFS / TrueNAS 底层术语与安全围栏原因。';

  @override
  String get milestoneComingSoonTitle => '下一里程碑即将解锁';

  @override
  String get spacesPreviewSubtitle =>
      'M2 将交付“共享空间四步合一向导”（Dataset + 家庭成员权限 + SMB + 桌面一键挂载）及完整只读安全围栏。';

  @override
  String get appsPreviewSubtitle =>
      'M4 将交付 Tailscale 一键远程组网，以及 Immich / Jellyfin / FileBrowser 审计模板自动编排。';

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
  String get settingsSecurity => '安全与连接';

  @override
  String get settingsBiometricLock => '生物识别应用锁';

  @override
  String get settingsSavedServers => '已保存的 NAS 档案';

  @override
  String get settingsAbout => '关于 PoolDeck';

  @override
  String get settingsAboutBody =>
      '基于 Apache-2.0 协议的 TrueNAS 25.04+ 纯本地开源客户端。零云端绑架。';

  @override
  String get alertDismiss => '忽略';

  @override
  String get actionOpenNative => '前往原生 WebUI 编辑';

  @override
  String errorConnectionFailed(String details) {
    return '无法连接到 TrueNAS：$details';
  }

  @override
  String errorUnsupportedVersion(String version) {
    return '检测到 TrueNAS 版本 $version 低于 25.04。PoolDeck 仅支持 TrueNAS 25.04+ 的 JSON-RPC 2.0 WebSocket 接口。';
  }

  @override
  String get errorInvalidCredentials => '登录验证失败，请检查管理员账号密码或 API Key。';

  @override
  String get poolCreateAction => '新建存储池';

  @override
  String get poolWizardTitle => '傻瓜式存储池向导';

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
  String get timeMachineAction => '时光机快照';

  @override
  String timeMachineTitle(String space) {
    return '防误删时光机 — $space';
  }

  @override
  String get timeMachinePolicyTitle => '自动留档保护策略';

  @override
  String get timeMachinePresetOff => '关闭';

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
  String get appsRemoteHeroTitle => '零中转安全远程回家';

  @override
  String get appsRemoteHeroSubtitle =>
      '通过 Tailscale / ZeroTier / WireGuard 或自有域名实现端到端加密访问。离家后 PoolDeck 将自动切换至远程连接。';

  @override
  String appsRemoteConfiguredBadge(String host) {
    return '已绑定远程地址：$host';
  }

  @override
  String get appsRemoteSetupAction => '配置远程访问';

  @override
  String get appsRemoteManageAction => '修改远程地址';

  @override
  String appsInstalledSectionTitle(int count) {
    return '已安装应用（$count）';
  }

  @override
  String get appsInstalledEmpty => '尚未安装任何 Docker 应用，可从下方挑选安全审计过的精选应用一键部署。';

  @override
  String get appsCuratedSectionTitle => '精选安全审计应用（免第三方源依赖）';

  @override
  String get appsCuratedSubtitle =>
      '锁定官方版本镜像的 Custom Docker Compose 模板；所有照片与影音数据均原生保存在你的 ZFS 共享空间中。';

  @override
  String get appsInstallAction => '一键安装';

  @override
  String get appsInstalledBadge => '已安装';

  @override
  String get appsStartAction => '启动';

  @override
  String get appsStopAction => '停止';

  @override
  String get appsOpenWebUiAction => '打开应用';

  @override
  String get appsRemoveAction => '卸载';

  @override
  String get appsDescTailscale => '零公网 IP 加密组网回家，0 元中转成本，手机电脑随时安全连回 NAS。';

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
  String get appWizardDeployAction => '预览编排并安装';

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
  String get loginAccessModeTitle => '登录权限模式';

  @override
  String get loginModeReadOnlyTitle => '只读巡检模式（零写入 · 老用户推荐）';

  @override
  String get loginModeReadOnlyDesc =>
      '安心体检：传输层硬锁拦截一切写 API，不生成 API Key，绝不触碰 ZFS 与 ACL。';

  @override
  String get loginModeFullAdminTitle => '完整管理模式';

  @override
  String get loginModeFullAdminDesc => '开启建池、共享、快照、换盘与应用部署（每次写入前仍强制展示操作前确认清单）。';

  @override
  String get readOnlyBadgeClient => '只读巡检中';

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
  String get readOnlyBlockedTooltip => '只读模式下已锁定写操作';

  @override
  String get navConfigVault => '配置保险箱';

  @override
  String get configVaultTitle => 'TrueNAS 配置备份与审计保险箱';

  @override
  String get configVaultBackupCardTitle => '官方整机配置加密备份';

  @override
  String get configVaultBackupCardBody =>
      '走 100% 官方接口（core.download + config.save）下载整机灾备归档，绝不修改 TrueNAS 内部 SQLite 数据库，完美兼容官方升级。';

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
  String get navCloudServices => '应用中心';

  @override
  String get catAllInstalled => '已装总览';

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
  String get appsDescPhotoprism => 'AI 图库引擎，支持以只读方式直接索引已有规整老照片目录，绝不打乱文件夹。';

  @override
  String get appsDescSyncthing => '零云费好友异地互助容灾：客户端端到端内容加密 + 文件名混淆，对方完全看不见文件。';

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
  String get opsStripTitle => '系统保护与虚拟化概览';

  @override
  String opsUpsConfigured(String mode) {
    return 'UPS 断电保护（$mode）';
  }

  @override
  String opsReplicationStatus(int count) {
    return '本地/异地复制：$count 项';
  }

  @override
  String opsCloudSyncStatus(int count) {
    return '云端同步：$count 项';
  }

  @override
  String opsVmsSummary(int running, int total) {
    return '虚拟机：$running/$total 运行中';
  }

  @override
  String opsVmErrorAlert(int count) {
    return '$count 台虚拟机异常 — 去 WebUI 查看';
  }

  @override
  String get storageZvolsTitle => '块存储卷（ZVOL，供虚拟机 / iSCSI 使用）';

  @override
  String storageScrubScheduled(String schedule) {
    return '定时体检 Scrub：$schedule';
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
  String get spacesSubpathShareBadge => '子目录共享';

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
    return '已本地保存 $appName 的快捷访问网址（仅存本机 PoolDeck，零写入 NAS）。';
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
  String poolBaysSectionLabel(int count) {
    return '归属硬盘盘位（$count）';
  }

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
  String get onboardingPillZeroMod => '零系统改动';

  @override
  String get onboardingPillLocalFirst => '100% 本地直连';

  @override
  String get onboardingPillReadOnlySafe => '只读安全巡检';

  @override
  String get navSystemOps => '系统运维';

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
  String get spacesTabTree => '全部数据集';

  @override
  String get spacesTabNfs => 'NFS 与块存储';

  @override
  String get spacesTabAccounts => '用户与用户组';

  @override
  String get appsTabVms => '虚拟机';

  @override
  String get opsTabNetwork => '网络管理';

  @override
  String get opsTabAutomation => '自动化与启动';
}
