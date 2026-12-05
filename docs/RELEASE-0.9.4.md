# 0.9.4 手铐与钥匙注册修复

用户在 0.9.3 实机遇到 `Cannot set cuff item displayName`，导致物品资源未就绪，无法领取和佩戴。此前 Lua 测试只检查写入目标，未模拟 TweakDB 的字段类型，漏掉了这个错误。

`displayName` 和 `localizedDescription` 的真实类型是 `gamedataLocKeyWrapper`，不能直接写入普通字符串。本版四个文本字段改用 CET `LocKey`，为手铐与钥匙分别提供名称和描述；对应中英文文本编译为 CR2W 本地化资源，通过 ArchiveXL 加载。同时修正大小写敏感的 `OnEquip` 与 `OnAttach`，此前错误写成 `onEquip`／`onAttach`。

新增 `tools/validate_handcuff_records.py`，读取本机游戏 `tweakdb.bin` 的字段类型表，以类型检查替身执行实际注册 Lua，验证所有 24 个字段名称、值类型和记录引用，覆盖首次注册及已有部分记录时重试。负向用例必须拒绝旧版字符串和两个错误大小写字段。完整发布流程在资源构建前运行该检查，打包也检查其源码哈希；它仍不等于 CET 内的实际执行。

本地化资源执行序列化往返与打包提取比对，检查全部 Lua LocKey 均有对应文本和 ArchiveXL 路径。领取、手动佩戴、可重复使用钥匙、应急取下及存档规则保持 0.9.3 的流程。部署后仍需确认游戏内资源注册和实际佩戴结果。

2026-12-05 16:34：完整发布流程通过并自动安装，31 个运行文件与包及源码核验一致。备份 `backups/deploy-20261205-163449-472290`，日志 `build/handcuffs/build-deploy-0.9.4.log`。待重启确认 CET 注册与领取行为。
