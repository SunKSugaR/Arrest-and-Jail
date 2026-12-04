# 0.5.0 原版床门接入正式监狱

## 已知实机证据

用户于 2026-12-04 确认 0.4.11 左右侧床交互已正常。本机 scripting.log 同时显示 0.4.11 loaded，多次完成后 exitRequested/done=1/1。此次沿用该版本 sleep.scene、bed.ent 和 launcher_v2，不更改动画定位数值。

## 正式布局

静态模型导出排除 04_BED 及旧门框/门槛；静态实体去掉 COL_Bed。旧旋转门仍作为历史资源保留于 archive，但运行时不再生成。新静态 tag=v3 避免重用旧实体。正式床位置为房间局部 (-2.15,1,.04)，yaw=180；原版床的左侧落地 (-1.15,.10,0) 对应房间 (-1,.90,.04)，位于内侧通道。门使用实测 single_door_1.ent，原资源门框中心 X=-.75，因此实体放在房间 (.75,-2.67,.04) 对齐门洞中心。正式门专属 tag 为 aaj_prison_native_door_v1。

## 状态与持久化

收监中先关门锁门，等 IsLocked=true 且 IsOpen=false，再允许扣款确认收监。服刑时维持关闭锁定，刑满或空闲时解除锁定，使用原版门动画与碰撞。仅打开门尚未完成释放；必须走到存档中的门外点，且回读门仍打开/未锁，才清除刑期。

床只在正式监狱 phase=1、prisonMode=1 且 remaining>0 时启用。启动前保留专属 tag、玩家状态和距离检查。sleep 模块记录当前 releaseTime 为 sentenceTarget，只有同一刑期、done=1、Tier4 曾出现、request/busy/abort=0、普通游玩且床侧落地确认后，才调用 completeNativeRest。绝对时间推进和 remaining=0 可重复执行而不重复增加世界时间；settled 回执阻止重复完成通知。中止清除结算资格，不处理金钱。

睡眠进行时 core 不倒计时、不软禁传送、不开始释放。加载后可在 AAJ 睡眠 Tier4 期间重新生成场景锚点；旧试验区迁移先等中止回执再删除 AAJ 试验实体。加载或菜单期间不执行睡眠结算。无法确认落地时不猜测完成，保留紧急中止入口。

## 配置菜单调查

本机同时存在 CET nativeSettings v1.96（入口本地化为“模组”）和 RED4ext mod_settings v0.2.28（ModSettingsModule）。上一版只注册 Native Settings，不能据此声称已出现在另一套“模组设置”页面。RemoveModsMenu 仅移除 OnSwitchToModioMenu，不负责过滤 AAJ。

新增 AAJGameplaySettings runtimeProperty 元数据，由 Mod Settings 扫描显示。AAJSettingsBridge 注册该配置实例的监听并提供给 CET；加载/更新时优先从此服务同步。用 @if(ModuleExists) 提供无依赖分支，并分别编译两种环境。没有 Mod Settings 才注册 Native Settings，均不可用时使用 CET。Mod Settings 的已保存值优先，不向其写入旧 settings.json。

## 离线验收与实机边界

Lua 测试覆盖门锁确认后扣款、门锁失败退款前无扣款、原版床交互不被旧热键跳过、完成/中止/载入恢复/重复完成、不同刑期回执拒绝、门外退出、旧区清理、两套设置优先级和同步。资源校验验证床碰撞已移除、CR2W 往返及 archive 解包一致。REDscript 分别用 vanilla+Codeware，以及额外加载本机 Mod Settings 源编译。

实机仍需验证：正式房间床的路径和碰撞、门框与门洞通行、自然刑满和睡眠刑满各一次、保存/载入和紧急中止、模组设置页 AAJ 可见及应用生效。没有把 0.4.11 独立床实测外推为整座新监狱已经验收。
