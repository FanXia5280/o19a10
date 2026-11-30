# 交付与验证记录

复核时间（UTC）：2026-11-30T08:13:02+00:00。工作区：`D:\IOS`。

## 当前公开版本：1.0.1（11）

[公开 Release](https://github.com/FanXia5280/o19a10/releases/tag/v1.0.1)、[完整发布 CI #11](https://github.com/FanXia5280/o19a10/actions/runs/46377440632)、[可机读复核记录](<release-verification.json>)。实际构建源码提交：`d5505810ae0fb703d16f98dac1182d06b5c41873`。手机使用的 [latest 更新清单](https://github.com/FanXia5280/o19a10/releases/latest/download/update.json) 已独立获取，版本与具体发布附件一致。

本轮功能：

- 每本 2–6 名成员，每笔 1–6 位承担者；“一人承担”允许付款人与承担者不同。我替小林付 100 元，记为小林应还我 100 元；自己付款自己承担不产生债务。
- “多人 AA”继续按整数分精确分摊，零头按账本成员顺序分配；旧 schema 账本、转账历史和备份可继续使用。
- 每笔建议有“分享图片”，也可分享全部结算。生成完整 PNG，展示账本、方向、金额和日期；图片自然增高，无尺寸文字。分享和取消不会记为已付款。
- [真实测试预览](<update-preview.png>)、[8 张原图及来源](<screenshots/README.md>)、[手机更新与签名指南](<INSTALL.md>) 已同步。

## 已完成的实际验证

| 检查 | 结果 |
|---|---|
| Windows 源码检查 | 23 个 Swift 文件 grammar 解析通过，2 个 YAML 与工程路径通过；不替代 Swift 编译 |
| Python 发布工具测试 | 本机 14 项：13 通过、1 因 Windows symlink 权限要求跳过；macOS CI 同组通过 |
| Swift Package XCTest | 51 项通过，含单人全额承担、AA 零头、转账、旧数据加载与备份恢复 |
| 图片渲染测试 | 3 项通过；实际生成单笔和六成员五笔长图 PNG，检验 PNG 编码、画布宽度和自然高度 |
| 原生 UI 测试 | 3 项完整通过；新建与 AA 结清、演示浅深色、一人垫付及单笔/全部图片预览和系统分享取消 |
| XcodeGen / 模拟器 / archive | 工程生成、模拟器编译与测试、iPhoneOS Release arm64 archive 均通过 |
| 公开发布 | IPA、manifest、checksum、原始测试图片 ZIP 上传完成；不是仅有 Actions artifact |
| 公开附件独立复核 | 四个附件大小与 SHA-256 均匹配 GitHub 资产 digest；最新 manifest、固定版本 manifest 与 IPA 相符 |
| Git 与源码交付 | 功能和修复均已推送；文档整理后刷新源码 ZIP，工具、密钥和构建产物不进入源码包 |

## 下载包内容复核

| 项目 | 实际结果 |
|---|---|
| IPA | [下载](https://github.com/FanXia5280/o19a10/releases/download/v1.0.1/HeZhang.ipa)，**789,966 字节**，ZIP CRC 通过 |
| IPA SHA-256 | `9065550d37be6ca02d3ed26e7aa1cfe98a85b3a3fe73e86607fad7f4bff4e914`，与 manifest、checksum 和 GitHub digest 一致 |
| 版本 / build | **1.0.1（11）**，包内 plist 与 manifest 一致 |
| Bundle / 最低系统 | `com.hezhang.app` / iOS 17.0 |
| 可执行文件 | arm64 Mach-O / MH_EXECUTE / iOS device platform 2，1,301,176 字节 |
| 默认更新源 | [latest manifest](https://github.com/FanXia5280/o19a10/releases/latest/download/update.json)，公开指向本次固定版本 IPA |
| 原始测试图片 | 8 张：6 张模拟器 UI 截图与 2 张应用渲染 PNG；全部与 xcresult 附件索引对应 |
| 代码签名 | 未签名，需在 LCsign 等工具中使用有效证书与描述文件签名安装 |

## 本轮实际失败及修复

- [CI #8](https://github.com/FanXia5280/o19a10/actions/runs/46373078538)，`e4b0fb1`：51 项 Swift Package 测试通过；工程生成因新增图片测试目标写成 `bundle.unit-testing` 失败。`ab6f6f8` 按官方 XcodeGen 规格修为 `bundle.unit-test`，并保存工程生成日志。
- [CI #9](https://github.com/FanXia5280/o19a10/actions/runs/46373790269)，`ab6f6f8`：工程生成和应用编译通过；旧 AA 端到端测试在“记录已转账”定位失败，archive 和发布跳过。新增分享区域改变小屏布局，旧测试反复整屏上滑再下滑，未可靠露出目标。
- `2fd3880` 为每笔记录按钮设置稳定标识，按元素实际 frame 向可视区域小幅拖动，保留金额、两笔结清及分享不记付款断言。失败时立即终止当前测试操作并附截图；CI 诊断补充每项测试结论。
- [CI #10](https://github.com/FanXia5280/o19a10/actions/runs/46375939980)：AA 结清、演示外观和 3 项图片测试通过；新垫付 UI 测试在 LazyVGrid 屏幕外成员尚未创建时失败。`d550581` 允许滚动先创建延迟元素，再按 frame 定位，并为返回顶部场景设置初始方向；业务断言继续保留。
- [最终发布 CI #11](https://github.com/FanXia5280/o19a10/actions/runs/46377440632)：完整测试、归档、附件上传及公开发布均为 success；随后下载附件做独立复核。不能将此前部分步骤通过写成整轮成功。

首版 [v1.0.0 发布 CI #7](https://github.com/FanXia5280/o19a10/actions/runs/46352459682) 曾完整通过并发布 1.0.0（7），首版 [四画面预览](<simulator-preview.png>) 作为历史资料保留。

## 设备上仍需确认

1. LCsign 接收系统分享、使用原有签名覆盖安装，以及覆盖后的本机数据保留。更新前在设置中导出完整备份。
2. 真机网络环境下的冷启动检查、下载与分享；iOS 26 Liquid Glass、iPad、大字号与 VoiceOver 体验。

应用下载后使用系统分享，用户自行选择 LCsign；第三方工具不出现在分享菜单时可先“存储到文件”再导入。合账不自动安装更新，不发起真实付款，不上传账目。
