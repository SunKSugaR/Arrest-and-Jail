# Git 版本管理

本地仓库从当前 0.6.0-preview.3 源码建立首个提交，默认分支为 main，基线标签为 v0.6.0-preview.3。该版本仍待游戏内复测；标签不表示实机验收通过。先前版本的安装包和备份继续保留在本机，尚无对应 Git 历史。

跟踪源码、测试、构建脚本、文档、原创模型与贴图、模型交付预览和兼容资源。忽略 .tools、.reference、build、dist、backups、本地位置/设置和运行诊断文件。Git 提交不包含本机游戏依赖或安装包；完整构建仍需现有本地工具和参考资源。

.gitattributes 保留原始文件字节，避免 Git 的自动换行转换破坏构建哈希。后续修改源码后仍需重新执行相应验证。

常用操作：

```powershell
git status
git diff
git log --oneline --decorate
git switch -c fix/knockdown-arrest
git add <本次修改的文件>
git commit -m "Fix knockdown arrest detection"
```

每个独立修复提交一次；通过本阶段检查并生成安装包后再创建版本标签。切换旧版本前先提交当前修改。用户已授权从下一次更新开始使用 `python tools/build_and_deploy.py` 自动构建和部署，游戏开启时等待退出；首次使用前需在 Vortex 移除 AAJ 并部署。Git 切换源码本身不会替换游戏文件。详见 [自动部署说明](AUTO-DEPLOY.md)。

当前仅配置本地仓库，没有远程地址。
