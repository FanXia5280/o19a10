# 合账 · Hézhàng

**一起花，轻松分。** 一个原生 SwiftUI 记账 App，每本可管理 2–6 位成员，逐笔选择多人 AA 或一人全额承担。替朋友先付也能记清，结算建议可生成 PNG 分享。

> **[合账 1.0.1（11）已发布](https://github.com/FanXia5280/o19a10/releases/tag/v1.0.1)**。[发布 CI #11](https://github.com/FanXia5280/o19a10/actions/runs/46377440632) 通过 Swift 单元测试、图片渲染测试、完整模拟器 UI 测试、iPhoneOS Release archive 与公开附件上传。支持替一人全额垫付、结算建议图片分享。[独立复核记录](<docs/DELIVERY.md>)。

**下载：** [未签名 IPA](https://github.com/FanXia5280/o19a10/releases/download/v1.0.1/HeZhang.ipa) · [LCsign 更新指南](<docs/INSTALL.md>) · [原始测试图片 ZIP](https://github.com/FanXia5280/o19a10/releases/download/v1.0.1/HeZhang-simulator-screenshots.zip)

![替朋友垫付、结算预览与实际导出的分享图片](<docs/update-preview.png>)

以上来自发布 CI #11 的真实测试输出：左、中为模拟器 Debug UI 截图，右为应用图片渲染测试生成的 PNG。账目均为测试数据。[8 张原图和来源](<docs/screenshots/README.md>)；[首版四画面](<docs/simulator-preview.png>) 保留为 v1.0.0 的历史截图。

## 设计与平台

- 原生 SwiftUI + 系统导航、Tab Bar、表单、日期选择、分享面板；不是网页套壳。
- 暖白 / 近黑双主题、浅青绿点缀、圆角数字、成员色标。
- **iOS 26**：在系统支持的位置使用真正的 `glassEffect` / Liquid Glass；导航与 Tab Bar 使用系统控件。
- **iOS 17–18**：使用系统 Material 降级，不使用静态“假玻璃”图片。
- iPhone / iPad，自适应宽度；支持系统浅深色和手动外观选择。
- 构建建议 **Xcode 26+**。最低运行系统 **iOS 17.0**。

## 已实现

### 记账

- 多个独立账本，每本 2–6 名成员；每笔选择一位付款人和 1–6 位承担者。
- “多人 AA”选择 2–6 人分摊；“一人承担”可以替一位朋友垫付全额，也可自己付款自己承担。例如我替小林付 100 元，结算显示“小林 → 我 100 元”。
- 垫付人可以不参与分摊。新增成员不会改变旧账的参与者。
- 人民币整数分存储与计算，**不使用 Double 做金额计算**。
- 例如 100 元 3 人分摊：33.34 / 33.33 / 33.33 元。零头按账本成员顺序稳定分配，合计始终等于原金额。
- 分类、日期、备注、关键词搜索、分类筛选、账单详情、编辑与删除。
- 账本右上角可“分享账本图片”：包含总额、成员汇总、消费明细与已记录结清，不包含备注；较多记录自动分成多张，预览后通过系统分享发送。账本左上角品牌圆钮已移除。
- 单笔消费上限 999,999.99 元；累计结清支持高于单笔消费上限。
- 成员改名、添加、移除；存在历史引用的成员不可移除。

### 结算

- 合并所有消费、垫付和已记录转账，计算应收 / 应付余额。
- 给出确定性的合并转账建议，不宣称求得数学上的全局最少转账次数。
- 支持全部或部分结清，保留转账历史，可删除误记转账。
- 每笔建议可生成 PNG 分享，也能一键分享全部建议。图片只含账本、方向、金额、日期，自适应完整内容高度，不显示尺寸文字；分享不会记录已付款。
- **只记录已在线下完成的转账，不真正发起支付。** 编辑或删除消费后会重新计算余额，已记录的真实转账不会被自动抹掉。

### 数据保护

- 首次安装为空账本；演示数据必须主动创建，名称和属性均标记“演示”。
- 本机 Application Support 中原子保存 JSON；保存失败不会先更新内存假装成功。
- 损坏 / 未知版本文件不会被静默覆盖；先导出原始文件，再明确确认恢复重置。
- 完整 JSON 备份导入 / 导出。导入是替换，不是合并；导入前额外保留旧文件。
- CSV 导出包括消费和转账，日期使用设备本地时区，并防止表格公式注入。
- 无登录、无广告、无分析 SDK、无云端协作或自动同步。多人指账本内多人，不代表多台手机实时协同编辑。

## 更新与 LCsign

安装与首次使用见 [LCsign 安装指南](<docs/INSTALL.md>)。

1. 冷启动自动检查已配置的 HTTPS 更新 manifest；未配置时不会向虚构地址发请求。
2. 比较版本号和 build，校验最低 iOS 版本。
3. 用户选择下载，展示真实进度，支持取消和重试；无 Content-Length 时显示不确定进度，不造假百分比。
4. 校验 HTTPS、HTTP 响应、文件上限、IPA ZIP 目录、可选文件大小和 SHA-256。我们的 CI 会生成这两个校验字段。
5. 下载完成后通过 **iOS 系统分享面板** 选择 LCsign。
6. 若 LCsign 版本未声明接收 IPA 或没出现在分享菜单，选择“存储到文件”，然后在 LCsign 中手动导入。

**App 不会自动安装更新、不内置证书或私钥，也不使用未经确认的 LCsign 私有 URL scheme。** 需要使用你自己的合法有效签名。重签名时应保持 Bundle ID / 数据容器一致，更新前建议备份。SHA-256 是完整性检查，不是发布者身份认证；只配置你信任的更新源。

### 默认更新源

CI 会把以下地址写入应用的 `UpdateManifestURL`：

```text
https://github.com/FanXia5280/o19a10/releases/latest/download/update.json
```

也可以在 App 的「设置 → 应用更新」中改为自己的 HTTPS manifest。

- 公开 GitHub Release 可供 App 无账号访问。
- 私有仓库可以正常跑 CI 和下载 Actions 构建产物，但**不能直接充当未认证 App 的公开更新源**；请使用公开的发布仓库或自建 HTTPS 托管。
- 不要把 GitHub Token / SSH 私钥放进 App、manifest、源码或更新地址。
- [manifest 示例](<docs/update.example.json>) 仅说明格式，内含保留示例域名和假校验值，不能直接使用。

## 在 Mac 上开发

```bash
brew install xcodegen
xcodegen generate --spec project.yml
open HeZhang.xcodeproj
```

工程由 [项目规格](<project.yml>) 生成。选择 `HeZhang` scheme 和 iPhone 模拟器即可开发；如果要直接装真机，可在 Xcode 中改成自己的 Bundle ID、Team 和签名设置。源码无第三方 App 运行时依赖。

### 测试

```bash
# 金额 / 账本 41 个 + 更新版本 / manifest 契约 10 个 XCTest（共 51 个）
swift test --parallel

# 标准库 Python：打包、manifest、图标、plist 等（不会构建 iOS）
python3 -m unittest discover -s scripts/tests -v

# 原生 UI 端到端测试与截图（Xcode / 模拟器）
xcodebuild test -project HeZhang.xcodeproj -scheme HeZhang \
  -destination 'platform=iOS Simulator,name=你的模拟器名称' CODE_SIGNING_ALLOWED=NO
```

UI 测试使用 Debug 专用的独立临时数据目录，覆盖新建账本、多人 AA、结清、一人全额承担、图片预览与系统分享取消、演示外观。另有 3 个 app-hosted 图片测试，实际生成 PNG 并检验六成员长图。上述 51 个 Swift Package 测试、3 个图片测试、3 个 UI 测试均已在本轮发布 CI 通过。Release 不包含测试启动分支。

可选的跨平台语法解析（**不是** Swift 类型检查）：

```bash
python3 -m venv .tools/venv
# 激活该虚拟环境后：
python -m pip install -r scripts/requirements-validation.txt
python scripts/validate_sources.py
```

## GitHub CI：生成真正的未签名 IPA

配置在 [iOS 工作流](<.github/workflows/ios.yml>)。公开仓库为 [FanXia5280/o19a10](https://github.com/FanXia5280/o19a10)；[当前版本发布 CI #11](https://github.com/FanXia5280/o19a10/actions/runs/46377440632) 已通过完整测试、设备归档和公开附件发布。此前失败及修复保留在 [交付记录](<docs/DELIVERY.md>)，应用源码提交为 `d5505810ae0fb703d16f98dac1182d06b5c41873`。

推送到 `main` / `master` 或发 PR 后：

1. macOS runner 选择已安装的最新稳定 Xcode，安装 XcodeGen。
2. 运行 Python 校验和 `swift test`。
3. 生成 Xcode 工程，运行原生 UI 测试，附带真实模拟器截图。
4. 对 iPhoneOS arm64 做 Release archive，关闭代码签名。
5. 验证真实 Mach-O 应用包，再生成 `Payload/HeZhang.app` 结构的未签名 `HeZhang.ipa`。
6. 生成 `update.json` 与 SHA-256，上传 Actions artifact；失败保留构建日志 / xcresult。

**不需要 Apple 开发者证书或 GitHub Secrets 来生成未签名 IPA**。安装仍需要 LCsign 等工具签名。

### 发布可自动检测的版本

更新 [发布说明](<docs/RELEASE_NOTES.md>) 后推送新的版本 tag：

```bash
git tag v1.0.2
git push origin v1.0.2
```

也可在 Actions 手动运行，填写三段版本号并勾选发布；或在版本已更新的 `main` 提交信息中明确加入 `[release]`，通过同一轮完整测试与归档后发布。普通分支提交仅上传 artifact，不发布 Release。

发布附件：`HeZhang.ipa`、`update.json`、`HeZhang.ipa.sha256`、真实模拟器截图 ZIP。manifest 的下载地址绑定具体版本 tag，App 通过 `latest` 获取最新 manifest。重跑同一 run 的 build 相同；新版本应使用新 tag / 新 run。

> 完整测试和设备归档已经在 macOS CI 上通过。公开 Release 的四个附件已下载并与 GitHub 资产 digest 复核；IPA 的版本、大小、SHA-256 和 iPhoneOS arm64 Mach-O 均匹配，[校验记录](<docs/release-verification.json>) 可供追溯。真机签名安装与覆盖升级需在设备上确认。

### 本机 Mac 无签名打包

```bash
APP_VERSION=1.0.1 BUILD_NUMBER=11 \
UPDATE_MANIFEST_URL='https://你的公开地址/update.json' \
bash scripts/build_ipa.sh
```

产物在 `build/HeZhang.ipa`。不要把模拟器 `.app` 改名 / 压缩后称为可安装 IPA；脚本会拒绝 simulator bundle。

## 代码导航

- [App 入口](<HeZhang/App/HeZhangApp.swift>)：环境对象、原生 Tab、启动检查与更新弹窗。
- [核心模型](<HeZhang/Core/Models.swift>)、[金额](<HeZhang/Core/Money.swift>)、[计算器](<HeZhang/Core/Calculators.swift>)、[数据层](<HeZhang/Core/LedgerStore.swift>)。
- [设计系统](<HeZhang/UI/Theme.swift>)、[账本首页](<HeZhang/UI/LedgerHomeView.swift>)、[记账](<HeZhang/UI/ExpenseEditorView.swift>)、[账本管理](<HeZhang/UI/BookViews.swift>)、[结算](<HeZhang/UI/SettlementView.swift>)、[设置](<HeZhang/UI/SettingsView.swift>)。
- [更新管理](<HeZhang/Updates/UpdateManager.swift>)、[manifest 与版本](<HeZhang/Updates/UpdateTypes.swift>)、[更新界面](<HeZhang/Updates/UpdateViews.swift>)。
- [打包工具](<scripts/release_tools.py>)、[Mac archive 脚本](<scripts/build_ipa.sh>)。
- [隐私声明](<HeZhang/Resources/PrivacyInfo.xcprivacy>)，不追踪、不收集账本数据。

## 当前验证边界

详见 [交付与验证记录](<docs/DELIVERY.md>)。设计参考图带有明确标注；实际模拟器运行截图随 Release 发布。动态字号、iPad 布局、VoiceOver、LCsign 兼容性和签名后的真机安装 / 覆盖升级仍需在设备上验证。
