# 新会话交接：财物暂管之后


最新已部署 **0.6.0-preview.11**，先读 `CUSTODY-STATS-preview.11.md`。preview.10 已实测静默批量归还，serial=4 64 条全部归还、所有配件一致；仅 Ajax bare ItemLevel 10→0、Grad 0→10，两件最终均已装备。用户明确本次未改装。之前已承认中途改装仅适用于 preview.9 的瞄准镜差异，不能用于解释本轮。

preview.11 新条目新增 player-context RPG 属性快照，以原版 ReinitializePlayerStats + GetStatValueByType 对比 Quality／ItemLevel／WasItemUpgraded／IsItemPlus／EffectiveTier；旧 bare 四项值仍全程记日志，持枪状态也新增记录。配件／主 ID／数量仍严格检查；旧账本没有新基线时保留旧比较，不伪造历史快照。尚不能把 bare 变化精确归因为某个原生缓存或其他模组，也不能用离线编译证明新属性校验已实机通过。

2026-12-04 preview.11 已在用户正常退出后自动部署，22 文件哈希校验通过。备份 `backups/deploy-20261204-223549-968830`；运行包 SHA-256 `0ae315ad63c3409d604e7ffdcdfc7a9a228c5f34ffb6f82a0b2a4bd1c3146ce8`。73 项核心及其余 Lua 回归、12 项部署测试、REDscript 双配置及 30 个相关依赖脚本隔离编译通过。新的有效属性对比仍待用户新一轮收存／归还测试；不是已经证明两个旧警告都无害。

以下保留上一版部署与实现记录。

当前已部署 **0.6.0-preview.10**，先读 `CUSTODY-BATCH-preview.10.md`。工作区 `D:\WorkSpaces\Code\REDMod\Arrest and Jail`；游戏 `D:\SteamLibrary\steamapps\common\Cyberpunk 2077`；分支 `feat/inventory-custody`。本会话继续完成财物功能，不提前开始下一大功能。

preview.9 已实际部署且被本次游戏加载。最新 serial=3：64 条收存、64 条归还、held=0、returnPending=0、phase=0、error=None，保护物品 30 条未收存。两条差异为 Ajax 的 ItemLevel 0→10、瞄准镜槽增加一件；Grad 卸下时 ItemLevel 10→0，配件不变。无法仅据日志归因其他模组或玩家操作。现场备份 `backups/preview9-review/`；其中 custody-error.txt 是 serial=2 的旧失败，不是本次新失败。

preview.10：最多 128 条／次的原生静默转移；先统一卸武器，逐条原物所有权账本仍保留；超过上限下一 tick 继续。归还等装备回调两次 tick 后重算最终警告，保留转入箱内／刚归还／最终状态明细。新事实 releaseArrived 在到达门外后持久化，后续走远／关门／读档不再阻断归还或拉回门口。旧账本 schema=2 不清空；没有原子背包快照 API，也不承诺所有物品严格一帧完成。

2026-12-04 preview.10 已在游戏正常退出后自动部署，回执 installed、22 文件哈希校验通过。备份 `backups/deploy-20261204-222335-085094`；运行包 SHA-256 `f6cc183fa05dc6effd44ca02ae883119717b03ec9af41068fb086530c773d4a2`。73 项核心测试、财物／提示／适配器回归、12 项部署测试、REDscript 有／无 Mod Settings 编译及 30 个已安装相关脚本隔离编译通过（仅 Codeware 既有返回路径警告）。新批次、静默提示、最终属性以及牢内存读档保真仍待实机验收。

## 当前实现

- preview.6 用户反馈总体流程可用；日志有主动投降和倒地逮捕两次完整收监／释放，解除追捕重试生效，牢房自行就绪。
- 当时服刑中出现一星是用户在路边测试牢房内主动开枪重新引发，不应称为首次解除追捕失败或无证据归因其他模组。
- preview.7 接入物品暂管试验：独立持久容器、原物转移、持久账本、收监前核对、正常／紧急归还、回滚、受理快照及诊断。默认关闭，菜单显式开启；原生持久化和保真仍待用户实测。
- 首版保护当前穿戴、快捷槽物品、任务物品及义体。尚无囚服借用或 EquipmentEx 恢复；暂管不等于禁战。
- 原物不按类型删除重建，不触碰公寓／车辆仓库。卸载／降级前先领回所有财物。容器丢失不能靠生成新空箱修复。

主要文件：`r6/scripts/ArrestAndJail/Custody.reds`（原生持久账本与转移）、CET `modules/custody.lua`（分批／恢复入口）、`modules/core.lua`（收监／释放提交点）、`modules/game.lua`（存档事实与桥）、`tools/build_cell_game.py`（隐藏库存实体）。运行包从 `build/game/packed/archive.archive` 取资源，不能只修改源模型或只打 Lua 包。

## 下一会话先做什么

先阅读用户本次财物测试反馈和最新 `arrest-debug.json`、`custody-debug.txt`、CET scripting 日志及 REDscript 编译日志，区分当前会话与旧错误。读取 `.aaj-deployment.json` 确认实际部署版本和哈希，不把源码版本当作已加载版本。若财物测试失败，先收尾恢复与修复，再做下一大功能。

后续优先项：可按阶段切换的服刑禁战／警方追捕处理；NPC 穿墙的碰撞与寻路检查。牢墙已有原生盒体碰撞，但动态牢房没有专门导航阻挡；原因尚未证实，不得声称已经解决。

已确认后续设计：普通 1–2 星、重刑 3–4 星、特殊 5 星，按可配置档案；重刑小屋只留床、特殊犯荒坂结局太空房间、手铐／拘束衣。后续门破解越狱按类别升级，越狱再捕加不可摘眼罩和约束；有限距离轮廓感知，保留交互／睡觉与出狱复原。所有这些尚未实现，详情与建议默认值见 ROADMAP，勿把建议星数或追加刑罚当作用户已定数值。

## 部署与验证习惯

用户已授权构建后自动部署。AAJ 已从 Vortex 移除并完成过直接安装；其他模组仍由 Vortex 管理。默认 `python tools/build_and_deploy.py`，游戏运行则等待正常退出，不杀进程、不覆盖运行中的文件、不再次索要例行部署许可。

新增实体需先 `python tools/build_cell_game.py` 和 `python tools/validate_cell_game.py`；普通脚本发布使用默认流程完成 Lua、REDscript（有／无 Mod Settings）、已安装相关依赖隔离编译、部署测试、打包及哈希核对。离线编译存在 Codeware 自身既有返回路径警告，不能据此说 AAJ 编译失败，也不能把编译成功等同实机成功。

已有 `prison.json`、`locations.json`、`settings.json`、Mod Settings 配置、CET 按键和存档必须保留。新会话不要重新初始化 Git 或覆盖用户配置。用户希望下一大功能换会话，本轮重点是财物暂管、测试说明和交接。
