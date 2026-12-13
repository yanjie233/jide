# 项目协作说明

先读 `AI_HANDOFF.md`、`docs/ARCHITECTURE.md`、`docs/DEVELOPMENT.md` 和 `SELF-BUILD.md`。以下是项目约定，后续用户明确要求优先于本文。

- 主要交付 Android，中文界面，作者标记 `@ Yanjie233`，包名 `top.yanjie233.jide`。修改客户端行为后给出可安装 APK、版本、SHA-256 和真机验收边界。
- 本地先保存。云端或 AI 不可用不得丢失已录入任务；迟到 AI 不能覆盖编辑、完成或删除。
- 前台 / WorkManager 共用 Android SQLite；任何持久化与同步改动必须考虑跨 engine 竞争、重试、删除与冲突副本。
- 服务器地址与 token 必须匹配，配对期间暂停旧凭据出站。默认测试使用隔离数据；真实服务测试仅在获得测试地址与配对资料并明确授权后运行。
- Root 仅由手动按钮触发，不把用户文本拼入 shell，不改变系统安全策略。Root 授权、通知提交和 HyperOS 实际上岛分别报告。
- 测试通知最低 SDK26 门槛必须同时覆盖 UI、原生 handler 与独立 Root 入口；App 的最低 SDK 保持 24，除非用户另有要求。
- 密码、token、AI Key、个人数据库、私钥、keystore、描述文件不得提交。公开 bootstrap 证书可以提交。截图和报告也要检查凭据与个人数据。
- 版本在 `pubspec.yaml`，Gradle 从中读取；当前 Release 使用 debug signing。新机器签名不保证能覆盖旧 APK，禁止声称 CI 默认继承原签名。
- 测试与静态检查命令见 `docs/DEVELOPMENT.md`。不要把静态通过、mock 通过或模拟器通过说成真机 / 生产服务通过。
- 功能修复应有针对性回归；纯文档或打包操作按内容检查与实际打包验证，避免为低风险改动添加镜像实现的测试。
- 接手者更新 `SELF-BUILD.md` 和相关交接说明，历史证据保留日期和范围。没有本机的 `/root/...` 文件时使用 `docs/evidence/` 副本。
- 当前没有附源码许可证，不自行添加或推定授权。
