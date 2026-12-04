> 当前版本 0.5.0 已将床门接入正式牢房并删除独立试验入口；以下保留历史记录，当前行为见 [0.5.0 接入记录](PRISON-NATIVE-0.5.md)。

# 牢房接入技术备忘 — v0.2.0

日期：2026-12-03。

## 本版资产和流程

原创牢房模型已转换为实际的 REDengine 资源，部署包包含 `archive/pc/mod/arrest_and_jail_cell.archive`，共 15 个资源：

- `arrest_jail/cell/cell_static.mesh`：11 个按材质分组的子网格，包含建筑、床、卫生设施和固定设备。
- `arrest_jail/cell/cell_door.mesh`：3 个子网格，顶点以左侧门轴为原点。
- 两个 `.ent`，分别对应静态建筑和牢门。
- 11 张 `.xbm`，来自原创贴图和纯色图。

使用游戏已有的 `engine/materials/metal_base.remt` 模板；基础色、金属度、粗糙度和发光参数已重建。源 Blender 的灯光没有直接导入，而是在静态实体里建立了独立游戏点光源。通用 GLB 仍保留在原模型目录；游戏用 GLB 另外按材质合并、烘焙世界变换并补齐 UV/切线。

每个材质一个独立子网格，避免 WolvenKit 导入器只读取 GLB 第一 primitive 时丢失其他材质。旧模板的碰撞、骨骼相关参数已清空，网格顶点/索引、包围盒和材质槽均由本项目重新生成。

## 原生碰撞和门

本版使用 `entColliderComponent` + `physicsColliderBox` 的游戏原生盒体，不依赖 GLB 碰撞代理被自动识别，也不需要三角网格 PhysX 烘焙。

- 静态实体带 13 个盒体：两块地板、6 段墙、顶板、床、长凳、坐便器和洗手盆。
- 门实体带 1 个盒体，中心相对门轴偏移；开门时视觉与碰撞一起随整个门实体旋转。
- 碰撞组使用 `World Static`，实体模拟模式为 `Kinematic`，方便移动门实体。
- 这是粗粒度实体碰撞，不提供栏杆缝隙的逐根射线碰撞、专用寻路或游戏原生 Door device 动画状态机。

门使用 Codeware 的 `Entity.SetWorldTransform(WorldTransform)` 在同一铰链位置切换关闭角度和 -100° 开启角度，属于瞬时开关；没有播放开门动画。模板使用 `entEntity`，不能传入仅接受 `gameObject` 的 `TeleportationFacility.Teleport`。静态实体点光源照亮室内；仍需实机评估曝光、阴影、玩家胶囊与门扇间隙。

## 场景放置

通过已安装的 Codeware `DynamicEntitySystem` 创建两个实体，而不是先修改 `.streamingsector`。实体 `persistSpawn=false`、`persistState=false`，每次加载根据本模组的数据恢复；始终保持两个实体，使用专属 tags 查找并复用，避免生命周期回调重复生成。

本版没有硬编码监狱世界坐标。用户此前明确指出第一版地点只是随机测试点，因此需要在 CET 面板点击 `Place / move cell model 12 m ahead`，在平坦约 8×8 米的空地放置。原点取玩家前方 12 米并抬高 0.3 米，让自带地板略高于原地面。此位置随后固定，写入模组目录下的 `prison.json`；重新读档自动恢复。移动建筑时，玩家必须先离开它 8 米以外，且没有正在处理的刑期。

实体就绪要求：Codeware 系统 ready/restored、两实体已 spawn/attach，且等待至少 1 秒。15 秒未就绪时停止重试并提示，不清通缉、不收费；可在面板重试。该检查证实实体加载，不代替碰撞、地面和贴图的实机验收。

## 床铺与释放

继续沿用原来的 `arrest_jail_skip` 按键 ID，描述更新为 `Prison interact / legacy skip / retry release`，已有按键绑定可以保留。

1. 对新模型收监时，将床旁、牢门内侧、门外、建筑原点和被捕前位置一起写入当前存档。
2. 服刑中靠近床旁锚点 1.25 米内按交互键：推进到入狱时计算的绝对世界时间，将剩余刑期置零。
3. 自然服满同样推进到该时间，但保持收监状态；玩家需走到牢门内侧交互。
4. 牢门打开，写入 phase=2 的释放意图；玩家走到门外释放锚点 0.9 米内，清除本次刑期。
5. 释放等待超时后保留 phase=2，门保持打开，按交互键可重试，不能再次收费或重复增加时间。

床铺是“床旁距离交互 + 时间跳过”，没有调用原版睡眠 workspot 或添加躺卧动画。释放为实际打开门后走出房间，不再自动传送至旧测试点。紧急释放会回到本次被捕前的位置，不推进时间，并可打断卡住的转移。

## 兼容旧存档

继续使用 `arrest_jail_v1_*` 命名前缀，新增 `prisonMode`、`roomOrigin_*`、`bed_*`、`gate_*`、`returnPoint_*` facts。`prisonMode=0` 或不存在时执行第一版的自然到期/按键传送释放流程，避免把旧刑期改造成缺少锚点的新刑期。

旧的 `locations.json` 保留为手动测试模式。只有放置了新模型，新逮捕才使用新牢房；不会将旧坐标当作模型部署位置。正常存档里的房间原点快照优先于安装目录的全局位置，避免更新全局配置后把正在服刑的角色留在另一地点。

## 构建和验证

本机工具放在 `.tools/`，不随模组发布：WolvenKit CLI 9.1.1、便携 .NET 10 运行时和本机游戏提供的 Oodle DLL。JSON 模板从本机合法游戏文件提取到 `.reference/`；发布包不包含原模板、工具或原始游戏 DLL。

```powershell
& 'D:\SteamLibrary\steamapps\common\Blender\blender.exe' --background --factory-startup --python tools/export_cell_game.py
python tools/build_cell_game.py
python tools/validate_cell_game.py
python tools/test.py
python tools/build.py
python tools/package_vortex.py
```

本机使用 Vortex，生成安装包后通过 Vortex 安装/部署，不直接覆盖游戏目录。直接部署已造成 AAJ 0.1.0 暂存硬链接被改写，目前已按用户授权恢复，详见 `VORTEX-RECOVERY.md`。`tools/deploy.py` 已增加 Vortex 检测并拒绝直接部署；原备份仍保留在 `backups/`。

已验证的范围：LuaJIT 语法、35 项核心行为测试、适配层合同、锚点旋转、实体复用/超时/开关门逻辑；CR2W 的真实反序列化回读、材质槽、网格缓冲、13+1 碰撞、archive 15 项资源完整解包并逐字节比对。实机启动和玩法验收结果另见 `ACCEPTANCE.md`，离线测试不等于实机通过。

## v0.2.1 API 修复记录

用户首次放置后，CET 的 `scripting.log` 在 2026-12-03 14:05:17 记录：`modules/prison.lua:113: Function 'Teleport' parameter 1 must be handle:gameObject.`。两个牢房实体的根类型均为 `entEntity`，调用传送设施转门时触发参数类型拒绝。

修复仅调整 Lua：构造 `WorldTransform`，设置铰链世界位置与旋转四元数，再调用 Codeware 提供的 `Entity.SetWorldTransform`。无需更改网格、碰撞、archive、存档或原有 `prison.json`。已核对 Codeware 的公开 `scripts/Entity/Entity.reds` 中该方法签名；本机安装日志显示 Codeware 1.21.6。

回归测试的传送替身现在拒绝普通实体，并验证 `WorldTransform` 参数、实际报告坐标的门轴位置、开关角度、变换失败后不误记状态及重试。离线检查通过后重新打包部署；此记录不表示已经在游戏内确认修复后的门与碰撞运动。
