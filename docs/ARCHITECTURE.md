# 架构与数据流

## 客户端启动与职责

`main()` 依次加载 TaskStore、初始化本地提醒、同步提醒计划、初始化 CloudController，再启动 Flutter 页面与 Android 后台轮询。主页面负责前台生命周期、录入、导航和用户反馈；设置与连接页负责配置及诊断。

代码入口：`lib/main.dart`、`lib/domain.dart`、`lib/cloud_controller.dart`、`lib/local_reminders.dart`。

## 持久化

Android 使用 `StateRepository` 的 SQLite 数据库 `jide-state.db`：

- `state`：任务、设置、syncMeta、诊断等 JSON 状态，单行保存。
- `ai_jobs`：待处理云端 AI 作业。
- `leases`：带 owner 和 expires 的同步 lease，跨 Flutter engine 限制并行云请求。

状态保存是 base / next / current 三方合并。任务按 ID 合并，保护删除和迟到 AI，普通并发编辑保留冲突副本。cursor 与 records 需要保持对应。Android 从旧 SharedPreferences 迁移；其他平台仍使用 SharedPreferences 路径。凭据通过 `SecretVault` / `FlutterSecureStorage` 保存，JSON 备份不带凭据。

入口：`lib/state_repository.dart`、`TaskStore`、`DeviceSecretVault`。数据库结构与迁移以代码为准，本文不是独立 schema 定义。

## 快录与异步 AI

1. 一句话先由本地规则解析并持久化为一条任务。
2. 使用服务器 AI 时，为这条任务保存稳定 `request_id`、原任务 ID、服务器与 fingerprint。
3. 向 `POST /api/ai/jobs` 提交，服务器以 202 接受并持久化请求。
4. 前台约每 2 秒或后台调度时轮询 `GET /api/ai/jobs/{id}`。
5. 结果经过严格字段 / 日期检查；只有原任务仍待处理且 fingerprint 匹配才更新同一任务。
6. 重试复用编号；切换服务器时按来源筛选；用户编辑 / 完成 / 删除后不应用迟到结果。

App 内直接 AI 使用 OpenAI 兼容 HTTP 调用，与服务器持久化作业是不同路径。两条路径都必须保留失败时的本地任务。

入口：`cloud_controller.dart`、`ai_parser.dart`、`async_ai_jobs.dart`。

## 同步协议 1

设备配对返回独立 Bearer token。任务操作通过 `POST /api/sync` 发送 cursor 和 changes；每条变更带 ID、base_rev、deleted 和 data。服务器事务中检查 revision，递增全局 cursor，返回 items 与 conflicts；删除使用 tombstone。客户端按响应合并，冲突保留副本。

服务器没有多人账号模型，全部未撤销设备访问同一份个人任务空间。不要把设备 token 隔离的 AI 作业读取误写成整个任务空间按设备隔离。

入口：`lib/sync_engine.dart`、`CloudController.sync()`、`server/app.py` 的 `/api/sync`。

## Android 后台、提醒、小组件

`jideBackgroundDispatcher` 由 WorkManager 调用。独立 engine 加载持久化状态及凭据，轮询 AI、同步、重读状态、更新提醒和小组件，记录后台检查时间。最短 15 分钟且需网络，执行时间由系统决定。

`LocalReminderService` 管理通知权限和本地计划；`reminder_planner.dart` 是时间 / 静默 / 催办规则。桌面组件使用 HomeWidget 保存的快照与原生 RemoteViews，入口为 `JideWidgetProvider.kt`。`MainActivity.kt` 负责系统状态、设置入口与桌面固定组件请求。

## 小米焦点 / 超级岛插件

`packages/jide_island` 是本地插件，MethodChannel 为 `jide/island`，注册到前台和 WorkManager engine。Dart 传入经过序列化的任务快照，原生保存快照并选择临近截止任务；系统确认焦点权限后才自动发送。

- `IslandPolicy`：任务资格、优先级、时间窗口。
- `IslandPayload`：`miui.focus.param` / `miui.focus.pics`，使用公开 baseInfo 的两行预览和 hintInfo.actionInfo 的查看全部入口。
- `IslandPresentation`：完整资格列表、单任务标题 / 多任务数量、带时刻详情、覆盖全部任务的刷新签名。
- `IslandSnapshot`、`IslandDetailsActivity`：共享筛选与最新快照，非导出详情页可滚动查看全部；系统通知用 InboxStyle，含操作按钮时预览最多 6 项并明确总数。
- `IslandEngine`：能力检测、通知、刷新 alarm、诊断、固定 su 命令。
- `RootIdentity`：Root 检测输出校验。
- `RootIslandEntry`：经本地 app_process 调用通知服务的独立入口。

手动测试与自动任务通知不同：测试 SDK>=26 且约 60 秒到期；自动任务遵守通知开关、静默、任务规则与系统焦点能力。Root 路径不代表焦点白名单绕过，也不能保证 SystemUI 渲染。界面提供复制诊断供真机反馈。

## 后端

FastAPI + SQLite + 同源静态管理页。`production_app()` 从 `JIDE_CONFIG` 和 `JIDE_DB` 读取配置；`create_app()` 支持测试注入。表包括 meta、tasks、devices、pairing、sessions、config、logs、ai_jobs。

管理员 scrypt 密码哈希；Secure / HttpOnly / SameSite Strict cookie；写管理接口检查 CSRF / 来源。设备 token 与一次性配对码在服务器保存哈希。AI Key 与任务、会话等存在受权限保护的数据库中，数据库本身没有在此实现透明加密。

异步 AI 使用进程内 semaphore（并发 3）与活动任务集合配合 SQLite 持久化及 generation 防止迟到写回；请求 / 结果保留 7 天，终态清除原始请求。当前必须单 worker；扩容前需要重新设计执行所有权。

部署模板：systemd `jide-cloud`，uvicorn 回环 44112，nginx HTTPS 44111。TLS、用户、目录权限由部署者配置。生产变更、迁移和恢复前先做一致性备份。

## 平台边界

Android 为当前主要验证平台；iOS 有工程与未签名构建路径，尚缺匹配签名和真机覆盖。Web 可编译与预览，网络受浏览器证书与 CORS 约束；Android SQLite / WorkManager / RemoteViews / 小米插件能力没有跨平台对等实现。
