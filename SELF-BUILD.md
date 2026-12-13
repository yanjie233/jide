# 当前交付与验收

整理日期：2026-12-13。客户端 `0.2.6+8`，服务端健康版本 `0.2.3`，同步协议 `1`。0.2.5 完整历史记录在 [docs/history/SELF-BUILD-0.2.5.md](docs/history/SELF-BUILD-0.2.5.md)；当前版本以本文和 `docs/evidence/release-0.2.6/` 为准。

## 0.2.6 修复

- 小米超级岛按完整资格列表生成展示：单任务显示标题，多任务显示“X个待办”；标题不再手工截成四字。任务完成、取消、标题改变和超出预览的任务变化都会参与刷新签名。
- 小米公开 baseInfo 模板有两行任务预览，Android InboxStyle 含操作按钮时最多预览六项；均提供“查看全部”入口，进入非导出的可滚动详情页。详情页读取最新快照，前台按时间变化重算，仅内容变化时更新视图，暂停时移除监听与定时回调。HyperOS 实际卡片渲染尚需真机验收。
- 快录输入框与保存按钮随键盘上移，输入时收起底部导航；输入、换行和保存有 widget 回归及实际模拟器截图。
- 本地解析支持“一个小时后、两个半小时后、1.5小时后、一小时三十分钟后、半天后”等表达；清理“提醒我、帮我、记得”等边缘指令词，保留原始输入。不识别的时长保留原文，避免将其末尾部分误当作完整时长。正文以“小周、小日、小和”等结尾不阻断后续合法相对时间。
- 实际 GLM 返回过 `anchor:null`，旧版会拒绝整条结果；客户端和服务端兼容可选 anchor / note / repeat 的 null、合法带时区分钟精度及分段 JSON 文本，必需字段与日历校验仍保留。失败按 HTTP、网络、超时、截断与字段错误脱敏提示。
- 云端管理页内置中文任务提示词，可编辑、保存和恢复默认；固定 JSON 契约保持。新配置默认 60 秒，App 的服务器异步作业至少请求 60 秒，不阻塞本地录入。
- 修复 JIDE-H002：空 AI 轮询或未变化的运行中作业不再反复通知主页重建提醒。JIDE-H001/H003/H004 仍待处理，详见 [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)。

## 当前验证

最后两项边界修复后的完整回归：Flutter 167 项、后端 89 项、原生 30 项通过，analyze 无问题，Release lint 0 errors / 18 warnings。最终构建 `BUILD SUCCESSFUL in 7m 54s`。

最终 `fc6b9ca8...` APK 在专用 Android 15 模拟器覆盖安装成功，读回安装路径文件的哈希一致，启动 `Status: ok`，App 进程存活且 crash buffer 无异常。最终包输入与保存实测通过：输入框与保存按钮底部均为 y=1491，键盘顶部 y=1507，提交后测试任务可见，截图见 `keyboard-visible.png`。UIAutomator 未列出键盘时，使用系统 IME 可见状态与实际可触摸边界核验，另经截图确认。模拟器冷启动曾出现 `com.android.systemui` 无响应弹窗；关闭该系统弹窗后重跑通过，不将此结果扩展为 HyperOS 真机通过。

后端在 SQLite 一致性备份后更新；部署文件哈希均已读回核对，外部 HTTPS health=0.2.3。实际 App TLS 客户端保留证书链和主机名校验，用隔离测试设备调用已配置 GLM 异步任务，6.2 秒返回“买早餐”且 due=now+1小时，未同步到个人任务空间，测试设备随后撤销。管理员 AI 测试 HTTP 200。原始安全日志与结构化记录位于 [docs/evidence/release-0.2.6/](docs/evidence/release-0.2.6/)。

## APK 与签名

最终交付文件为 `artifacts/jide-cloud-0.2.6-arm64.apk`，11,270,457 bytes，package `top.yanjie233.jide`，versionName `0.2.6` / code `8`，minSdk 24 / targetSdk 36，JNI 与 Flutter AOT 仅 `arm64-v8a`。

SHA-256：`fc6b9ca83c7bed04f9ca931f1c4efa5c6e452529cc67989a00a351eccdb0646d`。最终源码指纹在构建后比对一致；端点与错误文案已在最终 AOT 核验。v1（强制 min API23）/v2/v3 验签通过，证书与此前交付的 0.2.5 一致，具备覆盖安装的签名条件。最终公网 HTTPS 下载已完整回读，11,270,457 bytes 与哈希均一致，Range 请求也通过。

本机 release 延续此前 debug keystore；签名 SHA-256 为 `0dc0a3a1d2966fe81f1d0098a64b21a3020cff285513aa1a25fd629630e83a36`。最终包已验签并对比此前交付 APK，签名证据见 `docs/evidence/release-0.2.6/apk-signature.log`。GitHub Actions 的新 runner 生成另一份 debug 证书，不保证覆盖旧安装；签名私钥不进入仓库或源码包。

## 历史基线与验收边界

0.2.5 的 [GitHub Actions run 49049188827](https://github.com/yanjie233/jide/actions/runs/49049188827) 三个 job 全部成功，实际构建提交和原始输出见 `docs/evidence/handoff/ci-build-success.*`。该 CI APK 与此前本机已交付 APK 的证书不同，保存在单独 CI 存档中，未做新设备验收，不能覆盖旧安装。旧 CI 不证明 0.2.6 通过。

0.2.5 的 Google Android 15 userdebug 模拟器已验证覆盖安装、哈希、普通与特权入口通知，以及后台约 60 秒到期。应用内 stock su 拒绝提示和独立 root shell 的 app_process 提交分别验证，不能当成 Magisk / KernelSU 应用授权成功。历史 APK SHA-256 为 `a75744679c00558ff996827da6b71063f881fe448a25368f3cd54b50d12c0e89`，保留在历史 Release。

尚未验证或尚未完成：

- HyperOS 真机超级岛可见渲染、Magisk / KernelSU 应用授权及 Android 7 真机。
- 厂商 Doze、自启动、长期后台、重启、force-stop、Launcher 小组件适配，以及通知声音 / 振动偏好。
- 固定正式 Android release 签名；iOS 真机签名、Widget / ActivityKit / APNs 与跨平台功能对等。
- 后端多 worker / 多实例；当前必须单 worker。
- JIDE-H001 同步游标重置、JIDE-H003 reload 后旧 Task 引用、JIDE-H004 删除后日志回流。

## 资料与隐私范围

源码交接覆盖 Flutter、Android/iOS/Web、server、packages、assets、测试、Gradle wrapper、CI、部署模板和经筛选的验收日志。APK 与完整源码 ZIP 经 GitHub Release 分发，Git 保留源码、资源和安全证据。

管理员密码、配对码、设备 token、AI Key、个人数据库、私钥和签名材料不上传。完整聊天、系统 dumpsys、UI dump 与可能含凭据的管理截图不进入交接。0.2.6 已按本轮功能请求部署后端与管理页；部署验证只用隔离测试设备，不将历史“仅文档交接”的边界套用于本版。

后续 AI 从 [AI_HANDOFF.md](AI_HANDOFF.md) 开始，按 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) 建立自己的运行基线。
