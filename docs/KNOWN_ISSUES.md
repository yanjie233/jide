# 已知问题与验证限制

适用于 0.2.9-beta.1。本轮整理开源结构，保留下列业务缺陷。换服务器、恢复旧库和并发编辑前先导出备份。

## H001 · 同步重置被旧状态合并回来

state_repository.dart 的三方合并优先较大 cursor。切换服务器、断开或重配对时，清空的 syncMeta 可能恢复旧 cursor / records，导致新服务器 cursor 较小时出现 409，简单重配对未必解决。

后续需将同步状态绑定来源或 epoch，区分正常前进与显式重置，并覆盖另一 engine 的迟到保存。不要未备份就删数据。

## H003 · 后台更新后旧任务引用的操作可能失效

详情或对话框捕获 Task 后，另一 engine 修改并 reload，当前列表可能换成新对象。旧回调上的完成 / 稍后操作可能只改变旧对象，当前及持久化状态不变。

入口在 domain.dart 的 reload、settle、snooze。后续按 ID 解析当前任务并拒绝已删除对象，测试并发完成、取消、稍后和对话框。保留未变化对象引用的回归不覆盖全部场景。

## H004 · 彻底删除后的旧日志回流

state_repository.dart 日志合并保留 current 的记录，未完整应用删除语义。任务已删除，包含标题的旧记录可能恢复，与界面“删除任务和记录”不符。需定义并发日志删除且保留无关新记录。

## H002 · 空 AI 轮询重建提醒已修复

0.2.6 起空队列与未变化作业不再无条件通知主页。默认 cloud_controller_test.dart 验证三次空轮询零回调。规划模拟不是实际通知延迟证据。

## 复现

```sh
CI=true flutter test tool/diagnostics/known_issues_test.dart --reporter expanded
```

H001 / H003 / H004 的测试断言已观察到的错误行为，通过表示复现成功，不是修复成功。H002 断言正确行为，脚本不在默认 test/ 中。

## 其他限制

- Android 只交付 ARM64；测试签名，云构建与本机证书可能不同。
- HyperOS 上岛、Magisk / KernelSU 应用授权、Android 7 真机和长期后台缺覆盖。
- 玻璃折射取决于系统及 Shader Filter，软件模拟器不等于真机 GPU。
- iOS 未签名，无真实 iPhone / iPad 安装记录；没有 Widget、ActivityKit、APNs。
- 服务端单 worker / 单实例，无多人隔离、数据库透明加密或任务端到端加密。
- Python 测试依赖存在 Starlette / HTTPX 弃用警告，按真实输出记录。

见 [验证记录](../SELF-BUILD.md) 和 [部署说明](SERVER_DEPLOYMENT.md)。
