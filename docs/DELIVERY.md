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

## 尚未执行：必须接 GitHub / Mac 后验证

1. `swift test`：已提供 **40 个 XCTest 方法**（记账核心 30 个，更新契约 10 个），当前没有 Swift 工具链，不能声称通过。
2. `xcodegen generate` 与 `xcodebuild test`：编译所有原生页面，跑 **2 个 UI 端到端测试**，产生真实模拟器截图和 xcresult。
3. iPhoneOS Release archive → 未签名 IPA → manifest → GitHub Release：流程已配置，但本机不能执行。
4. iOS 26 真机 Liquid Glass、iPad / 大字号 / VoiceOver 体验与性能检查。
5. 你的 LCsign 版本是否出现在系统分享菜单、签名安装，以及保持 Bundle ID 的覆盖升级 / 数据保留。
6. 实际更新服务器、离线 / 证书错误 / 取消下载 / hash 不符 / 私有仓库 404 等设备场景。

目标公开仓库已指定为 [FanXia5280/o19a10](https://github.com/FanXia5280/o19a10)，默认更新源已接到该仓库的公开 Release。首次接入时仍待可写 SSH Deploy key 授权，尚没有真实 IPA；后续以 [Actions](https://github.com/FanXia5280/o19a10/actions) 日志和真机结果为准修正问题，再交付可签名 IPA。不要在聊天或源码中放入私钥。

## 原生更新限制

下载后使用系统分享面板，用户自行选择 LCsign；不能保证直接指定某一第三方工具，也不能在应用内自动安装 IPA。LCsign 不显示时可先“存储到文件”，再手动导入。未签名 IPA 必须用有效签名后安装。

## 数据与安全边界

- 账目仅在本机；不包含多设备协同或账号系统。
- 无分析 / 广告 SDK。检查更新与下载会访问所配置服务器，常规网络日志由该服务器控制；不上传账单内容。
- 备份与 CSV 有明文姓名、消费和转账详情，请自行保管。卸载前备份。
- 更新 SHA-256 只确认内容与受信 manifest 一致，不取代发布者签名。不要使用不可信更新源。
