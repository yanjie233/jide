# Privacy and source handoff boundary

源码和完整 Release 资料可在仓库成员之间共享。管理员密码、API Key、设备 token、一次性配对码、浏览器会话、个人任务数据库、TLS 私钥、Android/iOS 签名材料不在版本控制中，也不应由后续 AI 添加。

`lib/cloud_defaults.dart` 的 PEM 是公开信任证书；不要将公开证书误当作私钥。0.2.6 已验证新默认 IPv6 地址的 TLS 链与主机名及真实解析调用，见 `docs/evidence/release-0.2.6/`；连通性核验仅代表当时状态。

0.2.5 交接时使用 gitleaks 8.30.1 扫描 Git 历史、当时已跟踪源码快照和展开的历史文本归档，未发现密钥。0.2.6 再次扫描已跟踪及未忽略新文件组成的源码快照，结果见 `docs/evidence/release-0.2.6/secrets-scan.json`。这些扫描无命中不等于安全审计完成。已知逻辑缺陷见 `docs/KNOWN_ISSUES.md`。

可能含配对码的管理截图、完整设备 dumpsys/UI dump、Telegram 路由记录与生产操作脚本未加入交接。仓库保留经过检查的历史 App 截图、构建/测试日志和结构化摘要。

正式生产变更前应使用一致性备份并获得部署授权。0.2.5 文档交接没有部署；0.2.6 按本轮功能请求在一致性备份后更新后端与管理页，真实测试仅用自建隔离设备，随后撤销；未将凭据或个人数据库加入交付。
