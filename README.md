# 书架

为书籍、电影和纪录片留下图片与感想的原生 iPhone App。

1.0.1 修复保存灵感后当前页面不立即刷新的问题；图片预览支持点击全屏、双指缩放和双击放大还原，并更换为图像生成工具制作的立体书架图标。图标原稿与提示词保存在 assets 目录。

- iOS 18.0 及以上；主要适配 iPhone 15 Pro Max，竖屏使用。
- 暖白与浅木色书架，每行三个完整封面；大号辅助字体自动改为两列。
- 点击封面直接进入记录，支持多张图片、感想、纯文字与纯图片记录。
- 相册导入或 HTTPS 图片直链；图片独立保存，之后离线可看。
- 本地 SwiftData 存储、ZIP 完整备份和按 ID 合并恢复。

## 安装

在本仓库 Releases 下载 `Bookshelf-unsigned.ipa`，用自己的自签软件签名安装。没有签名的 IPA 无法直接安装。本项目不需要 iCloud 或其他额外签名能力。

更新时尽量保持相同签名身份与 Bundle ID（`com.readingbook.bookshelf`）。卸载、换签名或换机前，请先在 App 的“备份与设置”中导出完整备份。

## 文件组织

| 目录 | 用途 |
| --- | --- |
| Bookshelf | 原生应用源码、资源与配置 |
| Tests | 数据、备份与界面测试 |
| scripts | 图标生成、模拟器、打包和 IPA 检查 |
| docs | 中文使用说明与验收记录 |
| dist | 下载后的 IPA、截图和测试结果（不提交 Git） |

## 云端编译

主分支推送会触发 GitHub Actions，也可在 Actions 中手动运行 **Build Bookshelf IPA**。流程使用 macOS 15、Xcode 16.4、iPhone 15 Pro Max 模拟器，测试通过后构建 ARM64 真机版并发布未签名 IPA。

本地 Mac 可先运行 `node scripts/build-assets.mjs`、安装 XcodeGen，再执行 `xcodegen generate`。工程固定 ZIPFoundation 0.9.20。Windows 可编辑源码，Apple 平台编译由云端完成。

## 数据与隐私

不设置账号、服务端和分析追踪。仅在下载你提供的图片直链时访问对应网站。相册使用系统选择器，只读取你选中的图片。个人作品与记录不会上传到 GitHub。

备份格式为含 `backup.json` 与 `media` 图片目录的 ZIP，采用独立数据快照，不复制 SwiftData 数据库；格式版本为 1。恢复时先校验全部内容，再事务性合并；同 ID 保留更新时间较新的版本。单张图片最多 50 MB、单个备份最多 2 GB。

界面截图使用仅在 UI 测试参数下生成的虚构示例作品，不会写入正常使用的书架。
