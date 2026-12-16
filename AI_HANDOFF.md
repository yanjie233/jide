# 开发者与 AI 接手说明

当前客户端 `0.2.9-beta.1+11`、服务端 `0.2.9-beta.1`、同步协议 `1`。自有源码采用 GPL-3.0-only，仓库已公开。开发从默认分支 `main` 开始，历史 Release 的源码与附件以对应标签和 manifest 为准。

## 阅读顺序

先读 [README](README.md)、[架构](docs/ARCHITECTURE.md)、[开发与构建](docs/DEVELOPMENT.md)、[已知问题](docs/KNOWN_ISSUES.md) 和 [验证记录](SELF-BUILD.md)。服务端运维使用 [独立部署指南](docs/SERVER_DEPLOYMENT.md)。AGENTS.md 的历史“尚无许可证”和 bootstrap 描述已过时，当前授权以 LICENSE 和维护者明确决定为准。

## 代码入口

- `lib/main.dart`：启动、生命周期和任务页面；`design.dart` / `agenda.dart`：主题与快录。
- `domain.dart` / `state_repository.dart`：任务规则、SQLite、迁移、三方合并和跨 engine lease。
- `cloud_controller.dart` / `sync_engine.dart`：来源绑定、配对、同步、冲突及删除。
- `ai_parser.dart` / `async_ai_jobs.dart`：严格校验、稳定请求 ID、fingerprint 和迟到结果保护。
- `local_reminders.dart` / `reminder_planner.dart` / `android_background.dart`：本地提醒、后台与小组件。
- `packages/jide_island/`：Android 小米焦点通知与手动 Root 诊断。
- `android_glass.dart` / `shaders/`：Glasmio 移植；`ios/Runner/GlassViews.swift`：iOS 26 原生玻璃。
- `server/app.py`：认证、同步与 AI；`server/manage.py`：私有配置初始化和 SQLite 在线备份。
- `server/static/`、`server/deploy/`、`.github/workflows/`：管理页、部署模板与云构建。

## 不可破坏的行为

快录先本地保存；失败不能丢任务，重试不能重复创建。AI 结果只更新来源及 fingerprint 相符的原任务；编辑、完成、删除后拒绝迟到覆盖。三方合并需考虑前后台并发、删除与冲突，凭据只发送到对应来源。发行版没有个人服务器地址或额外信任证书。

Root 仅由按钮触发，不拼接用户输入，不改系统安全策略。Root 检测、通知接受与 HyperOS 实际呈现分别验收。iOS 没有 Android 的小组件、WorkManager、小米或 Root 能力。

服务端只有一个个人共享空间，必须单 worker / 实例。数据库含任务、AI Key 和会话，保护权限及备份，不能误写成端到端加密或多人隔离。

## 优先事项

H001 / H003 / H004 仍待修复。本轮开源整理没有扩展这些业务修改。先重现并添加针对性回归，再修改实现；缺陷复现通过不是修复通过。继续覆盖厂商后台、Launcher、通知声音 / 振动及 iOS 真机安装。

Android 测试包使用 debug signing，不同机器证书可能不同；iOS 没有 Apple 签名配置。旧安装使用自签名服务时需迁到可信 HTTPS 并重新配对，升级前备份。

## 仓库资料

[文档索引](docs/README.md) 和 [工具索引](tool/README.md) 负责导航；历史摘要按版本保存在 `docs/evidence/`，旧交付说明在 `docs/history/`。`artifacts/` 仅作本地输出，截图须确认数据来源后才可发布。目录与文档维护不移动既有版本标签或替换已发布附件。

## 交付

交付真实构建、版本、来源提交、SHA-256、签名状态及未验证范围。客户端修改应提供可安装 APK，保留应用内可复制诊断。生产服务变更需单独授权，Release 不自动部署。源码包包含完整客户端、插件、资源、服务端与构建脚本，不含凭据、个人数据或签名私钥。
