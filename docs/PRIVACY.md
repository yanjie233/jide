# Privacy and source handoff boundary

源码和完整 Release 资料可在仓库成员之间共享。管理员密码、API Key、设备 token、一次性配对码、浏览器会话、个人任务数据库、TLS 私钥、Android/iOS 签名材料不在版本控制中，也不应由后续 AI 添加。

`lib/cloud_defaults.dart` 的 PEM 是公开信任证书；不要将公开证书误当作私钥。现有默认地址属于历史部署，不承诺当前连通性。

本次密钥扫描使用 gitleaks 8.30.1，涵盖 Git 历史、当前已跟踪源码快照和展开的历史文本归档；扫描未发现密钥。这只说明这些扫描无命中，不是安全审计完成。已知逻辑缺陷见 `docs/KNOWN_ISSUES.md`。

可能含配对码的管理截图、完整设备 dumpsys/UI dump、Telegram 路由记录与生产操作脚本未加入交接。仓库保留经过检查的历史 App 截图、构建/测试日志和结构化摘要。

正式生产变更前应另行评估风险，使用一致性备份并获得部署授权。此交接不部署生产服务。
