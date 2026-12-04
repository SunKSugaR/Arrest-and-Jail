# preview.11：按玩家上下文核对装备属性

## 本轮证据

用户确认 preview.10 已一次归还，本轮没有趁归还期间改装，但仍有两件差异提示。实际加载与回执均为 preview.10。serial=4：entries=64、returned=64、held=0、returnPending=0、phase=0、error=None，protected=29。两把武器 structureWarning=false，原始／箱内／刚归还／最终配件一致；两者 equippedAfterReturn=true。

| 武器 | 收存前 bare ItemLevel | 刚归还 | 装备恢复后 | 配件差异 |
| --- | --- | --- | --- | --- |
| Ajax | 10 | 0 | 0 | 无 |
| Grad | 0 | 0 | 10 | 无 |

其余三项 bare 数值相同。Ajax 转入箱时仍为 10，在归还来源阶段已为 0；Grad 从刚归还 0 到装备回调后 10。这个字段在不同阶段发生变化，不能直接当成永久品质／升级损失。现场备份 `backups/preview10-review/`。本轮没有 gameplay stats 基线，不能从现有日志证明背包实际显示的所有属性完全一致，也不能指定是哪个模组或原生缓存导致。

## 修改与依据

旧校验一律用 GetBareStatValueByType。原版 RPGManager.GetItemQuality／GetItemTierForUpgrades／GetItemPlus 采用 GetStatValueByType；InventoryDataManagerV2 的 ItemLevel 也从这个接口取得。原版仓储界面读取物品前使用 ReinitializePlayerStats(game, playerID) 按玩家上下文刷新数值（本地 `.reference/vanilla.reds`：约 35640、63956、405157 行）。

新事务只在物品仍属于玩家的收存前及已归还、装备回调结束后，按上述原生方式刷新并记录 Quality、ItemLevel、WasItemUpgraded、IsItemPlus、EffectiveTier。使用独立持久化数值对象比较，允许不超过 0.001 的浮点误差；品质、升级、等级变化仍会报警，不简单删除 ItemLevel 检查。相同有效属性时，单独的 bare 差异只保留在诊断。

原始四项 bare 数值及即时／最终配件明细继续保留，新增 originalGameplayStats、returnedGameplayStats、gameplayDifferences、originalInHands、returnedInHands、bareStatsDiffer。没有新增数值强写、Modifier 增删、物品重建或全局 API override。

旧 schema=1/2 账本可归还；缺少新快照的旧条目继续原有比较，不从当前值伪造旧基线、不清掉历史警告。该修复只在新一轮收存时获得完整的新基线。

## 验证与复测

发布流程执行 Lua 回归、12 项临时目录部署测试、REDscript 有／无 Mod Settings 编译及已安装相关依赖隔离编译。没有原生游戏交易系统的离线执行环境；本次编译和回归不等于新的属性读取已经实机验证。

安装后新做一轮测试入狱，睡觉出狱。确认静默归还仍正常；等完成提示后查看武器品质、配件和数值。若仍有提示，新的日志会直接给出 gameplayDifferences 字段与前后五个有效属性，下一步据此定位，不继续用“可能改装了”解释。还需另行覆盖牢内存读档保真、紧急归还和旧档隔离。

2026-12-04 发布检查通过：73 项核心及其他 Lua 回归、12 项部署测试、REDscript 双配置、30 个相关脚本隔离编译。已自动部署并验证 22 个运行文件；新有效属性核对待实测。

## 2026-12-04 实机验收结果

用户确认体验正常。实际加载 preview.11，先加载旧版收存的牢内存档，再加载更早存档，在 preview.11 完整执行测试入狱→睡觉→开门出狱→归还。两次均出现 serial=4，因为读回旧存档会回退存档内序号；不能仅凭 serial 把两轮当成一笔事务。

- **旧版收存／新版归还**：checkpoints 2–8，入档为 held=64、服刑中；牢房约一秒后自行就绪。最终 returned=64、held=0、returnPending=0、phase=0、error=None、warnings=6。证明该存档的容器／账本恢复及归还可完成；旧条目没有新有效属性基线，仍按旧比较规则报警。逐项明细随后被新一轮成功记录覆盖，不能据现有摘要把六项都定性为误报或属性无损。
- **preview.11 完整流程**：checkpoints 12–19，64 条收存，29 条按保护规则留在玩家；睡觉结束、开门出狱后，一次批次返回 64 条，约 0.5 秒后完成装备／最终核对。最终 returned=64、held=0、returnPending=0、phase=0、warnings=0、error=None。64 条都有原始与最终有效属性快照；独立逐项比较五项数值与配件槽／类型／seed／重数，未发现差异。四个有原武器槽记录的条目均 equippedAfterReturn=true。
- **底层读数误报证据**：Grad bare ItemLevel 0→10、originalInHands=false／returnedInHands=true；两侧有效数值均为 quality=0、itemLevel=0、upgraded=0、plus=1、tier=1，配件一致。这一次说明底层读数差异没有对应记录到的有效属性变化；不能推广成所有等级差异都应忽略。
- **错误检查**：当前 AAJ 跟踪无 runtime fault／probe errors／转移超时；当前 CET 会话读取范围内无 error 或 stack traceback。REDscript 实际编译成功，存在其他模组覆盖同一 VehicleComponent 方法的警告，未据此归因 AAJ。custody-error.txt 是旧 serial=2 的 target_parts_mismatch，时间早于本轮，不是本轮失败。
- 出狱约 23 秒后出现一星时 phase 已为 0，不是服刑中通缉回归；没有证据判断触发原因。

本轮证据备份 `backups/preview11-acceptance/`（custody-debug、custody-error、arrest-debug、CET AAJ 会话摘录、REDscript 日志）。确认范围为本存档的正常完整流程与一次跨版容器恢复／全量归还。preview.11 收存后再保存重载的属性保真、紧急释放、异常回滚、极大库存与更多物品类别仍作为后续兼容性覆盖，不把主流程验收扩大成全场景验收。

本轮只复核与更新文档，运行版本仍为 preview.11，无需退出游戏或重新部署。财物主流程本阶段可以收尾，下一大功能按用户意愿换会话开始。
