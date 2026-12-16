# 记得 · Jide

**本地优先的中文待办与催办工具。** 先记下任务，再按需启用自托管同步和 AI 解析。

@ Yanjie233 · [GPL-3.0-only](LICENSE) · 测试版本 **0.2.9-beta.1**

项目已公开，当前为测试版本。源码采用 GPL-3.0-only，客户端、服务端与校验文件可从 Release 直接下载。欢迎通过 [Issue](https://github.com/yanjie233/jide/issues) 报告问题、通过 [Pull Request](https://github.com/yanjie233/jide/pulls) 贡献修改。

## 下载与开始使用

前往 [Releases](https://github.com/yanjie233/jide/releases/tag/v0.2.9-beta.1) 获取同一版本的客户端和服务端：

- **Android**：`jide-android-0.2.9-beta.1-arm64.apk`，Android 7.0 / API 24 起，仅 ARM64。测试签名；升级前导出备份。
- **iOS**：`jide-ios-0.2.9-beta.1-unsigned.ipa`，iOS 15 起，ARM64 设备包。**未签名，需要自行签名；尚未在真实 iPhone / iPad 安装验证。**
- **服务端**：`jide-server-0.2.9-beta.1.zip`，包含 Python 服务、管理页面、部署模板和独立部署指南。
- **完整源码**：`jide-source-0.2.9-beta.1.zip`，包含客户端、原生插件、服务端、测试、资源与构建脚本。包内清单可逐文件校验。
- **校验**：`SHA256SUMS.txt` 及 `release-manifest.json` 记录附件大小、哈希和构建来源；源码包还内置 `SOURCE_MANIFEST.json`。

首次启动即可离线录入任务。发行版**没有预设公共服务器**，未配置云端时使用本地解析。需要多设备同步时，请先阅读 [服务端部署指南](docs/SERVER_DEPLOYMENT.md)，再在「设置 → 云端同步与 AI」填写自己的 HTTPS 地址和一次性配对码。

## 可以做什么

- 用中文一句话记录任务，编辑截止时间、优先级、行动地点、备注和重复规则。
- 本地提醒、稍后提醒、催办、右滑完成与撤销、搜索筛选和复盘。
- 浅深色主题、键盘避让和浮动快录；JSON 导入导出不包含连接凭据。
- 可选自托管同步：离线先保存，按 revision 同步变更、冲突副本和删除记录。
- 可选 AI：使用服务端或手机内的 OpenAI 兼容配置。任务先落盘，合法结果更新同一任务；失败时保留本地内容。
- Android 桌面组件、WorkManager 后台检查和小米焦点通知诊断。
- 服务端管理页面：登录、生成配对码、撤销设备、AI 配置与测试、服务记录。

所有配对设备共享**同一份个人任务空间**。服务端适合本人多设备使用，尚无多人账号或租户隔离。

## 平台能力

**Android** 最低 API 24；测试 APK 仅 `arm64-v8a`。Android 12 起尝试 Glasmio 折射玻璃，渲染器不支持 Shader Filter 时使用模糊和高光；旧系统使用兼容界面。算法来源及修改说明见 [第三方声明](THIRD_PARTY_NOTICES.md)。

Android 的桌面组件、WorkManager、小米焦点通知与手动 Root 诊断为平台专用功能。普通和 Root 测试通知要求 API 26 起。Root 成功、通知提交成功、HyperOS 实际显示是不同结果；后者仍需要真机验证。

**iOS** 最低 iOS 15，iOS 26 使用原生 `UIGlassEffect` 和 `UITabBar`，旧系统保留兼容路径。当前没有 iOS Widget、ActivityKit、APNs 或等同 Android 的后台调度；构建及签名见 [IOS-BUILD.md](IOS-BUILD.md)。

**Web** 可构建为界面预览；存储、TLS / CORS 和原生功能受浏览器限制。本次 Release 不提供 Web 安装包。

## 技术栈与目录

客户端使用 Flutter / Dart，Android 原生功能使用 Kotlin，iOS 原生界面使用 Swift / UIKit；本地存储使用 SQLite。服务端使用 Python、FastAPI、Uvicorn 和 SQLite，管理页为 HTML / CSS / JavaScript，构建与检查由 GitHub Actions 执行。

```text
lib/                  Flutter 客户端、任务规则与同步
android/、ios/、web/   各平台宿主工程
packages/jide_island/  Android 焦点通知与 Root 诊断插件
assets/、shaders/     品牌资源、第三方许可与玻璃 Shader
server/               API、管理页、部署模板与服务端测试
test/                 Flutter 回归测试
tool/                 构建、打包、诊断与验收工具
docs/                 使用、开发、部署、历史与验证资料
artifacts/            本地生成物，仅提交目录说明
```

## 文档导航

完整分类索引见 [docs/README.md](docs/README.md)，工具用途和执行条件见 [tool/README.md](tool/README.md)。

- [使用指南](docs/USER_GUIDE.md)：本地任务、备份、配对和 AI 配置。
- [服务端部署](docs/SERVER_DEPLOYMENT.md)：安装、HTTPS、启动、配对、备份、升级、回滚和排障。
- [开发与构建](docs/DEVELOPMENT.md)：工具链、测试、Android / Web 构建、源码打包。
- [架构](docs/ARCHITECTURE.md)：模块、持久化、同步协议和 AI 作业。
- [iOS 构建](IOS-BUILD.md)：macOS 云编译、未签名 IPA 和自行签名。
- [验证记录](SELF-BUILD.md) / [已知问题](docs/KNOWN_ISSUES.md)：实际证据与适用边界。
- [贡献](CONTRIBUTING.md)、[安全反馈](SECURITY.md)、[隐私](docs/PRIVACY.md)、[更新记录](CHANGELOG.md)。
- [AI 接手说明](AI_HANDOFF.md) 和 [协作约定](AGENTS.md)。

## 开发快速开始

需要 Flutter 3.50.1 / Dart 3.14.0。Android 还需 Java 21 和 Android SDK；服务端使用 Python 3.13。

```sh
git clone https://github.com/yanjie233/jide.git
cd jide
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
```

```sh
python3 -m venv .venv
.venv/bin/pip install -r server/requirements.lock.txt -r server/requirements-dev.txt
.venv/bin/python -m pytest server/tests tool/tests -q
python3 tool/check_repository.py
```

实际打包命令见 [开发文档](docs/DEVELOPMENT.md)。[GitHub Actions](.github/workflows/build.yml) 提供服务端检查、Android / Web 和 iOS 未签名设备构建，不自动部署服务器。

## 测试版边界

当前仍有同步游标重置、后台更新后的旧任务引用、删除后日志回流问题，详见 [已知问题](docs/KNOWN_ISSUES.md)。测试通过不代表这些已知问题已修复。使用重要任务前请导出备份。

Android 0.2.8 已在 Android 15 模拟器完成覆盖升级、数据保留、底栏操作、输入保存和冷启动；该历史结果不替代本版验证。各版本的真实结果和未验证范围见 [SELF-BUILD.md](SELF-BUILD.md)。iOS 的编译、模拟器预览与真实设备安装分别记录。

## 许可证

自有源码使用 **GPL-3.0-only**，见 [LICENSE](LICENSE)。分发修改版本或二进制时，应向接收者提供完整对应源码和构建方法，并保留 [NOTICE](NOTICE) 与第三方许可证。项目不包含管理员配置、设备令牌、AI 密钥、个人数据库或签名私钥。
