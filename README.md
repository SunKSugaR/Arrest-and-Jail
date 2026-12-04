# Arrest and Jail — 逮捕与服刑

当前版本 **0.6.0-preview.11**：修正财物属性核对的数据来源。preview.10 实测 64 条原物全部归还、配件完全一致，只有 Ajax／Grad 的 bare ItemLevel 在 0 与 10 间变化。新事务以原版玩家上下文的 RPG 数值比较品质／等级／升级／加号／阶级，保留旧底层数值作诊断；不写死或强改装备属性。见 [本次证据与复测](docs/CUSTODY-STATS-preview.11.md)。新的数据读取方式仍待实机确认。

当前版本 **0.6.0-preview.10**：财物静默批量收存／归还，修复走离释放点导致归还暂停，装备恢复后再核对最终差异。preview.9 日志已确认 64 条原物全部归还、箱内无余物；两把武器的属性／配件差异仍需核对。见 [本次改动及测试](docs/CUSTODY-BATCH-preview.10.md)。以下为历史版本记录。

当前修复候选 **0.6.0-preview.9**：preview.8 两次测试入狱均因内部配件计数器变化误判取消，本版按原版有效身份比较内部配件，保留主物品完整 ID／数量校验，补齐配件明细及重复归还提示。见 [本次证据与复测](docs/CUSTODY-FIX-preview.9.md)。财物实机闭环仍待验收；以下保留历史记录。

当前修复候选 **0.6.0-preview.8**：修复 preview.7 收存后的属性指纹检查同时阻断回滚归还的问题，兼容原账本恢复，自动输出物品与转移前后诊断。见 [故障证据与复测顺序](docs/CUSTODY-FIX-preview.8.md)。物品暂管仍需实测，以下为历史说明。

当前候选 **0.6.0-preview.7**：财物暂管已接入收监和释放，使用独立持久容器与原物转移账本，失败保留恢复记录。游戏“模组设置 → AAJ 逮捕与服刑 → 收监暂存财物（试验）”开启，默认关闭，等待原生持久化／物品保真实测。首版保护任务物品、义体、当前穿戴与快捷槽物品。安装包为 `dist/Arrest-and-Jail-0.6.0-preview.7-Vortex.zip`，开发机使用自动部署。见 [范围、恢复和测试步骤](docs/CUSTODY-preview.7.md)，换会话先读 [交接记录](docs/HANDOFF.md)。以下为历史版本说明。

最新候选 **0.6.0-preview.6**：根据 preview.5 实测，首次逮捕失败发生在解除追捕确认超时。新增有上限的重试和回执；射击暂挂保持等待而非反复结束动作；牢房超时后自动在原位置继续恢复。详见 [证据与复测说明](docs/RELIABILITY-preview.6.md)。以下版本说明保留历史记录。

最新候选 **0.6.0-preview.5**：修复真实倒地被牢房就绪检查挡住的问题；新增持枪警员的原版瞄准／保持位置指令和一次投降窗口，补全床门诊断。详见 [本版行为与复测](docs/WARNING-AND-ACCEPTANCE-preview.5.md)。使用下方自动部署流程安装。

**本机开发流程已调整：从下一次更新开始，运行 `python tools/build_and_deploy.py` 自动验证、构建并部署；游戏运行时等待退出后继续。** 首次切换前在 Vortex 移除 AAJ 并部署一次，其他模组不受影响。本次 preview.4 保留用户的手动安装。详见 [自动部署说明](docs/AUTO-DEPLOY.md)。下文 Vortex 安装步骤保留用于人工安装与历史版本。

最新候选 **0.6.0-preview.4** 修复实际日志确认的乘车查询重载异常：此前玩法循环中断，警方 AI 与逮捕都未执行。新增独立循环／伤害／命令／击倒诊断。通过 Vortex 安装 `dist/Arrest-and-Jail-0.6.0-preview.4-Vortex.zip`，保持两项警方开关开启；修复效果待实机复测。详见 [本次证据、日志与复测说明](docs/RUNTIME-FIX-preview.4.md)。以下为历史阶段记录。

最新候选为 **0.6.0-preview.2**，安装包 `dist/Arrest-and-Jail-0.6.0-preview.2-Vortex.zip`。新增默认关闭的“警方优先近战击倒（试验）”，以及受理后的攻击保护和警方登记表识别。开启方法、覆盖边界与测试步骤见 [警方 AI 说明](docs/POLICE-AI-0.6.md)。以下为上一阶段记录。

当前候选为 **0.6.0-preview.1**：可配置罪犯档案、受理快照与倒地自动逮捕已接入，等待实机验收。通过 Vortex 安装 `dist/Arrest-and-Jail-0.6.0-preview.1-Vortex.zip`。具体变更、安装与测试步骤见 [0.6 击倒逮捕说明](docs/KNOCKDOWN-0.6.md)。警方主动击倒 AI、财物暂管、重刑/特殊设施及约束尚未完成。下文保留 0.5.0 已验证基线说明。

为《赛博朋克 2077》Windows PC 版制作的 CET / REDscript 模组，使用 Codeware 动态牢房与 ArchiveXL 睡眠场景。

**通过 Vortex 安装和部署：`dist/Arrest-and-Jail-0.5.0-Vortex.zip`。同一配置档只启用一个 AAJ 版本。** 不直接覆盖游戏目录。

## 0.5.0 更新

- 将已由用户实测通过的 0.4.11 原版床睡眠资源接入正式牢房。靠近床选择游戏原版“睡觉”，完整播放躺下、躺卧、起床；确认落到床侧后才结算剩余刑期。
- 正式牢房使用原版门设备。收监时关闭并锁定，确认门锁与关闭后才收费；刑满后解锁，玩家用游戏交互开门，走到门外走廊才释放。
- 移除牢房旧床模型及碰撞、旧门框和旧旋转门的运行时生成。原版床朝向使起床落点位于牢房内侧通道。
- 优先接入 **Mod Settings**，没有它时回退 **Native Settings**，两者都不可用时回退 CET。两套游戏菜单框架是不同的依赖。
- CET 删除独立床门试验区、手动启用睡眠、锁门/解锁试验按钮、长诊断面板和旧手动标定工具。保留状态、紧急按钮、“玩法配置”和“牢房与维护”。免费测试入狱留在维护中。

2026-12-04：用户确认 0.5.0 测试成功。该反馈记录为整体实测通过，不据此推断所有角色、装备组合及异常路径已逐项验证。

下一阶段计划：可配置犯人分级、击倒后 5 米内警察自动逮捕、各类警察优先击倒 AI、财物暂管、重刑/特殊犯约束装备及收押设施。详见 [后续开发计划](docs/ROADMAP.md)；这些功能尚未接入当前安装包。

## 安装与升级

1. 需要适配当前游戏版本的 CET、RED4ext、Codeware、redscript、ArchiveXL。可选配置依赖为 Mod Settings 或 Native Settings；整合包已有依赖无需重复安装。
2. 升级前结束或中止睡眠，建议在牢房外存档。**退出游戏**，通过 Vortex 导入 0.5.0，停用旧版，启用新版并部署，再启动游戏。
3. CET 控制台应显示 `[Arrest and Jail] v0.5.0 loaded`。在 CET 打开 **Arrest and Jail | 0.5.0 → 牢房与维护**，需要时放置牢房或测试入狱。
4. 已有 `prison.json` 位置继续使用；换版本前可备份，并在新版模组目录恢复该文件。服刑中的存档继续使用其房间位置快照。
5. 旧床门试验区在正常载入后自动清理；若旧存档仍在试验睡眠中，先请求中止并等待场景回执，再清理。只操作 AAJ 自己的标签实体。

运行资源仍保留 `arrest_and_jail_native_lab.archive` 文件名和兼容任务路径，这是保存兼容需要；不再提供独立试验区玩法。

## 使用

首次放置：在平坦空旷处，通过 **牢房与维护 → 前方 12 米放置 / 移动牢房** 放置模型。需要约 8×8 米空间，不自动检测地形或建筑重叠。床门就绪后可参观。人在牢房范围内、服刑中或睡眠中不能移动建筑。

在 CET Bindings 绑定：

- `Surrender (1-2 stars)`：面向活着、有视线且在配置距离内的警员投降。
- `Emergency release / abort sleep`：睡眠时中止动画；普通服刑时紧急释放；参观时返回。中止后等待恢复控制，再按一次可紧急释放。
- `Pay outstanding fine`：补缴欠款。
- 旧 `arrest_jail_skip` 绑定保留用于旧手动监狱存档/重试；正式牢房的床和门使用游戏原版交互键。

| 通缉 | 行为 | 默认罚款 | 默认刑期 | 默认世界时间 |
|---|---|---|---|---|
| 一星 | 可向警员投降 | 1,000 欧元 | 60 秒 | 6 小时 |
| 两星 | 可向警员投降 | 2,000 欧元 | 120 秒 | 12 小时 |
| 三星及以上 | 保留原版追捕 | — | — | — |

确认警方清除通缉、到达牢房且门已关闭锁定后才收费。余额不足时扣除现有余额，差额成为当前存档欠款；不自动扣款，也不扣成负数。

服刑可等待倒计时，也可看向床选择“睡觉”。睡眠请求、动画和落地确认期间暂停普通倒计时与软禁传送；中止睡眠不跳时间、不清空剩余刑期。完成睡眠或自然服满后，将世界时间推进到入狱时记录的绝对释放时间，已有更晚时间不会倒退。

刑满门解锁，使用原版交互打开，走到门外走廊完成释放。紧急释放返回被捕前位置，不推进世界时间，保留已缴罚款和欠款。

菜单、照片模式、超梦、加载、受限剧情、死亡和乘车期间暂停正常流程。刑期和欠款随游戏存档保存，不强制自动存档。旧手动监狱存档仍可通过旧绑定释放，但不再提供新标定入口。

## 游戏内配置

**推荐入口：游戏菜单 → 模组设置 → AAJ 逮捕与服刑。** 这是 RED4ext 的 **Mod Settings**，不是 CET 设置面板。改完按该菜单的应用/保存操作。参数由 Mod Settings 保存在其配置中，Lua 读取当前值。

可调整每星罚款、每星服刑秒数、每星游戏小时数、警员距离。罚款与刑期对下一次收监生效；已有刑期不重新计价/计时，警员距离立即生效。床门交互由原版设备管理，旧交互距离参数不再显示。

没有 Mod Settings 时，使用 **游戏菜单 → 模组 → Arrest and Jail**（Native Settings），自动保存到 AAJ 的 `settings.json`。两者都没有时，CET “玩法配置”提供回退编辑。优先级为 Mod Settings > Native Settings/CET 的 settings.json > config.lua；Mod Settings 启用时不会被旧 settings.json 覆盖。旧自定义设置如需沿用，请在新菜单中重新设置。

高级超时、软禁半径等仍在 `config.lua`，修改后重启。安装包不带个人位置、settings.json、Mod Settings user.ini 或游戏存档。

## 维护与验证

- 床门未就绪：检查两份 AAJ archive、REDscript 编译和 Codeware，重启游戏后在“牢房与维护”重试初始化。
- 睡眠卡住：使用紧急按钮/快捷键中止，等待原场景交还控制。中止不会凭空结算刑期。
- API 错误：复制 CET 错误，恢复依赖后重试初始化；不要在睡眠中重建实体。
- 卸载：先结束睡眠、紧急释放/离开牢房并存档，再通过 Vortex 卸载和部署。

```powershell
python tools/test.py
python tools/validate_hud.py
& 'D:/SteamLibrary/steamapps/common/Blender/blender.exe' --background --factory-startup --python tools/export_cell_game.py
python tools/build_cell_game.py
python tools/validate_cell_game.py
python tools/build.py
python tools/package_vortex.py
```

`validate_hud.py` 名称保留，会分别编译无 Mod Settings 和带本机 Mod Settings 的脚本。睡眠资源保持 0.4.11 已实测的版本；若修改睡眠资源，先运行 `tools/build_native_lab.py` 并检查资源校验报告。所有构建和校验输出到项目目录，不写游戏目录。

详见 [0.5.0 接入记录](docs/PRISON-NATIVE-0.5.md)、[验收清单](docs/ACCEPTANCE.md)、[睡眠对齐历史](docs/SLEEP-ALIGNMENT.md)、[Vortex 恢复记录](docs/VORTEX-RECOVERY.md)。
