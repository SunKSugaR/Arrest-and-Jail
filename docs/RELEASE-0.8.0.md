# 0.8.0：固定监狱场景与墙体碰撞通道

用户授权开始固定场景迁移，并指定由开发侧围绕圣多明戈原版监狱选址。新收押使用 Arroyo 原版监狱外侧停车区边缘的两处固定房体，普通位置 (-568, -659, 7.6)、重刑位置 (-562.71, -651.72, 7.6)，朝向均为 54°。这是首轮固定场景部署，场地外观、通行及警方行为仍需实机验收。

## 本轮调查结论

0.7.0 实测中警察仍穿墙，现场有 88 份重刑就绪快照显示 60 个导航障碍。句柄登记不是 NPC 避让验收，原先的验证范围不足。

从本机原版 `engine/physics/collision_groups.json`、`collision_presets.json` 回读发现：NPC 确实有 `NPC Collision` 碰撞预设；旧房体的 `World Static` 预设包含 AI 物理碰撞关系，CollisionType 也含 NPCBlocker，但其 QueryDetect 缺少 NPCBlocker。原版 `Simple Environment Collision` 的 QueryDetect 明确包含 NPCBlocker／PlayerBlocker。实体里有碰撞盒、能挡住玩家，不能证明 NPC 使用的查询能检测到墙。

本轮固定房体采用 `Simple Environment Collision` 承担角色／车辆碰撞，另用 `Complex Environment Collision` 承担射击／视线查询。两者直接使用原版预设，不覆盖全局碰撞配置。该差异是明确的配置缺口；它是否解释用户观察的全部穿墙，仍需新场景实测，不能排除生成、动画位移或其他模组因素。旧位置的兼容实体保留，仅用于完成旧刑期。

## 世界资源

房体视觉改为 worldStaticMeshNode；墙、地板、家具使用 worldCollisionNode；每处有一个带灯光的 worldEntityNode 定位锚点，无重复实体墙体碰撞。`.streamingblock`／`.streamingsector` 通过现有 ArchiveXL 配置追加，普通和重刑房体同时保留，资源仍打入 AAJ cell archive。没有替换原版监狱建筑或导航网格。

已安装游戏原版区块为 version=68，使用 WolvenKit Console 10.0.0-beta.1 处理世界区块；既有实体和网格工具仍沿用 9.1.1。两处小型房体采用 AlwaysLoaded 和较大的节点距离。发布后实测证明：这不能保证跨城物理查询可用；世界节点坐标可查询，但远处物理区域没有命中。0.8.1 改为抵达监狱外后再确认碰撞，详见对应修复说明。

本阶段床和门仍由现有 Codeware 生命周期管理，当前设施只激活一套，保持原生睡眠唯一锚点；房体不再由 CET 创建／删除。这是固定建筑迁移，不宣称已完成所有设备的原生世界持久化或独立烘焙导航。切换前仍需离开当前设备所在牢房 8 米，旧设备销毁后再生成新设备，避免两个睡眠锚点竞争。

## 选址与局部原版调整

原版监狱定位来自 `amb_int_night_city_prison` 区域及 `Mq062_Prison_Update_Trigger_Check`，而非猜测地图坐标。调查提取了周边 23 个原版细节区块，检查附近实体、碰撞盒与停车点；新房体上部体积与已提取盒碰撞的包围盒无重叠。该检查不等于全部三角网格、地形和其他模组的场地验收。

仅禁用新建筑占用范围附近的 7 个原版停车生成节点，避免在牢房内生成车辆。ArchiveXL 补丁限定原区块、实例索引、节点类型和期望总数 1157；证据见 `resources/fixed-world/site-parking.json`。补丁校验不通过时应检查 ArchiveXL 日志，不绕过节点数量检查。既有车辆持久状态和其他世界模组叠加仍需实机检查。

## 收押检查与兼容

新世界锚点必须存在并附着。每两秒用静态物理查询分别探测五段墙的 `NPCBlocker` 与 `PlayerBlocker` 通道，命中须在预期墙面附近；两项均达到 5 才通过建筑就绪条件。原生床门就绪、锁门、到达和财物流程继续按原回执验证。诊断新增 `fixedWorld`、`wallNPC`、`wallPlayer`；物理探测能证明相应查询通道看得到墙，仍不等同于所有 NPC 移动模式都已验收。

旧 `prison.json` 的普通／重刑位置不覆盖、不删除。旧在押或受理快照继续使用原位置，释放后保留脚下建筑，玩家离开至少 8 米才切换到固定设施。新收押使用固定坐标，财物账本、存档、配置、按键不改。取消前方放置按钮；仍可选择设施、参观、免费入狱和返回参观前位置。

## 实机复测

1. 正常退出游戏，完成自动部署后重启。进入 CET → AAJ → 牢房与维护，选择普通牢房并参观；首次无需放置。
2. 检查监狱外侧场地、地板、床门、开门走出和财物归还。留意是否有原版车辆、路面或其他建筑重叠。
3. 离开当前房间至少 8 米后切换重刑禁闭室，复测免费入狱、睡眠、存读档与释放。
4. 重点观察警察接近侧墙／后墙时是否被挡住、能否沿门洞通行；如果仍穿墙，结合发生时的 wallNPC／wallPlayer 和警员移动轨迹区分物理阻挡、寻路与生成问题。

## 构建与证据

本轮前工作区快照：`backups/0.7.0-before-fixed-world/`。0.7.0 穿墙现场：`backups/0.7.0-severe-police-clipping/`。原版调查资源仅留在 `.reference/fixed-world/`，不随运行包分发。

完整资源构建：`python tools/build_cell_game.py`；只改固定场景布局可用 `python tools/build_prison_world.py`，随后必须重新运行 `tools/validate_cell_game.py` 与 `tools/validate_prison_world.py`。最终使用 `python tools/build_and_deploy.py` 验证、打包、等待游戏退出并自动部署。

完整发布检查已通过：世界资源回读与打包比对、Lua 回归、12 项部署测试、6 项几何检查、睡眠空间采样、REDscript 双配置及 30 个相关脚本隔离编译。0.8.0 已于 2026-12-05 自动部署，27 个运行文件核验通过，备份 `backups/deploy-20261205-110331-082635`。随后实测发现永久未初始化：节点实体查询为空，且远处物理区域未加载。普通牢房近距离五段墙的玩家／NPC 查询均命中；初始化修复见 0.8.1，警方移动行为仍未验收。
