# 真实测试截图与渲染图片

来源：[1.0.1 发布 CI #11](https://github.com/FanXia5280/o19a10/actions/runs/46377440632)，应用源码 `d5505810ae0fb703d16f98dac1182d06b5c41873`。

六张 UI 截图来自 iPhone 模拟器的 Debug UI 测试，两张 PNG 来自同一工作流中的 app-hosted 图片渲染测试。不是用户真机实拍；Release IPA 的设备归档由同轮 CI 单独完成。账目、姓名与付款均为测试数据。

| 原图 | 场景 | 来源 | 像素尺寸 |
|---|---|---|---|
| [01-ledger-light.png](<01-ledger-light.png>) | 三人账本录入 100 元后的首页 | 模拟器 UI 测试 | 750 × 1334 |
| [02-settlement-light.png](<02-settlement-light.png>) | 三人账本两笔还款全部完成 | 模拟器 UI 测试 | 750 × 1334 |
| [03-demo-ledger.png](<03-demo-ledger.png>) | 演示账本浅色 | 模拟器 UI 测试 | 750 × 1334 |
| [04-demo-dark.png](<04-demo-dark.png>) | 演示账本深色 | 模拟器 UI 测试 | 750 × 1334 |
| [05-single-advance-image.png](<05-single-advance-image.png>) | 实际渲染的单笔结算分享 PNG：小林转给我 100 元 | 图片渲染测试 | 840 × 1113 |
| [06-full-settlement-image.png](<06-full-settlement-image.png>) | 实际渲染的六成员、五笔建议长图，含长姓名 | 图片渲染测试 | 840 × 3687 |
| [07-single-person-advance.png](<07-single-person-advance.png>) | 一人承担的消费已保存 | 模拟器 UI 测试 | 750 × 1334 |
| [08-settlement-image-preview.png](<08-settlement-image-preview.png>) | 单笔结算图片预览 | 模拟器 UI 测试 | 750 × 1334 |

所有原图来自 xcresult 附件导出。仅按附件索引中的语义名称重命名，原图字节未改变。两张渲染 PNG 直接由应用的 ImageRenderer 生成；并非截图裁切。

[新版三画面预览](<../update-preview.png>) 仅缩放排列 07、08、05 三张图并加说明。[公开原始 ZIP](https://github.com/FanXia5280/o19a10/releases/download/v1.0.1/HeZhang-simulator-screenshots.zip) 包含原始 UUID 名称与附件索引，SHA-256：

```text
1c40ba065181337b1f42507b49a2a94d374abea75d88cba5dee56454cab78714
```

每张原图的哈希、像素尺寸、测试名和设备名见 [可机读复核记录](<../release-verification.json>)。首版 [四画面预览](<../simulator-preview.png>) 保留为 v1.0.0 历史截图。LCsign 签名、真机安装与覆盖更新仍需设备验证，边界见 [交付记录](<../DELIVERY.md>)。
