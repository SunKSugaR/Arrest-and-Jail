# Holding Cell 01 — 单人拘留室模型

这是为 Arrest and Jail 原创制作的三维拘留室原型，使用 Blender 5.3.0 建模。**交付的是 Blender / GLB 交换资产，尚未转换或部署为游戏内资源。**

更新：此目录保留原创模型交换资产；v0.2 的游戏资源已单独转换和打包，接入说明见项目 `docs/CELL-INTEGRATION.md`。下文的“下一步进入游戏”是最初模型交接时的记录。

![剖切预览](previews/overview.png)

## 设计

- 室内净尺寸约 **6 × 5 × 3.1 米**，入口朝 Blender 局部坐标 -Y。
- 混凝土外壳、灰绿色下墙板、防滑地面和独立顶板。
- 独立金属牢门，上半部竖栏，下半部封板；铰链轴已单独命名，方便接入开门逻辑。
- 单人床、床垫、枕头、折叠毯，独立床模块。
- 不锈钢坐便器、洗手盆、墙面搁板、长凳、通风口、呼叫按钮、管线和照明。
- 约 2.5 万三角面量级；精确数量见 `manifest.json` 和 `validation.json`。这是首版建模预算，尚无 LOD。

外观为干净但有轻微旧化的 NCPD 临时拘留室，可在后续调整为更狭小或更破旧的风格。未使用提取的游戏模型、贴图或网上模型；标牌文字是自行制作的几何体，贴图由脚本生成。

## 文件

| 文件 | 用途 |
|---|---|
| `source/holding_cell.blend` | 完整可编辑源文件，含顶板、全部墙面、闭合牢门、相机和灯光 |
| `exports/holding_cell_visual.glb` | 完整可见模型、嵌入贴图、门轴层级和四个交互锚点 |
| `exports/holding_cell_shell.glb` | 外壳、固定设备、细节和锚点；不含牢门、床和卫生模块 |
| `exports/holding_cell_door.glb` | 独立牢门及铰链轴 |
| `exports/holding_cell_bed.glb` | 独立床模块 |
| `exports/holding_cell_sanitary.glb` | 独立卫生设施 |
| `exports/holding_cell_collision_proxies.glb` | 低复杂度盒体代理，不是已烘焙的游戏碰撞 |
| `textures/*.png` | 原创混凝土、地面和床垫底色贴图，512×512 |
| `previews/*.png` | 剖切、室内、俯视和外部渲染预览 |
| `manifest.json` | 单位、尺寸、锚点、门轴、几何预算和碰撞代理参数 |
| `validation.json` | 对导出 GLB 运行的检查结果 |

剖切图为了展示内部隐藏了顶板和部分墙面；它们仍然存在于 `.blend` 与 GLB 文件中。预览灯光只是 Blender 灯光，GLB 没有导出运行时灯光。

## 交互锚点

原点在室内地面的中心，Blender 中使用 Z 向上、米制。这里的坐标是**模型局部坐标，不能直接填入 CET 世界传送坐标**。

| 锚点 | Blender 局部坐标（米） | 后续用途 |
|---|---|---|
| `ANCHOR_cell_spawn` | (0, 0.10, 0.04) | 收监落点，离开地面 4 厘米 |
| `ANCHOR_bed_interact` | (-1.30, 0.88, 0.04) | 床旁站立交互，跳过剩余刑期 |
| `ANCHOR_gate_inside` | (0, -1.72, 0.04) | 刑满后在门内办理释放 |
| `ANCHOR_release_outside` | (0, -3.85, 0.04) | 门外走廊释放落点 |

glTF 导出使用 Y 向上，坐标映射是 Blender `(x,y,z)` → glTF `(x,z,-y)`。部署后还需将实体旋转和平移应用到锚点，生成游戏世界坐标。门轴是 `DOOR_HINGE`，Blender 局部位置 `(-0.68,-2.67,0)`，开门参考角度绕 Z 轴 -100°；此角度只是制作元数据，没有附带游戏控制器或动画。

## 碰撞和可行走区域

碰撞代理包括地板、走廊、墙面、顶板、床、长凳和卫生设施。牢门有独立动态代理 `COL_Door_Moving`，不能烘焙进永远封住入口的静态外壳碰撞中。未来开门时，门碰撞必须跟随门移动或由控制器切换。

这些盒体仅表达碰撞意图。GLB 本身不让 REDengine 自动生成正确碰撞，仍需适配游戏资源模板并烘焙 PhysX 碰撞，验证玩家、摄像机和门扇的运动空间。锚点检查仅保证点没有落在代理内部，不等于已测过玩家胶囊体或寻路。

## 重建

在项目根目录执行：

```powershell
& 'D:\SteamLibrary\steamapps\common\Blender\blender.exe' --background --factory-startup --python tools/build_cell.py
python tools/validate_cell.py
python tools/package_cell.py
```

只重建模型、不渲染预览：在 Blender 命令末尾追加 `-- --no-render`。脚本会重新生成 `.blend`、GLB、贴图和清单。Blender 自带 Python/NumPy，无需额外 pip 依赖。

## 下一步进入游戏

1. 使用适配版本的 WolvenKit 与 Cyberpunk Blender IO Suite，准备适当的环境静态网格和材质模板。
2. 将静态外壳按游戏需求合并/分组，转换 `.mesh`；把当前通用 PBR 材质重建为可用的 REDengine 材质和贴图。
3. 为静态建筑和独立门分别建立游戏碰撞，完成实体组件和门控制器。
4. 在明确的测试场景里放置实体，设置流送范围和光源。不要使用之前随手标定的地点作为正式安装位置。
5. 实测地面、门洞、开门、床旁交互、保存/读档和释放锚点，再接入 CET 的刑期流程。

参考：[WolvenKit](https://github.com/WolvenKit/WolvenKit)、[Cyberpunk Blender IO Suite](https://github.com/WolvenKit/Cyberpunk-Blender-add-on)。本次没有将模型直接安装进游戏，也没有覆盖第一版可玩的 Lua 模组。
