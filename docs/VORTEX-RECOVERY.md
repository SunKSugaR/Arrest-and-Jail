# Vortex 部署恢复记录 — 2026-12-03

后续流程变更（2026-12-04）：用户授权从下一次更新开始自动直接部署 AAJ，前提是先从 Vortex 移除 AAJ 并部署移除操作。新脚本只阻止 AAJ 的 Vortex 管理记录和硬链接，允许其他 Vortex 模组共存。历史恢复结论保留，详见 [新部署流程](AUTO-DEPLOY.md)。

## 查实的影响

直接部署 v0.2.0 / v0.2.1 时，游戏内 AAJ 的 `init.lua`、`modules/core.lua`、`modules/game.lua` 是 Vortex 暂存文件的 NTFS 硬链接。写入游戏目标同时修改了 `D:/Vortex Mods/cyberpunk2077/Arrest-and-Jail-0.1.0/` 中的同一文件，导致 Vortex 显示 0.1.0 而实际执行新版代码。

手动新增的 `modules/layout.lua`、`modules/prison.lua` 和 `archive/pc/mod/arrest_and_jail_cell.archive` 没有记录在 Vortex 部署清单中，Vortex 管理旧版时不一定会清理这些残留。`prison.json` 与 `.bak` 是新版在测试时生成的位置配置。

没有证据证明衣服穿模由 AAJ 引起，也没有据此排除间接影响。需要用同一存档、衣物和视角做恢复前后的对照，不能仅凭资源命名空间认定因果。

## 已完成恢复

用户同意后，确认游戏与 Vortex 均已退出，执行受内容校验保护的恢复：

1. 原始数据取自 Vortex 下载目录内的 `Arrest-and-Jail-0.1.0.zip`，与第一次直接部署前的备份逐项比较一致。
2. 将三个被改写的 Lua 文件写回原始字节，保留其与 Vortex 暂存目录的硬链接，文件修改时间与现有部署清单对齐。
3. 将上述两个新增 Lua、新 archive 和两个 `prison.json` 文件移出游戏目录，保留在项目备份中。
4. 校验 `config.lua` 和旧 `locations.json` 内容未变；Vortex 部署清单内容完全未变，没有编辑 Vortex 数据库、游戏存档或其他模组。

完整备份与操作清单：`backups/vortex-recovery-20261203-143352/`，内含 `recovery-report.json`、恢复前游戏模组、Vortex 暂存目录副本和移出的新增文件。

`tools/recover_vortex_aaj.py` 默认只显示方案；`--apply` 才执行。脚本会拒绝未知文件修改，并检查游戏与 Vortex 已退出。

## 后续安装方式

先使用恢复后的 0.1.0 验证穿模现象，不立即安装新版，以便比较。

需要继续测试新版时，使用 `dist/Arrest-and-Jail-0.2.1-Vortex.zip`：在 Vortex 中从文件安装，确保同一配置档中只有一个 AAJ 版本启用，然后通过 Vortex 部署。此包只含运行时 `bin` 和 `archive` 文件，不含本机位置配置、文档或开发工具。已退出/仍在牢房内的存档在停用模型后可能停留在原位置，测试时优先选择收监前存档。

检测到游戏根目录存在 `vortex.deployment.json` 时，`tools/deploy.py` 现在会拒绝直接部署。`tools/package_vortex.py` 用于制作 Vortex 安装包，不写入游戏或 Vortex 暂存目录。
