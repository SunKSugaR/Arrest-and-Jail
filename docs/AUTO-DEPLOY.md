# 构建后自动部署

2026-12-04 用户授权：preview.4 本次已手动通过 Vortex 替换；从下一次玩法更新开始，构建完成后由脚本直接部署，检测到游戏开启则等待退出后自动继续。本次仅实现和演练工具，不部署当前版本。

## 第一次切换

在 Vortex 移除 **AAJ**，并执行一次“部署模组”，让它移除 AAJ 的部署记录与硬链接。其他模组继续由 Vortex 管理。以后 AAJ 使用此项目脚本管理，不再在 Vortex 中同时启用另一份 AAJ。

脚本检查的是 AAJ 的部署记录，不会因为游戏存在其他 Vortex 模组就拒绝安装；如果仍发现 AAJ 记录或任何待写文件具有硬链接，就在写入前停止。不会自动修改 Vortex 数据库、暂存目录或部署清单。

## 默认命令

在项目根目录运行（后续由 Codex 执行）：

```powershell
python tools/build_and_deploy.py
```

依次运行部署工具测试、Lua 测试、REDscript 双编译、相关已安装脚本共同编译、资源哈希验证与打包，然后部署本次构建的明确版本包。任一步失败都不继续安装。代码选择的版本在 `tools/release.py`；不会根据文件时间猜测“最新包”。原有资源构建仍按需运行，资源验证不通过时不会沿用无效资源。

如果 `Cyberpunk2077.exe` 正在运行，输出 `WAITING`，每 2 秒检查一次，退出游戏后自动重新检查并继续。不会结束游戏进程。保持命令进程运行即可，无需另点“继续”；按 Ctrl+C 可取消。构建期间游戏可以保持打开，最终看到 `DEPLOYED` 后再启动游戏测试。无需常驻监控程序或定时任务。

默认目标为 `D:/SteamLibrary/steamapps/common/Cyberpunk 2077`，可通过 `--game` 指定其他安装目录。

只构建、不写游戏也不等待：

```powershell
python tools/build_and_deploy.py --dry-run
```

只检查现有安装包的部署条件、不构建：

```powershell
python tools/deploy.py --dry-run
```

已构建好时单独部署：

```powershell
python tools/deploy.py
```

## 文件保护和回执

- 只接受 AAJ Lua、REDscript 与三个指定 archive/ArchiveXL 文件；拒绝越界路径、重复文件名和不完整包。
- `settings.json`、`prison.json`、`locations.json`、诊断、键位和游戏存档不在包中，不会写入或删除。
- `config.lua` 是源码默认值，需要随版本更新；若检测到本地手改就停止，先合并到工作区。Mod Settings 保存的选项不会被默认值覆盖。
- 替换前备份所有受影响的原文件及旧回执到 `backups/deploy-时间/`，使用临时文件加原子替换；普通写入失败或取消会尝试恢复原文件。突然断电／强制终止无法保证自动回滚，可根据备份中的 `deployment.json` 恢复。
- 只清理上一次脚本回执明确记录、且本地未改动的退役文件；不扫描删除陌生文件或用户数据。
- 安装后逐文件比较包内容，写入游戏根目录 `.aaj-deployment.json`，记录包哈希、文件哈希和备份位置。
- `.aaj-deployment.lock` 防止两个部署任务同时写入。异常强制退出留下锁时，需确认没有部署进程后再清理锁，不自动抢锁。
- 部署前和每个文件写入前重新检查游戏进程；若中途启动会停止并回滚。这是轮询检查，不能阻止用户在两次检查之间启动游戏，因此应等 `DEPLOYED` 后再启动。

`tools/build.py`、`tools/package_vortex.py` 保留为仅打包命令；日常开发默认使用组合入口。Vortex 包仍可作为人工安装／分发产物，但同一安装目录内不要让两种方式同时管理 AAJ。

## 验证

部署测试使用临时假游戏目录，覆盖等待后继续、Vortex 所有权、真实 NTFS 硬链接、用户数据保留、旧文件清理及备份、手改拒绝、写入失败和游戏中途启动时回滚、并发锁、路径拒绝、dry-run 无写入、进程检测失败与构建失败阻断部署。真实游戏仅执行 dry-run；实装将在下一次更新且 Vortex 移除 AAJ 后进行。
