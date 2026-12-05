# 0.6.0-preview.15：修复收押范围字段错误

2026-12-05 用户反馈两个服刑限制开关均已开启，但仍能挥拳；警方追捕暂停未测定。本机 Mod Settings user.ini 确认 prisonCombatRestriction=true、prisonPoliceSuppression=true，实际 REDscript 编译成功。preview.14 的 arrest-debug.json 在多个 phase=1 收监记录中始终为 scope=false、combat=false、effectCount=0、policeLockOwned=false，无 runtime fault。证据备份于 `backups/preview14-restrictions-failure/`。

根因：Lua 的 state.jail 写入存档时使用 `arrest_jail_v1_cell_valid/x/y/z`，而新增的 REDscript 范围检查误读 `arrest_jail_v1_jail_valid/x/y/z`。不存在的有效标记为 0，导致 Pulse 每次直接 Reset，两项功能均没有进入生效流程。本轮不能据此判断 NoCombat 效果本身是否拦住拳击，因为效果根本未施加。

## 修复

- REDscript 改读现有 cell_* 字段，保持存档格式，无需迁移、重新入狱或重设牢房。
- 范围检查保留具体原因：缺少牢房坐标、已释放、范围外、不可用玩家、超时等；保留上次 Pulse／独立回调的原因，避免清理后只剩 scope=false。
- 日志增加 configuredCombat、configuredPolice、recordsReady，以及警方系统 enabled／chasing。错误提示不再隐藏原生诊断。
- 新回归从实际 REDscript 源码提取读取的事实名，与真正执行 Adapter.writeState 后产生的事实集合核对。旧代码可稳定复现 `Native restriction reads an unwritten save fact: arrest_jail_v1_jail_valid`；修正后通过。该回归验证跨语言存档字段契约，不模拟原生状态效果或引擎 ABI。

## 复测与边界

保留已有开启状态。重新启动后可直接读牢内存档，确认挥拳、拔枪、投掷受限，睡觉／原版开门可用；出狱后能力恢复。正常启用的日志预期为 lastScope=eligible、scope=true、combat=true、effectsReady=true、effectCount=4；警方暂停预期为 policeLockOwned=true、policeSystemEnabled=false。警方行为仍需实测，不能仅靠来源锁声称已验证。

本版修复已由日志与字段契约定位的启用失败，不额外替换拳击状态机，也不变更财物流程。75 项核心及其他 Lua 回归、REDscript 双配置／相关脚本隔离编译与部署校验通过后发布；效果是否足以阻止所有拳击和义体动作仍待实机复测。

2026-12-05 发布结果：75 项核心和其他 Lua 回归、12 项临时目录部署测试、REDscript 双配置及 30 个相关脚本隔离编译通过。脚本等待游戏正常退出后自动安装，24 个运行文件哈希核对通过；备份 `backups/deploy-20261205-085657-642708`。现在可启动游戏复测，未把部署成功视为实际禁战／追捕行为已验证。

## 实机反馈

2026-12-05 用户在 preview.15 部署后反馈“好了，这次可以了”。结合前一条“仍能挥拳”的故障反馈，本轮记录为服刑禁战／挥拳问题复测通过；没有逐项确认警方追捕暂停、全部义体、出狱恢复或异常路径，不扩大验收范围。此次仅更新文档，运行版本保持 preview.15，无需重新构建部署。
