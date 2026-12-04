# Turn Cuff Socks 第一人称渲染实验补丁

日期：2026-12-03。状态：构建与资源回读通过，游戏内效果待确认。

## 对照事实

- 所有武器都会触发，收武器立即恢复。
- 第三人称主体及汉化补丁已通过 Vortex 停用，CET 日志确认不加载，问题仍存在。
- 脱下 Turn Cuff Socks - Heart 后，持武器时小腿与脚踝完整；穿上该袜子则出现悬空袜筒。
- 胸部在脱袜后仍随持武器状态变化，暂作为独立现象，不对身体补丁下结论。

## 实验假设与修改

袜子组件使用 `renderingPlaneAnimationParam=renderPlane`。持武器可能通过该参数改变袜子的渲染投影，导致它与腿的位置不一致。此处是待验证假设，不代表已证明根因。

补丁将女性袜子子实体 `busyvampire/turn_cuff_socks/socks_core/xl/bv_socks_sub.ent` 中的 `renderingPlaneAnimationParam` 改为 `None`。编译运行时副本和编辑组件副本各修改一次，回读前后完整 Data 比较仅这两个字符串发生变化。网格、纹理、骨骼与体型选择保持原值。

女性款所有颜色和花色共用这个子实体，因此作用范围包含 Heart 和其他女性花色；不修改男性子实体。必须保留原版 Turn Cuff Socks，它提供补丁引用的模型和贴图。

## 安装和测试

1. 退出游戏，在 Vortex 中“从文件安装” `dist/Turn-Cuff-Socks-FPP-Experiment-0.1-Vortex.zip`。这是独立补丁，与 AAJ 模组升级无关。
2. 保留原版 Turn Cuff Socks 启用，同时启用本实验补丁并通过 Vortex 部署。补丁 archive 使用独立文件名 `000_aaj_turn_cuff_socks_fpp_test.archive`，内部覆盖上述一个资源；Vortex 物理文件冲突列表可能不显示资源级覆盖。
3. 重启游戏，在同一地点穿 Heart，测试站立和蹲下时的持武器/收武器，并看第三人称是否仍正常。
4. 如果没有改善，或出现袜子不可见、遮挡关系异常等情况，在 Vortex 停用本补丁、部署并重启即可回退；不要继续叠加其他隐藏补丁来掩盖问题。

本次未自动安装或启用补丁，也没有改写游戏、Vortex 暂存目录、配置、存档或原模组包。只在项目目录创建测试产物。

## 可复现验证

运行 `python tools/build_sock_fpp_test.py` 可从本地已提取的原袜子资源重建。WolvenKit CLI 将修改后的 JSON 转换为 CR2W，重新序列化后对完整 Data 进行差异检查；打包结果仅包含一个资源，解包后与源 CR2W 字节一致。

验证报告：`build/turn-cuff-fpp-test/validation.json`。补丁为基于本机已安装原模组制作的本地兼容性实验，没有发布到外部服务。
