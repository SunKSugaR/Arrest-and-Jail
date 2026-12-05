# 手铐资源与动作验证（2026-12-05）

## 实机结论

### 0.9.0 用户验收失败（2026-12-05）

用户实测发现手铐离开手腕、固定高度限制腕部活动、手臂反曲。用户明确选择背铐，优先保证自然肩肘姿态。以下早期单帧探针仅证明接口可调用，**不构成佩戴或动作验收通过**；`cuffVisual=active` 也只表示创建／挂载／请求成功。

根节点挂载整副刚性手铐、两个固定位置目标及完整朝向锁定的方案需替换，不能继续通过调整固定高度补偿。修复需独立验证骨骼挂点、肩肘动作、腕部活动，以及持续行走、身体／视角转动、蹲伏、睡觉恢复和释放清理。

基于已安装 0.8.1，用 CET 临时请求验证原版道具与玩家 IK。当前角色为女 V，安装了沉浸式第一／第三人称模组。未改装备、物品、任务事实或刑期。开始探针时玩家曾位于路面并被车辆碰到，随后移到相邻安全人行道；不要把现场影响误认为约束免伤。结束时删除临时实体成功，两个 IK 请求已撤销，已关闭 CET 并恢复第一人称。

- `IKTargetAddEvent` 使用 `ikLeftArm` / `ikRightArm`，位置和朝向权重均为 1，priority=-100，transitionIn/Out=0.3。单独限制位置不足以得到稳定背手姿势。
- 位置目标为玩家局部坐标：左 (-0.08,-0.30,1.05)，右 (0.08,-0.30,1.05)。朝向为相对玩家 Roll 左 +90°、右 -90°，Pitch/Yaw 为 0。双手在背后，手指朝下。
- 玩家动画图目标点并非手腕骨骼原点。上述参数实测 ItemAttachmentSlots 手腕局部坐标：左 (-0.064752,-0.279983,1.140007)，右 (0.095278,-0.274992,1.140007)。与图内约 9 cm 偏移对应。
- 原版 `base\items\light_crowd_items\handcuffs_a_closed.ent` 可动态创建，包含 `Mesh4142`。原版 mesh 包围盒约 X ±0.125、Y ±0.040、Z ±0.0062 m。模型在玩家局部 (0.015255,-0.2775,1.14)，默认朝向时，两铐环对齐手腕；当前长袖遮住部分铐环。
- 第三人称静止姿势及回到第一人称无视角阻挡已观察。只做了短按移动输入，**不视为持续走动、转身、蹲伏、男 V 或其他体型验证**。

## 挂载注意事项

测试 `MountingRequest` 的 fx_right_hand 槽返回成功，但实体实际跟随玩家根部，并非手腕。挂载后保留原生成位置会让玩家世界坐标叠加两次。确认挂载后 `SetWorldTransform(identity)` 将其归零到父级根部，再设置 mesh 局部偏移。

正式代码改用原生 OccupantSlots 的 `holdHands`（骨骼 Root），先检查槽位空闲，绝不卸掉外部对象；**这一槽位及正式异步生命周期仍需部署后验证**。挂载的是临时非持久实体，无装备槽或库存项目。失败会撤销自己的姿势和实体，5 秒后重试，诊断显示具体原因。

不要复用失败方案：已附着玩家上直接 `AddComponent(MeshComponent)` 没有真正附着；不能将返回对象存在当成成功。NPC q003 的 cuffed-back workspot 是固定场景动作，不是玩家可移动的上身动画。

## 可复现 API

创建 `IKTargetRequest`，设以上权重和优先级；`IKTargetAddEvent.targetPositionProvider = IPositionProvider.CreateEntityPositionProvider(player, offset)`；`SetEntityOrientationTarget(player, n"None", EulerAngles.ToQuat(rotation))` 后 `player.QueueEvent(event)`。保留每个 event，清理仅调用 `IKTargetRemoveEvent.QueueRemoveIkTargetRemoveEvent(player, event)`，不可覆盖旧引用。

CET 读取手腕：`local ok,t=slot:GetSlotTransform(CName.new('LeftHand'))`；世界位置用 `WorldPosition.ToVector4(WorldTransform.GetWorldPosition(t))`，再 `WorldTransform.TransformInvPoint(player:GetWorldTransform(),position)`。`WorldTransform.GetPosition` 不存在，CET 不需要传出参。

资源提取与动画图 JSON 在忽略目录 `.reference/restraints/`。原版闭铐和 q302 道具具有不同结构；q302 / a / b 自带道具骨架，不能当成玩家可穿戴服装直接装备。
