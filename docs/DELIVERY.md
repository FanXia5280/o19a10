# 交付与验证记录

日期：2026-11-30。工作区：`D:\IOS`。

## 本轮已经交付

- 原生 SwiftUI App「合账」源码：账本、消费录入 / 编辑、2–6 人 AA、分摊预览、结算建议、转账记录、成员管理与设置。
- 整数分计算、原子 JSON 存储、备份导入 / 导出、损坏文件保护、CSV 导出。
- iOS 26 原生 Glass 样式及旧系统 Material 降级；原创 App 图标；自适应浅深色。
- HTTPS 更新检查、真实下载进度 / 取消、IPA ZIP 结构及 SHA-256 / 大小校验、系统分享给 LCsign 的交互。
- XcodeGen 工程规格、Swift Package 单元测试、原生 UI 测试、macOS GitHub Actions 未签名 IPA 构建 / Release 发布流程。
- [设计参考](<design-preview.png>)、[接入说明](<../README.md>)、[更新格式示例](<update.example.json>)。

## 在当前 Windows 环境真实执行的检查

| 检查 | 结果 | 边界 |
|---|---|---|
| Python 发布工具 / 资源测试 | 14 项：13 通过，1 跳过 | 跳过项为 Windows 额外权限要求的 symlink 创建；未构建 iOS |
| Swift tree-sitter 语法解析 | 19 个 Swift 文件，无语法错误 | 不是 Swift 编译器，不检查 Apple framework 类型和链接 |
| YAML 解析与工程路径检查 | 2 个文档通过 | 未运行 XcodeGen；最终有效性由 Mac 上生成工程验证 |
| 图标 / Assets JSON / plist | 已解析并检查引用存在 | 仍需 Xcode 资产编译 |
| Mac archive 脚本语法 | Git Bash `-n` 检查通过 | 未执行 Xcode / archive 命令 |
| Git 初始 diff | `git diff --check` 通过 | 首次源码交付时仅初始化仓库；后续已指定公开 remote，正在接入首次提交与 CI |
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
- 最新测试会完成三人账本的两笔建议转账，随后滚回顶部断言结清，再检查历史；正式发布必须导出至少 4 张真实截图。完整 CI 结果仍待验证。

## 仍待完成的验证

1. 修复后的完整 `xcodebuild test`：**2 个 UI 端到端测试**全部通过。
2. iPhoneOS Release archive → 未签名 IPA → manifest → GitHub Release，并独立下载核对大小、SHA-256、plist、arm64 Mach-O 与设备平台。
3. iOS 26 真机 Liquid Glass、iPad / 大字号 / VoiceOver 体验与性能检查。
4. 你的 LCsign 版本是否出现在系统分享菜单、签名安装，以及保持 Bundle ID 的覆盖升级 / 数据保留。
5. 实际更新源以及离线 / 证书错误 / 取消下载 / hash 不符等设备场景。

目前尚无已验证的真实 IPA，后续以 [Actions](https://github.com/FanXia5280/o19a10/actions) 日志和真机结果为准更新记录。

## 原生更新限制

下载后使用系统分享面板，用户自行选择 LCsign；不能保证直接指定某一第三方工具，也不能在应用内自动安装 IPA。LCsign 不显示时可先“存储到文件”，再手动导入。未签名 IPA 必须用有效签名后安装。

## 数据与安全边界

- 账目仅在本机；不包含多设备协同或账号系统。
- 无分析 / 广告 SDK。检查更新与下载会访问所配置服务器，常规网络日志由该服务器控制；不上传账单内容。
- 备份与 CSV 有明文姓名、消费和转账详情，请自行保管。卸载前备份。
- 更新 SHA-256 只确认内容与受信 manifest 一致，不取代发布者签名。不要使用不可信更新源。
