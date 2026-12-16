# 贡献指南

自有源码使用 [GPL-3.0-only](LICENSE)，仓库已公开。欢迎 Fork 后提交 Pull Request，或通过 Issue 报告问题、提出功能建议。先阅读 [架构](docs/ARCHITECTURE.md)、[开发](docs/DEVELOPMENT.md)、[已知问题](docs/KNOWN_ISSUES.md) 和 [AI 接手说明](AI_HANDOFF.md)。

## 报告问题

附版本、平台与系统、具体按钮及操作、预期与实际结果。优先使用应用内脱敏诊断，截图遮挡任务、配对码和地址。漏洞使用 [安全反馈渠道](SECURITY.md)，不在普通 Issue 粘贴凭据。

## 提交修改

先 Fork 仓库，再从最新的 `main` 新建工作分支；维护者可直接在仓库内创建分支。一次 PR 解决一个可描述的问题。保留本地先保存、迟到 AI 拒绝、来源绑定与冲突副本。行为变更添加必要回归，文档修改检查链接和命令，不顺手升级工具链或改签名。

运行相关 Flutter、Python、Android 原生检查，在 PR 说明触发、最终行为、真实结果及未测平台。提交前执行 python3 tool/check_repository.py、git diff --check 和敏感信息扫描。完整命令见开发文档。

新增第三方代码先核实许可并更新 NOTICE / THIRD_PARTY_NOTICES.md。贡献按项目许可提供，无需交出个人签名材料或生产权限。数据库、密码、token、Key、私钥及描述文件不得提交，测试使用合成数据。
