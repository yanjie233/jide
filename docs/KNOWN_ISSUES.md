# 当前已知缺陷 · 0.2.6

整理于 2026-12-13。0.2.5 交接时独立复审并复现四项缺陷；0.2.6 已修复其中 JIDE-H002 的空 AI 轮询触发提醒重建，默认回归见 `test/cloud_controller_test.dart`。JIDE-H001/H003/H004 仍为已知问题，不将本轮输入、解析和岛展示修复等同于这些问题已解决。

审查摘要：[`evidence/handoff/source-review.json`](evidence/handoff/source-review.json)。

## 可重复诊断

```sh
flutter test tool/diagnostics/known_issues_test.dart --reporter expanded
```

脚本在 `tool/diagnostics/`，不进入默认 `flutter test` 目录。H001/H003/H004 仍断言错误行为，三项通过表示复现成功；H002 已改为断言三次空轮询产生零回调，正确行为也纳入默认回归。历史四项复现日志：[`evidence/handoff/known-issues-reproduction.log`](evidence/handoff/known-issues-reproduction.log)。未将规划函数模拟等同于手机通知实测。

## JIDE-H001 · P1 · 换服务器后旧同步游标回流

位置：`lib/state_repository.dart:189`；触发入口 `lib/cloud_controller.dart:248`（换服务器配对）和 `:267`（断开连接）。

三方合并总是优先 current 中更大的 cursor，导致明确清空的 syncMeta 被旧 cursor / records / lastSync 恢复。诊断中旧 cursor=17，改为新服务器并设 syncMeta={} 后仍返回 cursor=17。新服务 cursor 较小时可能报 409，断开再配对仍未真正重置。

后续处理应明确同步状态所属服务器或 epoch，区分同服务器正常版本前进与显式重置，并覆盖另一 engine 的迟到保存。不要简单删除所有并发保护。

## JIDE-H002 · 已修复空 AI 轮询触发提醒重建

0.2.6 中，空队列及尚在处理的 AI 作业不再无条件触发 CloudController 回调；只有应用结果或需要展示新反馈时通知界面。`test/cloud_controller_test.dart` 验证三次空轮询为零回调，既有识别完成、失败和重试回归同时保留。历史缺陷与原复现如下。

位置：`lib/cloud_controller.dart:582`、`lib/main.dart:189`、`lib/local_reminders.dart:236`、`lib/reminder_planner.dart:83`。

pollAiJobs 空队列提前 return 后仍执行 finally 的 notifyListeners；前台每两秒调用。cloud status= synced 时主页会触发 synchronize，先取消待发通知，再把逾期提醒安排到 now+5s。模拟第0/2/4秒重建，首条时间依次变成第5/7/9秒。

诊断证实三次空队列调用产生三次满足主页条件的回调，并调用真实规划函数得到上述漂移；**未声称已经观察到手机通知被延迟**。后续应按实际任务 / 计划变化重建，消除空轮询副作用，再作系统通知实测。

## JIDE-H003 · P2 · 后台更新后旧任务引用的操作未生效

位置：`lib/domain.dart:415`（reload/_apply 替换对象）、`:608`（settle）、`:669`（snooze）。

用户已打开的对话框或延迟操作捕获了 Task 对象；另一 engine 修改同一任务并 reload 后，当前列表持有新对象。对旧对象执行 settle 会把旧对象变成 done，但当前及持久化仍是 pending，可能显示成功却未完成。

诊断运行 TaskStore 实际 load / persist / reload / settle，仅将数据库适配为内存。后续可按 ID 解析当前任务、对已删除任务拒绝操作，并覆盖取消、完成、稍后提醒与对话框并发更新。

## JIDE-H004 · P2 · 彻底删除后旧日志复活

位置：`lib/state_repository.dart:198`；删除日志入口 `lib/domain.dart:627`。

日志合并只加 next 中的新日志，再保留 current 的全部日志，未应用删除。彻底删除任务后 tasks 已空，标题相关旧日志仍被恢复，与界面的“彻底删除任务和操作记录”不符。

后续应明确定义日志删除的合并语义，并保留另一 engine 同时产生的无关新日志，避免粗暴覆盖导致丢失。

## 非阻塞的继续审查项

- `server/app.py:546`：AI 恢复依赖单进程 active 集合；当前部署单 worker，扩容前需要跨进程执行所有权。
- `android/app/build.gradle.kts:44`：固定排除非 arm64 JNI，而目标映射仍接受其他 ABI。当前只承诺 arm64；后续应显式限制或按目标生成排除规则。

更多真机、后台和签名限制见 [`../AI_HANDOFF.md`](../AI_HANDOFF.md)。
