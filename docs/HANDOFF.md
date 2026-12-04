# 新会话交接：财物主流程已验收

当前运行版本 **0.6.0-preview.11**，主流程已获用户实测认可。先读本文件、`AGENTS.md`、`CUSTODY-STATS-preview.11.md` 的实机验收结果，再读 `ROADMAP.md`。用户希望下一个大功能换会话开始；本轮财物主流程可以收尾，无需再把已通过的正常流程当成未解决故障。

工作区 `D:\WorkSpaces\Code\REDMod\Arrest and Jail`；游戏 `D:\SteamLibrary\steamapps\common\Cyberpunk 2077`；Git 分支 `feat/inventory-custody`。实现提交 `41147fa`，标签 `v0.6.0-preview.11`；后续文档提交只记录实测，无运行代码改变。

## 本轮证据与验收边界

2026-12-04 用户先读入旧版已经收存财物的牢内存档，再换更早存档完整测试入狱→睡觉→开门出狱→归还。日志版本为 preview.11；两次 serial 都为 4，因为读档会回退保存的序号，必须结合 checkpoints 的加载顺序识别。

- 旧版收存／新版归还：checkpoints 2–8，64 条容器与账本成功恢复，牢房约一秒自行就绪；64 条全部归还，held=0、returnPending=0、phase=0、error=None，warnings=6。旧条目没有新有效属性基线，继续旧校验；逐件明细已被后一次成功结果覆盖，不能把六项都说成已证实无害。容器恢复／数量归还通过，不等于跨版属性保真全通过。
- 新版完整流程：checkpoints 12–19，64 条全部收存／归还，29 条受保护而未收存；正常睡觉、开门出狱。最终 warnings=0、held=0、returnPending=0、phase=0、error=None；64 条都有前后五项有效属性快照，独立比较数值及配件槽／类型／seed／重数全部一致。四个原武器槽记录均 equippedAfterReturn=true。
- Grad 的 bare ItemLevel 仍有 0→10，同时由未持于手中变成手持；两侧有效五项值却完全相同，符合这次修复所区分的底层读数和有效数值。不要推广成任何 ItemLevel 改变都可忽略。
- 本轮无 AAJ 运行错误或转移超时。custody-error.txt 是旧 serial=2 的 target_parts_mismatch，不能当成本轮故障。出狱约 23 秒后的通缉发生在 phase=0，不是牢内通缉复发。

现场保存在 `backups/preview11-acceptance/`，更详细结论在 `CUSTODY-STATS-preview.11.md`。正常财物主流程验收通过；同版牢内保存重载后的完整属性保真、紧急归还、异常回滚、极大库存及更多物品类型仍是兼容性测试覆盖项，不阻止用户换会话。

## 当前实现

`r6/scripts/ArrestAndJail/Custody.reds`：独立持久化隐藏容器、存档内所有权账本，完整主 ItemID／双方数量校验，原物转移；不删除重建、不用玩家公寓／车辆仓库。嵌套配件使用原版有效身份（记录＋seed），并检查槽、数量与一一匹配。

最多 128 条／次原生静默批次，先统一卸武器；归还后空箱核对、空槽装备请求、等待两个 tick，再核对最终属性。新事务使用 ReinitializePlayerStats＋GetStatValueByType 读取玩家上下文的 Quality／ItemLevel／WasItemUpgraded／IsItemPlus／EffectiveTier；旧 bare 数值持续留作诊断。旧 schema=1/2 归还兼容，没有新基线就不伪造过去快照。

CET `modules/custody.lua` 处理生命周期、重试和自动诊断；`modules/core.lua` 在收存确认后提交刑期／罚款，合法到达释放点后持久化 releaseArrived，继续走远或读档不会阻断归还；`modules/game.lua` 管存档事实。试验选项仍默认关闭，用户已开启的设置保持。保护任务物品、钱、义体／拳头、当前穿戴非武器及快捷槽物品；无囚服／EquipmentEx 全量恢复，暂管不等于全面禁战。

历史修复：preview.7 长指纹阻断归还；preview.8 修复回滚阻断；preview.9 容许内部配件计数器重分配；preview.10 静默批次、释放到达持久化和最终检查；preview.11 改用有效属性。用户曾在 preview.9 归还途中改枪，但 preview.10 的两项 bare 差异不能归因该操作。

## 下一会话

按用户选择推进下一大功能。已知优先项是可按阶段切换的服刑禁战／警方追捕处理，以及 NPC 穿墙的碰撞与寻路检查。动态牢墙已有原生盒体碰撞但无专门导航阻挡，尚未证实穿墙原因。旧版一星回归曾是用户主动在路边牢房内开枪引发，不是已证实的解除追捕失败。

已确认后续方向：普通 1–2 星、重刑 3–4 星、特殊 5 星，基于可配置档案；重刑小屋只留床、特殊犯荒坂结局太空房间、手铐／拘束衣。门破解越狱按类别升级；越狱再捕加不可摘眼罩与约束，有限距离轮廓感知，保留交互／睡觉以及出狱复原。这些尚未实现，具体建议见 ROADMAP，不把建议追加刑罚等说成用户已确定。

非阻塞的小问题记录：读回另一存档后 CET 最近提示文字可能暂留上一档的六项警告，但账本已恢复为该档状态；新流程通知会覆盖。诊断始终以账本与加载顺序为准，不以旧 message 单独判断新错误。

## 发布与工作习惯

preview.11 已安装，22 文件哈希核对通过。备份 `backups/deploy-20261204-223549-968830`；运行包 SHA-256 `0ae315ad63c3409d604e7ffdcdfc7a9a228c5f34ffb6f82a0b2a4bd1c3146ce8`。73 项核心及其他 Lua 回归、12 项部署测试、REDscript 双配置与 30 个相关脚本隔离编译通过。实际游戏 REDscript 编译也成功；其他模组同方法替换警告不应无证据归因 AAJ。

用户已授权以后构建后自动部署；AAJ 已从 Vortex 移除，其他模组仍由 Vortex 管理。默认 `python tools/build_and_deploy.py`；游戏运行就前台等待自然退出，不杀进程、不覆盖运行中的文件、不重复请求部署许可。仅文档验收更新不需要重新部署，也无需让用户退出游戏。

保留 prison.json、locations.json、settings.json、Mod Settings 配置、CET 按键和存档。不要重建保管箱、清空未决账本或重新初始化 Git。新增实体需先构建和回读资源；一般脚本更新用默认发布流程。离线编译／部署校验不是新的游戏行为实测。
