# 可复制给其他 AI 的任务

下面内容可直接作为新的 AI 会话输入。请同时提供本仓库访问权限或完整 `jide-source-<version>.zip`，不要只发送 APK 或聊天摘要。

---

请接手「记得 Jide」项目，先阅读 README.md、AI_HANDOFF.md、AGENTS.md、docs/ARCHITECTURE.md、docs/DEVELOPMENT.md 和 SELF-BUILD.md，随后以实际源码和工具输出为依据进行深度审查与改进。

目标：本地任务不丢、同步冲突有保留、AI 可恢复且不覆盖用户操作、Android 提醒与后台行为可诊断，最终能给出可安装且可重复构建的 APK。作者标记 @ Yanjie233，包名 top.yanjie233.jide。当前客户端 0.2.6+8，服务端 0.2.3，同步协议 1。

请先完成：

1. 先读 docs/KNOWN_ISSUES.md，运行 tool/diagnostics/known_issues_test.dart；H001/H003/H004 通过仍表示错误存在，H002 已修复且断言正确行为。将尚存问题改成正确行为的回归并修复。建立可运行基线，执行 Flutter analyze/test、后端 pytest、Android 原生测试与 lint。解释无法执行的环境限制，不编造结果。
2. 按严重度提供带 file:line、触发条件、影响和建议的问题清单。重点检查持久化失败、跨 engine 合并、删除复活、配对竞态、凭据发错服务器、AI 超时但已接受、迟到结果、generation/保留期、SQLite 锁和恢复。
3. 审查后台 WorkManager、通知权限与渠道、小组件、重复任务和静默时段；区分短期模拟器测试和厂商真机长期行为。
4. 对 HyperOS / Root 按「应用授权 → 通知提交 → payload → SystemUI 实际显示」逐层排查。现有 Google userdebug 证据不等于 Magisk / KernelSU 授权或小米超级岛成功。
5. 检查单 worker 后端的 AI 调度、cookie/CSRF、输入大小、上游地址、数据库备份恢复、可维护性与签名/CI。不要擅自把私有单用户服务改成不兼容多租户系统。

确认问题后做范围明确的修复并增加有意义的回归。不要无依据重写整个工程，不顺手升级工具链，不删除现有功能来使测试通过。保留离线录入、原 ID 更新、冲突副本、Android 7 的测试通知限制和可复制诊断。

提交结果包括：已发现和已修复的问题、测试命令及真实输出摘要、可安装 APK 的包名/版本/字节数/SHA-256、已验证和未验证的设备范围、更新后的交接文档。当前 Release 默认 debug signing，新机器可能无法覆盖旧安装，需明确说明或安全配置固定签名。若只做文档分析，不要声称已经生成了新 APK。

不得把生产凭据、个人数据库或签名私钥提交 Git，也不要为了测试关闭 TLS、修改 SELinux 或绕开 Root 管理器授权。真实生产服务操作需另行获得明确授权并先备份。

---
