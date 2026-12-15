# 安全反馈与支持范围

当前维护版本 0.2.9-beta.1。项目处于测试阶段，未完成外部安全审计，没有固定补丁时限或漏洞奖励承诺。

## 报告漏洞

若仓库启用了 GitHub Private Vulnerability Reporting，请从 Security 页私下报告；否则使用你已有的维护者私有联系渠道。不要在公开 Issue / PR 提交可利用细节、真实密码、token、AI Key、数据库或私钥。提供受影响版本、复现条件、最小脱敏示例和影响。

## 部署边界

服务端是本人多设备共享空间，没有多人隔离。HTTPS 使用系统可信证书；数据库和备份含任务、AI 配置及会话，没有透明加密或端到端任务加密。AI 输入会发送给你配置的提供商。

生产使用单 worker / 单实例，限制目录与备份权限。Android 测试包使用 debug signing，iOS 附件未签名，正式分发需单独配置受控签名。自托管使用者负责服务器、备份、TLS 和访问控制。

运维见 [部署指南](docs/SERVER_DEPLOYMENT.md)，业务问题见 [已知问题](docs/KNOWN_ISSUES.md)。
