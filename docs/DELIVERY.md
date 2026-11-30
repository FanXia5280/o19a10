# 交付与验证记录

日期：2026-11-30。工作区：`D:\IOS`。

## 本轮已经交付

- 原生 SwiftUI App「合账」源码：账本、消费录入 / 编辑、2–6 人 AA、分摊预览、结算建议、转账记录、成员管理与设置。
- 整数分计算、原子 JSON 存储、备份导入 / 导出、损坏文件保护、CSV 导出。
- iOS 26 原生 Glass 样式及旧系统 Material 降级；原创 App 图标；自适应浅深色。
- HTTPS 更新检查、真实下载进度 / 取消、IPA ZIP 结构及 SHA-256 / 大小校验、系统分享给 LCsign 的交互。
- XcodeGen 工程规格、Swift Package 单元测试、原生 UI 测试、macOS GitHub Actions 未签名 IPA 构建 / Release 发布流程。
- [真实模拟器预览](<simulator-preview.png>)、[原图与来源](<screenshots/README.md>)、[安装指南](<INSTALL.md>)、[可机读校验记录](<release-verification.json>)。
- [设计参考](<design-preview.png>)、[接入说明](<../README.md>)、[更新格式示例](<update.example.json>)。

## 在当前 Windows 环境真实执行的检查

| 检查 | 结果 | 边界 |
|---|---|---|
| Python 发布工具 / 资源测试 | 14 项：13 通过，1 跳过 | 跳过项为 Windows 额外权限要求的 symlink 创建；未构建 iOS |
| Swift tree-sitter 语法解析 | 19 个 Swift 文件，无语法错误 | 不是 Swift 编译器，不检查 Apple framework 类型和链接 |
| YAML 解析与工程路径检查 | 2 个文档通过 | 本地解析检查；Mac CI 后续已实际运行 XcodeGen |
| 图标 / Assets JSON / plist | 已解析并检查引用存在 | Mac CI 后续已完成 Xcode 资产编译 |
| Mac archive 脚本语法 | Git Bash `-n` 检查通过 | Windows 仅检查语法；设备 archive 已在 Mac CI 完成 |
| Git diff | `git diff --check` 通过 | 真实源码和修复已推送到公开仓库，测试 / 归档已通过 |
| 代码集成审查 | 已复核核心 API、分摊与结算、损坏保护及 CI 结构 | 修复了 Section 闭包语法、CSV 本地日期和 UI 测试主线程隔离问题 |
| 设计参考渲染 | 已渲染并查看 | 是明确标注的配色布局图，不是运行截图 |

用于 IPA 打包测试的 Mach-O 标记文件只是临时测试夹具，会在测试结束后清理；**没有将夹具打包为用户可安装产物**。

## GitHub 接入与实际 CI

公开仓库：[FanXia5280/o19a10](https://github.com/FanXia5280/o19a10)。仓库专用 Deploy key 已验证可写，源码已推送；默认更新源为该仓库的公开 Release。

- [首轮 CI #1](https://github.com/FanXia5280/o19a10/actions/runs/46345467746)：Python 检查、Swift Package 测试、XcodeGen 生成均通过；App 和 UI 测试已在模拟器中运行。整组 UI 测试失败，未进入 IPA archive。
- 首轮真实错误为消费标题输入时 `Neither element nor any descendant has keyboard focus`；演示与深色模式测试通过。不能将部分测试通过写成整组通过。
- 修复提交 `af12e26`：输入金额后先用键盘“完成”收键盘，再等待标题可点击；保存与转账确认同样等待可点击。Debug UI 测试固定从浅色开始，并顺序运行。
- [修复验证 CI #3](https://github.com/FanXia5280/o19a10/actions/runs/46347375923)：Swift 单元测试和工程生成通过；消费录入已通过，转账表单确认操作在半屏 Form 下方，UI 测试第 47 行等待按钮存在超时；整组 UI 测试失败，archive 未运行。
- 后续修复 `fbe2f61`：转账确认改为原生导航栏操作，在半屏弹窗中即可提交；诊断注释将错误和前后操作合并展示。
- [CI #4](https://github.com/FanXia5280/o19a10/actions/runs/46349589368)：转账表单出现、提交并关闭均已通过，转账历史存在；新增的“全部结清”断言失败。复核后确认测试创建三人账本，却只记录一位成员还款，仍有第二笔建议；不能将此归因于滚动位置。
- 最新测试完成三人账本的两笔建议转账，滚回顶部断言结清，再检查历史；正式发布必须导出至少 4 张真实截图。
- [CI #6](https://github.com/FanXia5280/o19a10/actions/runs/46350984950)，提交 `2d33831bad3184838eb899953380530adff83a43`：**完整成功**。Python 工具检查、Swift 单元测试、XcodeGen、完整原生 UI 测试、iPhoneOS Release archive、真实 IPA 打包、manifest / SHA-256、截图导出及上传均通过。运行于 2026-11-30 04:15:52 UTC 完成（北京时间 12:15:52）。
- 已从同一通过的提交创建并推送 `v1.0.0` 标签。[正式发布 CI #7](https://github.com/FanXia5280/o19a10/actions/runs/46352459682) **全部成功**：再次通过完整 UI 测试、设备归档和公开 Release 发布。版本为 **1.0.0（7）**，[公开发布页](https://github.com/FanXia5280/o19a10/releases/tag/v1.0.0) 已有 IPA、更新 manifest、SHA-256 和真实模拟器截图附件。

## 公开下载与独立复核：已完成

已从公开 HTTPS Release 下载四个附件，并于 2026-11-30 12:40（北京时间）离线复核；四文件的大小和 SHA-256 均与 GitHub Release 资产记录一致。详见 [可机读校验记录](<release-verification.json>)。

| 项目 | 实际复核结果 |
|---|---|
| 公开版本 | **1.0.0（7）**，tag `v1.0.0`，不是仅有 Actions artifact |
| 发布应用源码 | `2d33831bad3184838eb899953380530adff83a43` |
| IPA | [公开下载](https://github.com/FanXia5280/o19a10/releases/download/v1.0.0/HeZhang.ipa)，**730,442 字节**，ZIP CRC 通过 |
| IPA SHA-256 | `2778d0bee19e2ee7129a85f4bb3f9fe6bdd5c6b9d963e66849042a95cf98d49b`；与 manifest、独立 checksum 及 GitHub 资产 digest 一致 |
| Bundle / 最低系统 | `com.hezhang.app` / **iOS 17.0**；plist 的版本、build 与 manifest 一致 |
| 可执行文件 | **arm64 Mach-O / MH_EXECUTE / iOS device platform 2**，1,162,680 字节；不是模拟器二进制 |
| 默认更新源 | 包内为 [latest manifest](https://github.com/FanXia5280/o19a10/releases/latest/download/update.json)，已公开获取，指向具体 `v1.0.0` IPA |
| 真实截图 | 4 张 750 × 1334 PNG；原始 ZIP 哈希与 GitHub 记录一致，xcresult 索引对应两项 UI 测试；[查看原图及来源](<screenshots/README.md>) |
| 代码签名 | 未签名。须用有效证书 / 描述文件在 LCsign 等工具中签名后安装 |

[四画面预览](<simulator-preview.png>) 仅缩放排列真实截图；原图保持字节不变。账目为测试 / 演示数据。截图来自同一发布 CI 的 **Debug 模拟器测试构建**，不是 Release IPA 的真机截图。文档和截图整理不改变发布 tag 或应用源码。

## 仍需在设备上验证

1. iOS 26 真机 Liquid Glass、iPad / 大字号 / VoiceOver 体验与性能检查。
2. 你的 LCsign 版本是否出现在系统分享菜单、签名安装，以及保持 Bundle ID 的覆盖升级 / 数据保留。
3. App 内实际冷启动检查、下载与系统分享流程，以及离线 / 证书错误 / 取消下载 / hash 不符等设备场景。

**真实 IPA、公开 Release 和本地内容复核均已完成；用户证书签名与真机安装没有代替你执行。**

## 原生更新限制

下载后使用系统分享面板，用户自行选择 LCsign；不能保证直接指定某一第三方工具，也不能在应用内自动安装 IPA。LCsign 不显示时可先“存储到文件”，再手动导入。未签名 IPA 必须用有效签名后安装。

## 数据与安全边界

- 账目仅在本机；不包含多设备协同或账号系统。
- 无分析 / 广告 SDK。检查更新与下载会访问所配置服务器，常规网络日志由该服务器控制；不上传账单内容。
- 备份与 CSV 有明文姓名、消费和转账详情，请自行保管。卸载前备份。
- 更新 SHA-256 只确认内容与受信 manifest 一致，不取代发布者签名。不要使用不可信更新源。
