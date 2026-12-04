> 当前版本 0.5.0 已将床门接入正式牢房并删除独立试验入口；以下保留历史记录，当前行为见 [0.5.0 接入记录](PRISON-NATIVE-0.5.md)。

> 0.4.11 增量：睡眠三段 originMarker 改为直接 Entity/Tag 床引用，详见 [定位记录](SLEEP-ALIGNMENT.md)。玩法参数通过可选 Native Settings 或 CET 回退编辑，保存到 settings.json；CET 工具改为折叠分组，紧急按钮复用快捷键的睡眠中止/参观返回/释放分流。实机对齐与菜单验收待完成。

# 技术备忘：Arrest and Jail v0.1.0

日期：2026-12-03。状态：CET 原型代码完成，离线测试通过，用户反馈第一版实机测试成功；完整验收项目尚未逐项确认。

本文保留 v0.1 的设计记录。v0.2 已新增游戏资源转换、动态牢房实体、盒体碰撞、床旁交互和开门释放；当前实现与验证边界见 [牢房接入备忘](CELL-INTEGRATION.md)。

2026-12-03 更新：用户反馈 v0.2.1 测试通过。v0.3.0 新增 REDscript / Codeware 原生 HUD，替换正常游玩的 CET 面板；CET 留作设置与诊断。当前 UI 架构、验证边界和下一阶段物品暂管事务设计见 [UI 与暂管备忘](UI-AND-CUSTODY.md)。背包暂管尚未启用。

随后修正：v0.3.0 实际为自定义 ink 浮层，不是原版交互。用户反馈出屏和风格违和，要求原版床门及其自带提示/动画；v0.3.1 已撤下浮层。原版交互资源调查、门控探针和未完成项见 [原版交互方案](NATIVE-INTERACTIONS.md)，不以此前的 HUD 编译通过代替原版交互验收。

v0.4.0：新增 CET 免费直接入狱（本次罚款 0、保留原有欠款、不修改后续逮捕规则），以及独立的原版床门试验区。原版睡眠使用独立 `.scene` / `.questphase`，由 ArchiveXL 加载，只写自己的测试 facts；本轮不跳时间。门使用原版 Door 设备事件队列，实际状态回读；试验区故障与核心刑期隔离。40 项核心回归及新试验区替身合同通过，另有红脚本编译与资源往返校验；实机尚未确认。详情见 [本轮技术与测试说明](NATIVE-LAB.md)。

v0.4.1：用户确认原版门正常，指出床可见但无碰撞/睡觉提示。本机 archive 与 0.4.0 包哈希一致，ArchiveXL 在 19:35:53 日志已合并 AAJ 阶段。原床 ent 的碰撞是 0.1 米查询球，Interaction Object 过滤、simulation masks 为 0，不能充当阻挡床体。新增主体尺寸的 World Static 实心盒及独立查询盒；原床外观/rig 保留。睡觉选择改由床的 native interaction component 与引擎默认映射提供，CET 只启用选择，按下原版交互才写场景请求。新增 enabled/phaseAck/entered 诊断、床组件和引擎 tag 解析检查，无法从 0.4.0 的证据唯一断言场景选择未显示的具体引擎原因，需实际复测新入口。脚本只处理 AAJ 专属 tag，未替换原版方法或覆盖他人资源。

v0.4.2：用户报告碰撞正常、提示仍不出现。20:09:18 日志显示床组件和引擎 tag 就绪、距离 1.2 米、enabled=1 但 request=0，故障在交互提示/输入侧。弃用普通 GameObject + 原始 InteractionChoice，接入原版 GenericDevice / GenericDeviceControllerPS / CustomDeviceAction；恢复完整 default_device_interaction 的 direct 与 LogicArea 层、原版设备过滤及映射。原版设备自动注册交互上下文、根据 enabled fact 生成动作并在输入后分发 OnCustomAction。床专属的 GetActions 和 OnCustomAction 包装先按 tag 过滤，其他设备调用原方法；没有替换所有物件的交互回调。移除 0.4.1 添加至 GameObject 的床回调。原模板 mq001 的动作、facts、操作全部清除；不保留原任务副作用或可在读档时重放的 GenericDeviceOperation，场景请求只在实际玩家动作到达后写入。仍需实机确认提示、执行和动画。

v0.4.3：用户确认原版交互提示已经出现，按下后仍自由移动，选项消失，必须手动 Abort + Enable。20:45:36 CET 记录 enabled/request/ack/entered/busy/done=0/1/0/0/0/0，表明动作派发成功，尚无阶段回执。对比原版 questInputNodeDefinition：入口名 socketName=In1，但节点输出必须为 Out；旧构建错误地把输出也命名为 In1。修正为原版 CutDestination + Out，补齐其他节点的 CutDestination。

ArchiveXL 的 ForceStartNode ID 来自阶段路径及父节点，曾启动的坏图可能随存档保留，故改为 launcher_v2.questphase；XL 配置同步更新，不打包旧路径。新图走过入口写 launcherVersion=2，仍独立监听 request/abort，不触碰主任务。

恢复采用取消回执：无阶段回执等待 15 秒，有回执等待 45 秒，仅累计安全游玩时间。菜单/读档/引擎 IsEntityInScene=true 或查询失败均不累计；超时写 retry=1、request=0、abort=1，等待阶段清除 abort/request/busy 后重新启用床。Lua 不直接清除 busy 或玩家控制状态。retry 使用本存档 fact，读档后继续等待取消回执；手动 Abort 清除 retry/done/诊断标记，保持关闭。完成节点到达且阶段及引擎均已交还控制后自动再次启用。若阶段根本未运行，取消回执不会到达，保持禁用并通过 Launcher/Retry/abort 诊断，不以固定延时冒充恢复成功。

离线验证新增：实际 cooked 任务入口 socket、所有请求/取消循环连接端点、场景目标输入序号、XL 新路径及 archive 内旧路径排除；替身测试覆盖超时、进展重置、菜单/载入、真实场景和接口失败保护、取消回执、读档恢复、完成重试与手动中止。红脚本本轮未修改，打包继续核对此前离线编译报告的源文件哈希。40 项核心回归通过；原版躺下/起床、镜头对齐和实机取消仍未验收。

v0.4.4：用户报告 0.4.3 读档崩溃。21:01:41 转储为 EXCEPTION_ACCESS_VIOLATION，读取 0x34；redscript 已编译完成，ArchiveXL 已合并 launcher_v2。转储中出错指令为 cmp dword ptr [r8+0xC],0，r8=0x28，调用者向空资源指针加了 0x28。无符号信息，不能仅凭该指令认定具体类。核对 cooked 睡眠图发现明确资源错误：startNodes 仍列出原版 1/490/493/495/434，后四个节点已被删除。该问题与空节点加载相符，运行时因果仍需新版读档复测确认。现重建 startNodes=[1]，递归校验整个场景所有 scnNodeId，而非仅输出连线；首次阶段入口先清除残留请求后才监听。恢复 v0.4.2 原始 launcher.questphase 资源作为路径兼容，不在 XL 再注入旧图；其 SHA-256 固定并纳入构建校验。详见 [崩溃记录](CRASH-2026-12-03.md)。本轮不编辑存档，不直接部署游戏或 Vortex staging。

v0.4.5：0.4.4 已能读档并恢复 Launcher:2、床和 tag，但按睡觉仍在 21:21:40 崩溃。minidump 与上次同一指令/地址；深入调用者可见其按 actorId 取得玩家运行时条目，NPC 数量为 0，仍取索引 3，其 playerActorDef 指针为 0。随后函数按 scnPlayerActorDef.animSets 的 0x28 字段读取，在 [0x28+0xC] 崩溃。源资源保留 playerActors[0].actorId=3，以及两段动画、镜头和 actorBehaviors 的 performer=769，这是删除三名 NPC 时遗漏的索引重排。现统一 actorId=0、performer=1（1+256*actorId），校验 cooked 图中所有 typed 演员/performer 引用，并以旧构建作失败对照。此证据补充此前仅凭入口问题的判断：入口悬空确需修复，但不能解释所有场景执行错误。详情及复测边界见 [崩溃记录](CRASH-2026-12-03.md)。

v0.4.6：用户反馈 0.4.5 只有闭眼，身体不躺下且自由移动。CET 显示 21:31:46 ack/entered/busy=1，21:32:08 done=1，随后 request/busy 清零，距离从 1.3 增至 4.5 米；因此图执行和身体接管必须分别验证。读取本机 basegame_4_animation.archive 的 q001 player male/female 动画包，确认两个 turn90 片段均存在且时长对应 9733/9600ms，不能将问题归于片段缺失。当前怀疑是身体 root motion 额外 Entity/Tag originMarker 的解析；改为原版 section8 所用 Global+空 NodeRef、相对 phase.sceneLocation=床 tag 的方式。该原因尚未实机证实，作为针对性修正交付。床专属诊断加入实际玩家 SceneTier、SceneSystem.IsEntityInScene 与镜头控制状态，只读、不强制冻结或改 tier；红脚本重新离线编译。构建新增男女实际片段名称/时长、动作 marker 和 phase 场景定位合同验证，仍不以完成 fact 证明动画成功。详见 [测试与定位记录](NATIVE-LAB.md)。

v0.4.7：用户指出 0.4.6 人物躺在地上；此前仅修正 marker 解析，未完成床面和朝向校准。这次导出原版床 mesh GLB 与男女 q001 player 骨骼动画，采样关节全局姿态并组合原场景 trajectoryLOD 的根运动。确认床 rig 的 base 与 Base slot 两次旋转相消，网格与实体局部坐标一致。以 -Y 枕头方向放置躺卧终点，再用两套躯干姿态的平均值拟合起床起点，修复之前直接使用公寓世界差值的错误。45mm 皮肤间隙为明示估计；离线男女头/脊柱/骨盆衔接误差约 0.5–1.2cm，脚的出入床位置及旋转床变换已校验。派生 profile 纳入 cooked 资源和打包哈希校验，原动画/网格不复制进包。离线骨骼预览与限制见 [对齐备忘](SLEEP-ALIGNMENT.md)；不以骨骼图代替游戏中皮肤、镜头、碰撞验收。

v0.4.8：用户截图指出 0.4.7 方向不对，要求俯视顺时针约90°。按实机反馈在现有拟合上施加共同 Z 轴 -90° 旋转，绕床中心同步变换 down/up 的 XY 与 yaw，保留 Z。不是单改一个动作或镜头角度。profile schema2 保留 fit 原值并显式记录 runtime_basis_correction，避免把离线预览视为运行时方向已确认。逐骨验证新放置等于旧放置整体旋转，男女躯干接缝误差与高度不变；实际烘焙位置/四元数及包内容再校验。新方向仍待用户实测。

## 目标与本版范围

当前测试版 0.4.10：针对用户左右交互分别得到红/黑睡姿、起床穿床站床上的示意，停止经验偏移累加。改用明确命名 Local 床标记、TeleportToStart 固定放置、关闭动作 Z 贴地，增加原版躺卧 idle 保持连续 Tier4；完成后仅在实际观察到本轮 Tier4、任务清理完成且当前安全时提交一次床侧落地对齐，回读位置确认后恢复交互。此前关于空 Global NodeRef 相对 sceneLocation 的推断未经引擎实测证实，本轮显式修正；最终左右一致性仍待实机验收。实现、一次落地对齐的条件与限制见 [固定床位记录](SLEEP-ALIGNMENT.md)。

在原版低通缉等级“持续攻击直到死亡”的路径之外，提供玩家主动选择的处罚流程：一星/两星投降 → 清除警方追捕 → 转移 → 每星罚款 1,000 欧元 → 服刑/跳过 → 释放。

本版投降通过 CET 快捷键触发，要求玩家面向 15 米内的活跃警员。没有接管 NPC 行为树，没有保证投降请求处理前玩家不会被击杀。被打倒自动逮捕、警员主动接近、收枪动画、黑屏演出、床铺交互、专用监狱地图均留待后续开发。

## 技术选型

使用 CET Lua，只需将模组目录放入 CET 的 `mods`。金钱、通缉、世界时间和传送接口均可在脚本层调用，因此没有先引入 native 插件或 redscript。`core.lua` 不依赖游戏对象，方便在 LuaJIT 2.1 中测试流程；`game.lua` 封装 CET、quest facts 和地点文件；`init.lua` 注册生命周期、四个快捷键和 ImGui 面板。

这不属于标准 REDmod 打包模组；REDmod 的资源部署工具和旁边的 Blender 插件无法替代 CET 执行这些 Lua 脚本。

## 状态与副作用

```text
空闲（phase=0）
  └─ 检查角色/场景/星级/地点/警员
       └─ police：请求 Safe，等待星级归零（内存态）
            └─ booking：请求传送，等待距牢房 ≤2 米（内存态）
                 └─ 扣款 + 记录欠款 + 写刑期 → 服刑（phase=1）
                      └─ 自然到期 / 跳过 / 紧急释放
                           └─ 写释放意图（phase=2）+ 请求返回
                                └─ 确认距释放点 ≤2 米
                                     └─ 推进到绝对目标时间 / 紧急释放不推进
                                          └─ phase=0
```

扣款前确认到达目标，避免“请求传送即收费”。初次记账和 facts 写入在同一个 Lua 回调内完成，不主动让出执行；写入抛错时尝试退还本次扣款、恢复旧欠款并返回原位。这不是引擎级原子事务，不能保证进程崩溃或原生层错误下的跨系统原子性。

投降时立即提交警方 Safe 请求；请求一旦生效，取消后也不会重新伪造原星级。比如随后入狱转移失败，玩家可能已经消除通缉但没有受罚。第一版接受这个失败路径，以免“恢复警方状态”覆盖新发生的犯罪或剧情控制；后续可评估延迟解除、过渡演出或额外锁存机制。

Safe 请求等待最长 5 秒；转移等待最长 12 秒，均以允许游玩状态的累计时间计。超时不每帧重复发请求。释放超时保留 phase=2，等待手动重试；重新读档会自动尝试恢复释放。警方重新升到三星以上时取消尚在等待警方响应的投降。

## 接口核对

参考公开脚本和 NativeDB 核对以下符号，**符号存在不等于已经在当前游戏中跑通**。

| 用途 | 接口/字段 | 使用方式 |
|---|---|---|
| 读星级 | `Game.GetPlayer():GetPreventionSystem():GetHeatStageAsInt()` | 仅接受 1、2 |
| 解除追捕 | `PreventionConsoleInstructionRequest`，`instruction=EPreventionSystemInstruction.Safe`，`heatStage=Heat_0` | `QueueRequest` 后轮询结果；不直接调用私有 `ChangeHeatStage` |
| 找警员 | `TargetingSystem.GetLookAtObject(player, true, false)` | 开启视线检查，再检查 NPC 类型、`IsCharacterPolice`、死亡/失能和距离 |
| 金钱 | `Items.money` → `ItemID.FromTDBID`；交易系统 `GetItemQuantity` / `RemoveItem` / `GiveItem` | 检查扣款 Bool；零金额不调用删除 |
| 保存数据 | `QuestsSystem.GetFactStr` / `SetFactStr` | 不替代游戏正常存档 |
| 传送 | `TeleportationFacility.Teleport` | 返回值无成功标记，后续位置确认 |
| 时间 | `GameTime.GetSeconds` / `TimeSystem.SetGameTimeBySeconds` | 使用入狱时计算的绝对时间下限，不反复加小时 |
| 场景防护 | UI、PhotoMode、Braindance、PlayerStateMachine、ActiveVehicle 黑板 | 不可读取时抛错停用流程，不猜测为“安全” |
| 生命周期 | `PlayerPuppet.OnGameAttached` / `OnTakeControl` / `OnDetach` | 清除待处理内存态，重新读当前存档 facts |
| 载入防护 | `LoadingScreenProgressBarController.SetProgress` / `QuestTrackerGameController.OnInitialize` | 加载期间不执行转移或计时 |

公开参考（查询于 2026-12-03）：

- [CET 源码与发行版](https://github.com/maximegmd/CyberEngineTweaks)
- [NativeDB](https://github.com/rayshader/cp2077-nativedb)，参考版本 `8cc508eb7fba9ca9206eda76ce790c0fb4490f1c`。
- [公开反编译脚本参考](https://github.com/0xra0/cyberpunk2077-redscript-decompiled)，参考版本 `f2f391da6b8d01f41c2c365dd512959c9edbbe63` 的 `vanilla/final.reds`。
- [psiberx CET Kit](https://github.com/psiberx/cp2077-cet-kit)，参考了黑板和会话观察思路；未将该库打包为运行时依赖。

下载到 `.reference/` 的参考资料只用于本地核对，不包含在发布包中。没有修改官方游戏资源，没有复制公开反编译文件进模组。

## 数据格式

所有刑期字段前缀为 `arrest_jail_v1_`：

| facts 后缀 | 含义 |
|---|---|
| `phase` | 0 空闲、1 服刑、2 正在释放；写完整状态时最后提交 |
| `remaining` | 剩余服刑整秒，每完整一秒更新 |
| `releaseTime` | 入狱世界秒数 + 星级 × 每星游戏小时数 × 3600 |
| `stars`, `fine`, `paid` | 本次逮捕时的星级、应缴和实缴 |
| `emergency` | 1 表示释放时不推进世界时间 |
| `debt` | 当前存档累计未付罚款；释放时保留 |
| `cell_valid`, `exit_valid` | 已保存的位置标记 |
| `cell_x/y/z/yaw`, `exit_x/y/z/yaw` | 坐标及朝向 ×1000，以整数存储，保留负值 |

`locations.json` 只存全局标定点，结构为 `{"jail":{"x":…, "y":…, "z":…, "yaw":…}, "release":{…}}`。本次收监会将地点快照写入 facts，所以安装配置与存档进度分开。没有生成全局 `state.json`，避免跨角色和旧存档串刑期。

只校验标定数据是有限数值，范围为 ±1,000,000；这个范围乘以 1000 后仍在有符号 32 位整数之内。它不代表这些坐标都是可游玩区域。刑期配置应保持为正的常规数值，避免超出 quest fact 的 Int32 范围。

## 实现边界和实际风险

- **地图与流送**：坐标接近只能证明位置被更新，不能证明远处室内地板、碰撞或门已加载。跨区/高差传送可能掉落。需要实测选择正式监狱地点，必要时做流送准备；本版无硬编码监狱坐标。
- **剧情**：场景层级、角色替换、超梦、强尼接管和赛博空间已拦截，但没有可靠地证明“所有任务都安全”。开放世界进行中的任务可能带倒计时或位置触发，时间跳过也可能影响它们。
- **战斗**：Safe 请求清理警方追捕，不保证解除帮派敌意。没有通用无敌、治疗或恢复生命值，因此不要在混战中假定投降能保命。
- **服刑约束**：8 米半径传回属于软约束，没有锁输入、禁武器、禁快旅或永久关闭警方系统。在牢房再次犯罪可能重新招来警察，不会每帧抹掉新通缉。
- **时间**：一星默认 60 实际秒对应至少 6 游戏小时；自然服满和跳过都使用同一世界时间下限。紧急释放是恢复工具，可被玩家主动用来免除剩余刑期。
- **加载**：未持久化尚未收监的投降/转移过程，也不尝试在新存档续扣旧的罚款。若恰在尚未确认到达牢房时保存，读入后可能位于牢房但没有刑期，应手动离开或读入更早存档。
- **热重载**：正式体验建议重启游戏；没有专门设计 CET 脚本热重载期间的内存态恢复。已写入正常存档的 phase=1/2 则可恢复。
- **兼容性**：没有检测其他警察/经济/传送/时间模组的冲突，也没有实机版本矩阵。CET 原生函数绑定行为仍需真实环境验证。

## 验证记录

开发机以 Python 3.12 + Lupa 2.6 的 LuaJIT 2.1 执行：

- 所有发布 Lua 文件语法检查通过。
- 26 项核心流程测试通过，覆盖低星/高星、罚款不足和补缴、暂停、重复触发、异步超时、转移失败、扣款失败、写入失败退款、读档恢复、释放重试与时间幂等。
- 适配层合同测试通过：负坐标/朝向 round-trip、存档隔离、金钱调用、警方请求字段、绝对时间下限、场景防护、警员视线/距离和传送参数。
- CET 入口初始化、会话/载入观察和四个快捷键注册 smoke test 通过。

上述测试使用替身对象，不能证明 REDengine ABI、CET 绑定、地图碰撞、NPC 的目标判断或第三方模组兼容性。详细实机验收项见 `ACCEPTANCE.md`。发布包生成后核对文件清单，确保不包含地点配置、参考资料或测试依赖。

## v0.1 时的下一阶段建议（历史记录）

用户已反馈第一版实机测试成功；尚未提供完整的逐项验收记录或游戏/CET 版本，不据此勾选全部验收项目。用户同时澄清：第一版坐标只是随便选的测试点，没有牢门或床，不能作为正式监狱默认位置。

下一阶段按用户选择先制作真实的牢房三维模型，再做床铺和释放交互。模型源文件、模块化 GLB、碰撞代理与预览位于 `assets/prison_cell/`，交接说明见该目录的 `README.md`。此阶段没有修改 v0.1.0 的玩法代码，没有把之前的测试坐标固化进模组，也未声称完成游戏资源转换或部署。

后续仍可考虑 redscript 的伤害/死亡流程钩子，实现“低星被打倒后逮捕”；需要区分警方伤害、普通敌人伤害、爆炸和坠落，不能简单全局拦截死亡。

v0.4.9：根据用户“再向右偏移一半床的距离”，按床局部 +X 平移半床宽（由网格计算约 0.673563m），两段 originOffset 同步增加该向量，保留 Y/Z/yaw。离线逐骨位移与接缝保持校验通过；仅生成 Vortex 包，实际落点待复测。
