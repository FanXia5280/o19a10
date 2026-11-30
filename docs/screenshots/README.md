# 真实模拟器 UI 测试截图

来源：[v1.0.0 正式发布 CI #7](https://github.com/FanXia5280/o19a10/actions/runs/46352459682)，应用源码提交 `2d33831bad3184838eb899953380530adff83a43`。

这是 **iPhone SE（第 3 代）模拟器上的 Debug UI 测试构建**，不是用户手机实拍，也不是未签名 Release IPA 安装后的证明。首版公开 IPA 为 1.0.0（7）；预览标题中的 CI #7 表示发布工作流轮次，不表示模拟器测试构建的 build number。

| 原图 | 场景 | 数据性质 |
|---|---|---|
| [01-ledger-light.png](<01-ledger-light.png>) | 三人账本录入 100.00 元消费 | UI 测试创建的账本与成员 |
| [02-settlement-light.png](<02-settlement-light.png>) | 两笔 33.33 元还款后，三人均已结清 | UI 测试记录，不是真实支付 |
| [03-demo-ledger.png](<03-demo-ledger.png>) | 浅色账本 | 显式标注的演示数据 |
| [04-demo-dark.png](<04-demo-dark.png>) | 深色账本 | 同一演示账本 |

四张原图均为 **750 × 1334 PNG**，由 Xcode xcresult 附件导出。这里只按附件 manifest 中的语义名称重命名；原图未修饰、未裁切、字节未改变。[四画面预览](<../simulator-preview.png>) 仅将原图缩放排列并加说明文字。

[公开原始 ZIP](https://github.com/FanXia5280/o19a10/releases/download/v1.0.0/HeZhang-simulator-screenshots.zip) 内含四张 UUID 文件名的原图及原始附件索引。ZIP SHA-256：

```text
06e9cac4f07a9404fd163ec5f04239d2f79a55df68191bd674eee70d2de82fa5
```

原图与 UUID 文件名的对应、每张原图哈希、测试名称及设备名见 [校验记录](<../release-verification.json>)。截图由 [原生 UI 测试](<../../UITests/HeZhangUITests.swift>) 的 `XCUIApplication.screenshot()` 和 `XCTAttachment` 捕获。场景覆盖不等于所有功能、辅助功能、设备或签名流程都已验证，完整边界见 [交付记录](<../DELIVERY.md>)。
