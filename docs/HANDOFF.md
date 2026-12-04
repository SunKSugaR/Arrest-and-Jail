# 新会话交接：财物暂管之后

最新候选为 preview.9，优先读 `CUSTODY-FIX-preview.9.md`。preview.8 两次测试失败均为 `target_parts_mismatch`，实际都完成回滚归还。精简证据保存为 `tests/fixtures/custody-preview8-counter-drift.txt`：flash 内部配件只有 uniqueCounter 改变。preview.9 只对内部配件采用原版类型＋seed 有效身份，主物品和数量仍严格检查，另修提示去重和配件诊断截断。财物功能尚未实机闭环，用户要求本会话收尾后再换会话。

工作区：`D:\WorkSpaces\Code\REDMod\Arrest and Jail`。游戏：`D:\SteamLibrary\steamapps\common\Cyberpunk 2077`。分支：`feat/inventory-custody`。当前源码修复候选：`0.6.0-preview.8`。先读取本文件、`AGENTS.md`、`CUSTODY-FIX-preview.8.md`、`CUSTODY-preview.7.md` 和 `ROADMAP.md`。

preview.7 用户测试失败：5 项转入保管箱后第 5 项目标指纹不同，取消收监并归还 4 项，剩余 1 项又被来源指纹阻断。preview.8 修复归还阻断并加入旧账本恢复及自动诊断，不能把实际属性差异原因当作已证实。用户明确要求本会话把财物功能做完再换会话；先完成物品测试／修复，不开始下一大功能。

2026-12-04 preview.8 已自动部署，22 文件校验通过，备份 `backups/deploy-20261204-212033-788342`。70 项核心测试、财物恢复／自动诊断测试、12 项部署测试及 REDscript 双配置／相关依赖编译通过；等待用户复测旧账本恢复、新收存及存档重载／释放闭环。保留现有开关设置，新的诊断会自动写入 `custody-debug.txt`，失败另存 `custody-error.txt`。

2026-12-04 已在用户正常退出游戏后自动部署 preview.7，22 个运行文件哈希校验通过；回执 `.aaj-deployment.json` 为 installed。旧版备份：`backups/deploy-20261204-210702-673821`。实现提交 `44e925e`，标签 `v0.6.0-preview.7`；部署不代表实机财物测试通过。试验选项保持默认关闭，用户需在游戏模组设置开启。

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
