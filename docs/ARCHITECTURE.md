# 架构与数据流

Jide 由 Flutter 客户端、Android 插件、iOS 原生界面桥和可选 Python 服务组成。离线任务无需服务器，同步和 AI 由用户主动配置。

## 目录与启动

`lib/` 是任务、页面、同步和提醒；`android/` 包含桌面组件与原生桥；`ios/` 包含原生玻璃；`packages/jide_island/` 是小米通知 / Root 诊断插件。`shaders/`、`assets/` 保存折射与资源，`server/` 包含 API、管理页及部署模板。`test/`、`tool/`、`.github/workflows/` 保存回归、打包与 CI。

`main()` 加载 TaskStore、初始化本地提醒与 CloudController，再启动页面及 Android 后台检查。`domain.dart` 保存领域规则，`design.dart` / `agenda.dart` 组织视觉与快录。

## 本地持久化

Android 使用 SQLite `jide-state.db`：state 保存任务、设置、syncMeta 与诊断 JSON，ai_jobs 保存待处理 AI，leases 限制跨 engine 并行请求。保存采用 base / next / current 三方合并，按任务 ID 保护删除与并发修改。旧 SharedPreferences 会迁移；其他平台目前仍用 SharedPreferences 路径。

设备 token 和手机 AI Key 使用 SecretVault / 平台安全存储，JSON 导出不含凭据。合并仍有 [已知问题](KNOWN_ISSUES.md)，不能把当前实现当成完全解决并发。

## 快录与 AI

1. 本地解析并保存一条任务，网络失败不撤销记录。
2. 服务器模式持久化稳定 request_id、原任务 ID、来源与 fingerprint。
3. POST /api/ai/jobs 返回 202，前台约每 2 秒轮询，Android 后台按系统调度。
4. 服务端和客户端分别校验字段与日期；仅更新仍待处理且来源、fingerprint 相符的原任务。
5. 编辑、完成、删除后拒绝迟到覆盖，重试复用编号。

手机直接 AI 模式使用 OpenAI 兼容请求，独立于服务端作业。失败保留本地任务。

## 同步协议 1

一次性配对码换取设备 Bearer token。POST /api/sync 接收 cursor 和 changes，每条带 ID、base_rev、deleted、data。服务端事务检查 revision、递增全局 cursor，返回 items 与 conflicts；删除使用 tombstone，客户端保留冲突副本。

所有设备共享同一份个人任务空间。AI 作业仅对提交设备可读，不代表任务空间按设备隔离。

## 平台集成

Android WorkManager 在独立 engine 加载状态、检查 AI、同步、更新提醒及小组件。最短 15 分钟且需网络，时间由系统决定。LocalReminderService 管理授权与计划，HomeWidget 快照交给 RemoteViews 展示。

小米插件包含资格策略、焦点 payload、刷新、详情和诊断；Root 使用固定命令、超时与输出限制。App 最低 API 24，测试通知 API 26 起。Root、通知提交、厂商显示独立验证。

iOS 26 经平台通道使用 UIGlassEffect / UITabBar，旧系统兼容。Android 12 起尝试 Glasmio 移植的 Shader Filter，失败回退模糊与高光，见 [第三方声明](../THIRD_PARTY_NOTICES.md)。iOS 暂无 Widget、ActivityKit、APNs 和 Android 后台能力对等实现。Web 用于界面预览。

## 服务端

server.app:production_app 从 JIDE_CONFIG / JIDE_DB 读取私有 JSON 和 SQLite；create_app 支持测试注入。表包括 meta、tasks、devices、pairing、sessions、config、logs、ai_jobs。

管理员密码使用 scrypt，cookie 为 Secure / HttpOnly / SameSite Strict，管理写请求检查 CSRF 与来源。设备 token 和配对码存摘要，AI Key 与任务存受权限保护的数据库，没有透明加密或端到端任务加密。

异步 AI 用并发 3 的进程内 semaphore、活动集合和持久化 generation。启动恢复待执行工作，作业保留约 7 天，终态清除请求。必须单 worker / 单实例，扩容前需设计跨进程执行归属。

推荐 Nginx 443 HTTPS → 127.0.0.1:44112，systemd 无登录用户。运维见 [SERVER_DEPLOYMENT.md](SERVER_DEPLOYMENT.md)。
