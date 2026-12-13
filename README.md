# 记得 · Jide

**本地优先的中文任务与催办 App，支持个人自托管同步、AI 录入和 Android 系统集成。**

@ Yanjie233 · 客户端 `0.2.6+8` · 服务端 `0.2.3` · 同步协议 `1`

这是一个持续开发中的个人项目。Android 是目前主要的交付平台；iOS 保留工程与未签名构建流程，Web 可用于界面预览。**系统通知、后台调度、小组件和小米超级岛的实际效果需要分别验收。**

## 给接手的开发者或 AI

请先阅读 [AI_HANDOFF.md](AI_HANDOFF.md)：其中包含项目目标、模块入口、数据流、已知问题、建议的深入处理顺序和验收边界。

**0.2.6 新增**：小米超级岛单任务显示标题、多任务显示数量；展开卡片提供任务时间与标题及查看全部入口。快录输入框随键盘上移。本地解析支持中文、半小时、小数和组合相对时间，清理“提醒我”等指令词。云端可编辑解析提示词、恢复内置默认，兼容 GLM 的可选空字段及合法分钟精度时间，并提供具体脱敏错误。默认查看未来两小时内全部待办，范围可在设置中调整。

0.2.5 交接时有四项复现缺陷；本版修复了空 AI 轮询触发提醒重建的 JIDE-H002。同步游标重置、reload 后旧任务引用、彻底删除后日志回流仍待处理，见 [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)。

- [AGENTS.md](AGENTS.md)：代码修改约定与必须保留的行为。
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)：客户端、原生插件及服务端架构。
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)：工具链、构建、测试、源码打包和签名说明。
- [docs/AI_REVIEW_PROMPT.md](docs/AI_REVIEW_PROMPT.md)：可以直接复制给其他 AI 的深度审查任务。
- [docs/PRIVACY.md](docs/PRIVACY.md)：源码交接与私有材料边界。
- [SELF-BUILD.md](SELF-BUILD.md)：当前交付与验收状态；[docs/evidence/](docs/evidence/) 保存可随源码取得的原始证据。
- [server/README.md](server/README.md)：服务端配置、部署、接口及数据管理。
- [IOS-BUILD.md](IOS-BUILD.md)：iOS 构建与签名限制。

仓库保持私有。未获仓库访问权限的 AI 应使用完整源码 ZIP；下载入口见仓库的 [Releases](https://github.com/yanjie233/jide/releases)。源码包包含客户端、后端、原生插件、资源、测试、文档和 CI 配置。

## 已实现的功能

### 任务与本地数据

- 中文一句话录入，详细编辑标题、行动锚点、备注、四级优先级、置顶和截止时间。
- 单任务催办间隔、稍后提醒、改期、熔断、重复任务；支持每天、工作日、每周、每月和自定义天数。
- 搜索筛选、历史记录、复盘、右滑完成与撤销、取消确认、深浅色主题。
- JSON 备份导入导出。凭据不进入备份；Android 任务状态和待处理 AI 作业通过 SQLite 保存。

### 个人云端同步与 AI

- HTTPS 一次性配对，每台设备独立令牌；管理页可撤销设备。
- 离线先保存，联网后同步任务、状态和删除；以 revision 检查冲突并保留冲突副本。
- 前台本地变更约 700ms 后上传，约 30 秒检查远端；恢复前台时重新读取与同步。
- AI 可使用服务器配置或 App 内 OpenAI 兼容接口，也可关闭。失败、超时或结果不合规则保留本地解析任务。
- 云端 AI 使用持久化异步作业：先保存一条本地任务，再将结果更新至原 ID。用户编辑、完成或删除后，迟到结果不覆盖当前状态。
- 后端提供管理员登录、配对与撤销、统计、服务记录、AI 设置与测试、可编辑中文任务提示词及恢复默认、修改管理员密码。

所有配对设备属于**同一份个人任务空间**；当前没有多人账号或租户隔离模型。

### Android 系统集成

- 首次启动申请通知权限，设置页展示系统授权状态与诊断入口。
- WorkManager 在联网条件下定期处理 AI 作业与同步，系统允许的最短周期为 15 分钟，实际执行可能继续延迟。
- 原生桌面小组件展示待办数、前三条任务及更新时间，支持点击打开与手动刷新。
- 「设置 → 小米超级岛与 Root 测试」提供能力检测、普通焦点通知、手动 Root 检测与发送、清除和复制诊断日志。
- 普通及 Root **测试通知要求 Android 8.0+**；Android 7 显示限制原因并保留 Root 检测。测试通知设置约 60 秒系统超时。

Root 是用户点击后触发的本地诊断入口。`uid=0`、通知服务接受提交、HyperOS 实际显示超级岛是三个不同的结果，不能互相替代。

## 本地开发

当前已用工具链：Flutter `3.50.1`、Dart `3.14.0`、Java `21`、AGP `9.3.2`、Gradle `9.5.0`。Android 交付包 `minSdk 24 / targetSdk 36`，仅 `arm64-v8a`。

```sh
git clone https://github.com/yanjie233/jide.git
cd jide
flutter pub get
flutter analyze
flutter test
flutter run
```

服务端测试使用 Python 3.13，和 Flutter 测试相互独立：

```sh
python3 -m venv .venv
.venv/bin/pip install -r server/requirements.txt pytest
.venv/bin/python -m pytest server/tests -q
```

Android 原生测试、Release 和 lint 的完整命令，以及 Web / iOS 构建，见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。GitHub Actions 配置见 [.github/workflows/build.yml](.github/workflows/build.yml)。

## 自托管连接

1. 按 [服务端说明](server/README.md) 准备配置、SQLite 目录和 HTTPS。
2. 登录管理页，生成一次性配对码。
3. App「设置 → 云端同步与 AI」填写 HTTPS 地址、设备名称与配对码，点击连接。
4. 按需配置服务器 AI 或 App 内 AI；未配置时本地录入仍可使用。

代码保留 IPv6 bootstrap 地址和公开信任证书，入口在 [lib/cloud_defaults.dart](lib/cloud_defaults.dart)。0.2.6 已核验默认地址的 TLS 链、主机名和真实异步 AI 调用，证据仅代表当时状态；新部署应填写自己的 HTTPS 地址。TLS 客户端保留系统根、证书链和主机名校验。

管理员密码、设备令牌、AI Key、数据库、TLS 私钥及 Android/iOS 签名材料均不属于源码。接手者需另行配置自己的测试环境。

## 验证范围与当前限制

0.2.6 当前验证为 Flutter 167 项、后端 89 项、原生 30 项通过，analyze 无问题；Release lint 结果和交付包信息见 [SELF-BUILD.md](SELF-BUILD.md)。真实 App TLS 客户端与 GLM 异步解析已核验，本轮证据位于 `docs/evidence/release-0.2.6/`。

0.2.5 交接的 [GitHub 云构建](https://github.com/yanjie233/jide/actions/runs/49049188827) 已全部通过：后端、Android/Web、iOS 未签名三个任务成功。实际构建提交、输出和产物哈希见 `docs/evidence/handoff/ci-build-success.json`。云端 APK 的 debug 签名与此前交付不同，保存在单独 CI 存档中，不能覆盖旧安装。

`0.2.5+7` 的已交付 APK 已在 Android 15 userdebug 模拟器覆盖安装并核对安装文件哈希；普通与特权入口测试通知在后台分别于 `60.91s` 和 `61.34s` 后消失。普通通知的焦点参数、应用内 stock su 拒绝提示、特权通知提交、清除和诊断复制已验证。详细记录见 [SELF-BUILD.md](SELF-BUILD.md)。

以下仍需继续处理或验证：

- HyperOS 真机上的超级岛呈现、Magisk / KernelSU 的应用授权、Android 7 真机行为。
- 厂商后台限制、长时间 WorkManager 调度、通知声音与震动偏好、小组件 Launcher 适配。
- 正式 Android 固定签名：当前 Release 沿用 debug signing；不同机器或 Actions 生成的证书可能无法覆盖安装已交付 APK。
- iOS 真机签名、权限与功能覆盖；当前没有 iOS Widget、ActivityKit、APNs 或小米云推送。
- Web 的浏览器 TLS / CORS / 存储与原生能力限制，不能按 Android 能力承诺。
- 后端当前只支持单个 uvicorn worker；AI 调度、扩容与运维需进一步审查。

截图是历史界面参考，部分文案可能早于当前版本。深度处理建议与可重复的验收步骤见 [AI_HANDOFF.md](AI_HANDOFF.md)。
