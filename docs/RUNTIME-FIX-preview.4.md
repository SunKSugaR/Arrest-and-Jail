# 0.6.0-preview.4：修复玩法循环异常并补全诊断

2026-12-04。用户反馈一至二星近战、持枪警员仍可直接杀死玩家，没有击倒或自动逮捕。本版修复已经在实际日志中确认的阻断点；修复后的 AI、动画与逮捕尚待游戏内复测。

## 已确认的现场证据

只读检查本机游戏的 CET `scripting.log`、AAJ 的 `arrest_and_jail.1.log` 与 `arrest-debug.json`，发现 preview.3 反复报错：

```text
modules/game.lua:163: No matching overload of 'IsMountedToVehicle' function.
```

这次 `mod_settings/user.ini` 中 `policeControlAI` 和 `knockdownArrest` 均为 `true`。旧诊断只有少数菜单／死亡门控记录：普通游戏状态执行 `canAct()` 时抛异常，后续 `pollArrest()`、警方 `Tick()` 与诊断均无法执行。此证据足以解释本次整体不生效，不应先归因于用户未开启设置或其他 AI 模组。

根因是 preview.3 从 CET/Lua 直接调用带 `GameInstance` 参数的重载方法。之前的适配器测试用普通 Lua 函数模拟了这个方法，未验证 CET 的参数封送，因此漏掉了这个运行时错误。现在由类型明确的 REDscript `AAJArrestBridge.IsPlayerMounted(player)` 调用原版方法；Lua 只传玩家对象。

安装环境存在 **Law Enforcement Overhaul**，其 tweak 修改 NCPD 武器、战斗原型和增援池；也存在包装 `DamageSystem.DealDamages` 的 MaxTacRAM 与 VehicleTurretCore。静态检查未发现后二者丢弃 `wrappedMethod`。这些信息不能证明运行时兼容，也不能证明冲突；先修复 AAJ 自身异常，再由新日志判断。

## 日志如何区分问题

追捕期间每 0.5 秒采样，保留最近 80 条变化／心跳记录，自动写到 CET 模组目录的 `arrest-debug.json`，schema 2、version `0.6.0-preview.4`。5 秒心跳用于证明采样仍在运行。各探针独立捕获异常，门控失败不会遮住引擎计数。运行错误另写 `runtime_error` 条目，无需调用任何游戏 API。

| 字段 | 含义 |
|---|---|
| `stage`、`fault`、`errors` | 异常发生的循环阶段，以及各个独立探针的错误 |
| `aiEnabled`、`autoArrest`、`allowed`、`gate` | AAJ 实际读取的设置和玩法门控 |
| AI 的 `build=preview.4`、`ticks`、`tickReason` | REDscript 修复是否部署、AI Tick 是否运行及其返回路径 |
| `candidates`、`eligible`、`lastCandidate` | 最近一次扫描的候选／合格数量和最后一个候选的处理结果；不是所有候选的汇总原因 |
| `commandsSent`、`commandsRejected`、`executing`、`queued`、`other` | 引擎接受／拒绝命令的次数及当前租约的命令状态；接受命令不等于执行动画 |
| `shotsBlocked` | AAJ 射击拦截回调命中的次数，不等于阻止的子弹数量 |
| `pipelineHits`、`damageHits` | 以玩家为目标的两个伤害回调入口计数；即使 AI 未启用／Tick 未运行也记录 |
| `attacker`、`lastHit`、`meleeHits` | 最后攻击者记录 ID、攻击类型、警方身份、挂载／剧情标记，以及伤害控制结果和合格警员近战命中数 |
| `knockdownRequests` | 已调用原版状态效果的请求数，不能单独证明玩家真正倒地 |
| 玩家 `entries`、`down`、`recovering`、`officer` | 真实击倒入口次数、当前倒地／恢复状态、5 米内有效警员检查 |
| `arrest`、`phase` | 逮捕检查原因与保存状态；phase 3 表示已受理并等待转移 |

伤害／命令计数在服务生命周期内累计，菜单／门控重置只取消行为，不清空这些诊断计数。应比较同一次测试中前后事件的增量。其他伤害可能覆盖最后攻击者信息；文件是有界快照，连续变化时可能只有最近约 40 秒。测试失败后及时保留文件，避免再次追捕覆盖现场。

若 `ticks` 不增加，先查 Lua 阶段与桥接；若指令被接受但始终未观察到执行，查战斗行为仲裁（短时执行也可能落在采样间隔中）；若确有受伤而回调计数不增加，查不同伤害路径或包装链；若请求数增长但真实击倒入口不增长，查状态效果／动画响应；若已倒地但未受理，查 `officer` 和 `arrest`。这些是排查方向，不能仅凭一个计数认定其他模组冲突。

异常会暂停玩法循环并取消 AAJ 的短时命令，仅打印一次相同故障，同时继续诊断。正常读档／玩家生命周期重置或 CET 的“重试初始化”会解除暂停。诊断写盘失败不停止玩法循环。没有新增常驻无敌、子弹强制击倒或无条件传送。

## 安装与复测

1. 退出游戏，通过 Vortex 导入 `dist/Arrest-and-Jail-0.6.0-preview.4-Vortex.zip`，仅启用这一份 AAJ 并部署，重新启动游戏。CET 应显示 `v0.6.0-preview.4 loaded`。
2. 保持现有模组组合，确认“警方优先近战击倒（试验）”“倒地自动逮捕”均开启，牢房已配置。一至二星让步行近战警员命中，再测试持枪警员近距离接敌。
3. 观察真实倒地、5 米内有效警员受理及恢复后的转移。车内警员仍不独立受理逮捕；三至五星设施尚未开放。
4. 如果失败，保留游戏 `bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail/arrest-debug.json` 和 CET `scripting.log`。无需在倒地瞬间打开菜单导出。

安装包不携带本地设置、位置或诊断数据。本次没有直接写游戏目录或 Vortex staging。

## 验证与边界

- LuaJIT 全部源码语法、55 个核心用例、11 个警方生命周期用例以及设置、适配器、床门、睡眠和诊断测试通过。
- 新增回归覆盖：禁止 Lua 直接调用有问题的重载；类型桥接缺失时拒绝玩法；门控抛异常仍收集 AI 证据；不依赖游戏 API 的故障记录；故障只执行一次、持续诊断且生命周期重置后可重试。
- REDscript 有／无 Mod Settings 两种编译通过；与本机 Codeware、Mod Settings、MaxTacRAM、VehicleTurretCore 共 30 份依赖脚本的隔离共同编译通过。沿用 Codeware 既有返回路径警告。
- 构建校验资源与脚本哈希，Vortex 包校验完整性及准确文件清单。离线测试不模拟 CET ABI、AI 仲裁或真实状态动画；必须由本版游戏内复测确认修复效果。
- 全整合包离线编译在前一轮因其他模组语法与 CLI 版本差异失败，本轮未重复该无效验证；不宣称整合包运行兼容已验证。
