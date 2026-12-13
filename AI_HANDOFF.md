# 给后续 AI 的项目交接

本文对应客户端 `0.2.6+8`、服务端健康版本 `0.2.3`、同步协议 `1`，整理于 2026-12-13。0.2.6 的输入、中文时间解析、GLM 兼容、提示词编辑和超级岛汇总变更见 README 及 `SELF-BUILD.md`；旧版本证据只证明记录时的环境。

## 1. 用户希望你完成什么

用户希望把整个项目交给其他 AI 进行深度处理。此次交接没有指定必须换框架、重做 UI 或新增某项功能。建议先建立可运行基线，审查数据可靠性和系统集成，再按证据提出并实施改进；不要将本文建议误认为已经完成或新增的明确需求。

产品定位是中文个人任务与催办工具，核心体验是：快速记下任务，离线不丢，及时提醒，可在自己的设备间同步，AI 失败也可以继续使用。作者和界面版权行使用 `@ Yanjie233`，包名 `top.yanjie233.jide`。

用户通常在手机实测后反馈具体按钮或闪退位置。修改客户端行为时应交付可安装 APK，附简短变化、版本、哈希和未验证范围；保留应用内可复制诊断，避免要求用户自己翻系统日志。

## 2. 从哪里开始读

1. [README.md](README.md)：功能与限制概览。
2. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)：模块与数据路径。
3. [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)：当前可复现命令与工具链。
4. [SELF-BUILD.md](SELF-BUILD.md) 和 [docs/evidence/README.md](docs/evidence/README.md)：已验证与尚未验证的边界。
5. [server/README.md](server/README.md)：后端配置、接口和运行约束。
6. [docs/AI_REVIEW_PROMPT.md](docs/AI_REVIEW_PROMPT.md)：可直接作为新会话的任务输入。

Git 默认分支用于交接完整状态。旧 `feat/cloud-sync-ai` 分支和 PR #1 记录云同步早期工作；不要只取旧分支、旧 APK 或 `0.1.0` 源码压缩包来做当前基线。

## 3. 关键代码入口

- `lib/main.dart`：初始化、任务主界面、生命周期、前台刷新。
- `lib/domain.dart`：任务 / 设置 / TaskStore、本地解析、重复规则、保存与迁移。
- `lib/state_repository.dart`：Android SQLite 状态与 AI 作业、跨 engine 合并、带到期时间的 lease。
- `lib/cloud_controller.dart`：配对、安全凭据、同步、AI 录入、待处理作业轮询。
- `lib/sync_engine.dart`：revision、cursor、冲突副本、删除传播。
- `lib/ai_parser.dart`、`lib/async_ai_jobs.dart`：AI 响应校验、fingerprint 保护和更新原任务。
- `lib/android_background.dart`：WorkManager 入口、后台加载 / 同步 / AI 轮询和小组件快照。
- `lib/local_reminders.dart`、`lib/reminder_planner.dart`：权限、提醒计划、通知服务及超级岛同步。
- `lib/settings_page.dart`、`lib/connection_page.dart`、`lib/island_page.dart`：用户配置与诊断。
- `android/app/src/main/kotlin/top/yanjie233/jide/`：系统设置 / 桌面组件原生桥与 `JideWidgetProvider`。
- `packages/jide_island/`：本地 Flutter Android 插件，自动注册至主 engine 与 WorkManager engine。
- `server/app.py`：FastAPI 认证、同步、SQLite、持久化 AI 作业、提示词配置、响应兼容与脱敏诊断。
- `server/static/`：不依赖外部 CDN 的管理页面。
- `server/tests/`、`test/`、插件 `android/src/test/`：后端、Flutter 与原生测试。

## 4. 不可破坏的行为

- 每次快录先本地保存；AI 网络失败不能让已录入任务丢失，重试不能重复创建任务。
- AI 结果只更新原任务 ID。任务已编辑、完成、删除或作业来源已切换时，拒绝迟到覆盖。
- 前台 engine、后台 engine、远端同步可并行。删除不能被旧状态复活，保存失败要保留待重试内容。
- 同步冲突保留用户修改，不能仅为了让 cursor 前进丢掉任务。cursor 与记录 revision 需要对应同一响应。
- 每次出站请求都必须使用与目标服务器相匹配的凭据，配对或切换地址期间不能把旧 token 发给新站点。
- Android 7 允许启动 App 和检测 Root，但普通及 Root 测试通知在 UI、原生 handler、独立 Root entry 三处要求 SDK>=26。
- Root 仅由用户点击触发；固定 shell 不接收用户任务文本、Key 或服务器输入。保留超时、输出限长、拒绝与失败说明。
- 通知提交成功不能当成 HyperOS 焦点白名单获批或超级岛已经显示。
- 本地 JSON 备份不含凭据；令牌和 App AI Key 留在平台安全存储。私密数据库、管理员密码、证书私钥和 keystore 不进入 Git 或源码包。

## 5. 建议优先深入处理的事项

### 已复现且未修复的缺陷优先

0.2.5 交接复审并复现四项缺陷。0.2.6 已修复 `JIDE-H002`：空 AI 轮询及没有变化的运行中作业不再回调主页重建提醒。仍待修复的是 `JIDE-H001` 同步游标显式重置被三方合并撤销、`JIDE-H003` 后台 reload 后旧 Task 引用操作未写入当前任务、`JIDE-H004` 删除任务时旧操作日志被合并回来。

详细触发条件、影响和建议见 [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)。`flutter test tool/diagnostics/known_issues_test.dart --reporter expanded` 中 H001/H003/H004 仍断言错误行为，H002 已断言零回调；默认 `test/cloud_controller_test.dart` 同时覆盖 H002 正确行为。不要把历史错误行为复现通过当成修复通过。

### 数据可靠性与并发

检查 SQLite JSON 状态、AI jobs 和 lease 的事务边界；前台编辑与后台同步相交时的三方合并；持久化失败与进程被杀后的恢复；AI 提交超时但服务器已接受、终态过期与 generation 复用的情况。扩展测试应覆盖可观察的失败结果，不要只复制实现细节。

### HyperOS 与 Root 真机链路

当前证据仅覆盖 Google Android 15 userdebug 模拟器。应用内 stock su 被拒绝的提示已经验证；允许 shell/root 调用的 `app_process` 入口也已验证。**这不等于 Magisk / KernelSU 已给应用授权。**

接下来需要 HyperOS 设备版本、ROM、通知权限、焦点 provider 返回值、Root 管理器授权、实际截图和应用内诊断。区分：Root 检测 → 通知服务接受 → payload 在活动通知中存在 → SystemUI 实际渲染。不要通过改 SELinux、绕开用户授权或取消 TLS 校验来制造成功结果。

### 后台、通知与桌面组件

验证 Doze、重启、系统强制停止、断网重连、夜间静默、权限拒绝后再授权；Launcher 小组件添加 / 刷新 / 点击；声音和震动偏好尚未逐项映射到通知渠道。15 分钟是 WorkManager 最短周期，没有固定时刻送达承诺。

### 构建与签名

当前 Android release 用 debug signing；本机已交付 APK 证书一致，但全新 Actions runner 会产生另一份证书。正式发布应通过仓库 Secrets 注入固定签名，并维护 versionCode。不要把私钥提交到仓库。

打包配置显式排除 x86 / x86_64 / armeabi-v7a 的依赖 JNI，当前只承诺 arm64；如果添加模拟器或其他 ABI，必须同时调整 AOT 与所有 JNI 并验包。`target-platform` 单个参数不足以证明最终 APK ABI 正确。

### 后端运维与安全

当前是一人多设备空间，单 uvicorn worker、SQLite 和进程内 AI 调度索引；多 worker 或多实例不是已支持形态。核查请求大小限制、上游出站地址策略、AI 排队 / 到期清理、数据库锁、备份恢复与 cookie / CSRF 边界。新增多人支持应先设计数据所有权，不能只加一个登录页。

### 可维护性与跨平台

`domain.dart`、`main.dart` 和 `server/app.py` 承担较多职责，适合先建立行为测试后逐步拆分。iOS 只有工程与未签名构建路径，Web 的原生功能为受限或降级路径；先明确目标再承诺功能对等。项目暂未附源码许可证；不要擅自选择 MIT/GPL 或修改归属。

## 6. 证据与测试口径

`0.2.5+7` 历史构建记录：67 项 Flutter 全量回归通过；随后补充 SDK26 页面边界，岛模块定向 5 项通过；原生 9 项通过；lint 0 errors / 18 warnings。交接时新增执行的全量结果以 `docs/evidence/handoff/` 为准。

本次 0.2.5 历史 GitHub 云构建 [run 49049188827](https://github.com/yanjie233/jide/actions/runs/49049188827) 的 backend、android-web、ios-unsigned 已全部成功，实际构建提交与日志见 `docs/evidence/handoff/ci-build-success.*`。后续只补交接文档与证据；CI APK 使用不同 debug 证书，未做安装或启动验收，不能覆盖此前交付 APK。该 CI 对应旧版，四项业务缺陷在当时均未修复；0.2.6 的修复和验证结果须看本版证据。

Android 15 模拟器安装路径 APK 哈希与交付包一致；普通 / 特权入口通知在后台于 60.91s / 61.34s 后消失。Android 7 真机、HyperOS 可见超级岛、Magisk / KernelSU 授权和长时间后台行为均没有因此得到验证。

真实公网云端与 AI 往返的 0.2.3 历史验收在 `artifacts/jide-cloud-acceptance.json`。0.2.6 本轮已在一致性备份后部署后端 0.2.3 与管理页，并用实际 App TLS 客户端核验新 IPv6、真实 GLM 异步解析：“一个小时后提醒我买早餐”返回“买早餐”且 due=now+1小时；专用设备随后撤销。隔离测试和真实服务测试须分开记录，证据见 `docs/evidence/release-0.2.6/`。

原始报告中 `/root/...` 是当时机器的路径，已复制到仓库的相关日志在 `docs/evidence/`。没有复制完整聊天历史、服务器数据库、个人任务或运行凭据。

## 7. 私有材料与部署现状

- `lib/cloud_defaults.dart` 的 IPv6 地址和 PEM 是既有 bootstrap 端点与**公开**信任证书；它们不是登录凭据，服务可用性另行核验。
- App 支持自定义 HTTPS 地址；管理员密码、配对码和上游 Key 由使用者配置。
- 历史服务器布局：systemd `jide-cloud`，nginx HTTPS `44111` → `127.0.0.1:44112`；模板位于 `server/deploy/`。
- 数据库含任务、设备、会话、AI 配置和 AI 请求；应使用 SQLite backup API，不要仅拷贝正在写入的主文件。
- Android debug keystore 与 iOS 签名材料没有上传；要延续旧安装签名，需由持有者通过安全渠道配置，不能从公有证书指纹恢复。

## 8. 推荐交付格式

先给出有 file:line 证据的问题清单与风险，再做能独立验证的修改。每次改动说明：问题触发条件、改变后的行为、测试命令和真实结果、真机未验证项。客户端行为变化需要可安装 APK；仅文档整理不必无意义重编。

可直接使用 [docs/AI_REVIEW_PROMPT.md](docs/AI_REVIEW_PROMPT.md) 开始下一轮。
