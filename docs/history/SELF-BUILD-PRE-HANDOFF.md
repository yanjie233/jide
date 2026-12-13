# 交接前的历史验收记录

以下为 2026-12-13 整理前的原始记录；其中路径、PR 状态和“本轮”只适用于当时，不作为当前操作指令。当前状态见根目录 SELF-BUILD.md。

# 记得 0.2.5+7 交付与验收

## 0.2.5 Android 7 测试通知兼容修复

- 当前 arm64 APK：`artifacts/jide-cloud-0.2.5-arm64.apk`，package `top.yanjie233.jide`，version `0.2.5+7`，11,258,518 bytes。SHA-256：`a75744679c00558ff996827da6b71063f881fe448a25368f3cd54b50d12c0e89`。
- 证书与已交付 `0.2.4` 一致：`0dc0a3a1d2966fe81f1d0098a64b21a3020cff285513aa1a25fd629630e83a36`；v1（`--min-sdk-version 23`）、v2/v3 验签通过；APK ZIP 完整性、仅 arm64 JNI、AOT 中的限制文案及版本字串已核验。

- 独立审查确认原 `0.2.4+6` 的普通测试与 Root 测试在 API 24/25 有超时清除及 Binder 参数兼容问题。采用明确限制测试通知为 Android 8.0+ 的修复方案；应用 minSdk 仍为 24，Root 检测保持可用。
- 页面在 SDK24/25 显示原因并禁用两个发送按钮；原生 `postTest`、`root(post=true)` 在读取 Context / 启动 su 之前返回限制提示；`RootIslandEntry` 也独立检查 SDK>=26。
- Flutter 新回归先观察到 API24/25 缺少提示的失败，再完成修复。完整回归 67 项通过；补充 SDK26 边界后，岛模块定向 5 项通过，确认两个发送按钮均可调用正确原生方法。原生 9 项通过（含 2 项旧 SDK 在访问 Context / shell 之前拦截的回归），Dart 分析 `No issues found!`。
- Release 构建、原生测试与 lint 命令通过：`/root/.hermes/cache/scratch/jide-island-api24-release.log`，`BUILD SUCCESSFUL in 25m 22s`；lint `0 errors, 18 warnings`。独立静态复审通过，见 `artifacts/jide-island-review-0.2.5.json`；建议的 SDK26 页面边界测试已补充并通过。
- 测试日志：`/root/.hermes/cache/scratch/jide-island-api24-ui-red.log`、`jide-island-api24-ui-green.log`、`jide-island-api24-native-red.log`、`jide-island-api24-regression.log`、`jide-island-api26-boundary.log`。
- Android 15 userdebug 模拟器覆盖安装成功，安装路径 APK 哈希与交付文件一致。普通通知在后台 60.91 秒后自动消失，特权 Root 入口通知在后台 61.34 秒后自动消失；焦点参数、`opPkg=android`、应用中 stock su 拒绝提示、清除及复制诊断日志均通过。设备证据：`/root/.hermes/cache/scratch/jide-island-device-025/acceptance.json`；综合验收：`artifacts/jide-island-acceptance-0.2.5.json`。
- Telegram 附件已发送（message `3613`），并以返回的 file ID 通过 `getFile` 完整下载读回，11,258,518 bytes 与 SHA-256 均匹配。证据：`artifacts/jide-telegram-delivery-0.2.5.json`。
- 尚未在 Android 7 真机、HyperOS SystemUI 或 Magisk / KernelSU 授权设备上运行；API24/25 限制通过页面与原生回归验证。备用直链未更新。本轮未提交或推送仓库。

## 0.2.4 本轮发行与验证

- Android package `top.yanjie233.jide`；version `0.2.4` / code `6`；minSdk 24、targetSdk 36；当前手机交付包的全部原生库仅包含 `arm64-v8a`，启用压缩并在安装时解压。
- 当前 APK：`artifacts/jide-cloud-0.2.4-arm64.apk`；11,256,596 bytes；SHA-256 `305ec2bdf637df72de6ed33a5252436735e0299b8b7766290595070a31f6a790`。
- 已通过 Telegram Bot API 实际发送该 APK（message `3591`）；再以 `getFile` 读回文件并完整下载，11,256,596 bytes 和 SHA-256 与本地一致。证据：`artifacts/jide-telegram-delivery-0.2.4.json`。聊天中出现的「The document is too large or its size could not be verified. Maximum: 20 MB.」来自 Hermes `_cache_inbound_document` 接收文件检查，不应据此认定机器人出站附件超限。旧下载服务 SSH 转发当前超时，未发布新直链。
- 原始双架构包 `artifacts/jide-cloud-0.2.4.apk` 为 43,024,343 bytes，SHA-256 `a39d1e406a168c4918a9d65d6e11509e652861ce411f57f0ec1de192fed143c2`；因超出 Telegram 限制保留作历史验收。
- 手机包的 Release 构建及 lint：`/root/.hermes/cache/scratch/jide-island-phone-final-build.log`，`BUILD SUCCESSFUL in 1m 28s`；`0 errors, 18 warnings`。该精简包已重新覆盖安装并运行普通通知、Root 拒绝提示、特权 app_process 通知、清除通知和复制日志验证；安装路径读回哈希与交付包一致。详见 `artifacts/jide-island-acceptance-0.2.4-arm64.json`。
- 签名证书与上一版本机包一致：`0dc0a3a1d2966fe81f1d0098a64b21a3020cff285513aa1a25fd629630e83a36`，支持覆盖安装；v2/v3 通过，v1 使用 `--min-sdk-version 23` 验证通过。
- 新增「设置 → 小米超级岛与 Root 测试」：普通焦点通知、临近截止任务自动选择、系统能力和权限检测、手动 Root 检测和发送、清除通知、一键复制诊断日志。
- 普通与 Root 通知包含 `miui.focus.param` / `miui.focus.pics`。自动任务遵循优先级、截止窗口、通知开关及夜间静默，且只在系统确认焦点权限后发送。是否在小米 SystemUI 显示超级岛仍取决于 ROM 和权限。
- Root 入口仅由用户按钮触发，本地 `su` 后通过 `app_process` 调用系统通知服务。固定命令中不插入任务内容、令牌或网络数据；不修改系统设置、不常驻守护进程。Root 成功和上岛成功分别判断。
- Flutter 回归 65 项通过：`/root/.hermes/cache/scratch/jide-island-tests-fixed.log:86`；原生 7 项通过（任务策略 4 项、Root 身份解析 3 项）；Dart 静态分析 `No issues found!`。
- 最终 Android Release 构建和 lint：`/root/.hermes/cache/scratch/jide-island-final-build.log:692`，`BUILD SUCCESSFUL in 4m 57s`；lint `0 errors, 18 warnings`。
- 最终 Release Manifest 已核对插件 receiver、通知权限和小米焦点 provider 查询，自动生成注册表已注册 `JideIslandPlugin`。
- Google Android 15 userdebug 模拟器已安装最终 APK，读回安装路径文件的 SHA-256 与交付包一致；普通测试通知的焦点参数、应用内 stock su 权限拒绝日志、Root app_process 入口 `uid=0, posted=true`、Root 通知 `opPkg=android`、清除通知和复制诊断按钮均实测通过。未改变 guest 安全策略。
- 模拟器不是 Xiaomi；Magisk / KernelSU 对应用的授权，以及 HyperOS SystemUI 是否真正上岛仍需真机确认。ADB root 成功不能代替应用获得 Root。
- 新功能 12 个 Kotlin / Dart 文件的常见明文密钥、危险 eval 和 shell 注入模式扫描无命中；独立审查结果单列记录。
- 机器可读记录：`artifacts/jide-island-acceptance-0.2.4.json`。本轮未修改服务器、未 commit 或 push。
- CI Android 构建步骤已纳入 `:jide_island:testDebugUnitTest` 和 `:app:lintRelease`。本机可复现命令：

```sh
cd android
CI=true ANDROID_HOME=/root/android/sdk ANDROID_SDK_ROOT=/root/android/sdk ./gradlew :jide_island:testDebugUnitTest :app:assembleRelease :app:lintRelease -Ptarget-platform=android-arm64 -Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle --no-daemon
```

以下保留 0.2.3+5 已完成交付的历史验收；其中「未安装设备」仅指当时状态，当前验收以本节为准。

## 0.2.3 历史发行包

- Android package `top.yanjie233.jide`；version `0.2.3` / code `5`；minSdk 24、targetSdk 36；Flutter AOT `arm64-v8a`。
- APK：`artifacts/jide-cloud-0.2.3.apk`；22,404,863 bytes。
- SHA-256：`b94bf53dbb0765a7109c9b766b8df5755a377c90ab512df2ffefdc16983bccc1`。
- 与 `0.2.1+3` 和 `0.2.2+4` 本机包同一 debug 证书：`0dc0a3a1d2966fe81f1d0098a64b21a3020cff285513aa1a25fd629630e83a36`；支持覆盖安装。签名：v1（以 min API 23 验证）、v2/v3。仅作测试/体验。
- 公网安装地址：`https://[2409:8a55:867:1671:3e15:c2ff:fec2:ba]:44111/downloads/jide-cloud-0.2.3.apk`。HTTP Range 与完整 HTTPS 下载通过证书链、主机名验证；下载 22,404,863 bytes 与本地 SHA-256 一致，完整下载验收用时 9.48 秒。
- 同一哈希已在服务器 `/opt/jide-cloud/downloads/jide-cloud-0.2.3.apk` 读回校验；通过验证后原子发布。

## 交付范围

- 云端 AI 改成 SQLite 持久化异步作业：请求编号幂等；立即接受后由服务器处理；结果保留 7 天；重启恢复；请求只向创建设备开放；短暂 SQLite 锁有限重试，持续写失败后通过后续同编号 POST / GET 恢复。
- App 首先持久化单一本地 fallback 任务及稳定的 AI 作业编号；AI 结果格式严格验证并更新原任务。编辑、完成、删除或请求过期后不应用迟到结果；429 / 5xx / 离线保留队列。
- Android 任务资料与 AI 作业存于事务 SQLite，前台及 WorkManager 共用并合并并行修改；保存失败后重读和重试保留未落盘更改。Android 后台任务联网后按最短 15 分钟周期检查；系统可延后，无 15 分钟送达保证。
- App 首次前台启动申请通知权限，设置页显示实际系统授权状态、重新请求 / 系统设置入口及后台状态；拒绝后不在每次启动重复弹窗。
- 新增 Android 原生桌面小组件：显示待办数、前三条优先任务和刷新时间；支持主题、点击回 App 和添加入口；无厂商 Launcher 固定小组件接口时显示手动添加提示。
- 限定同步中每次出站请求重读凭据并验证 endpoint 对应，配对中暂停；配对地址与令牌一起成功写入。新的服务器 IPv6 下，已知旧 bootstrap 地址和既有配对自动映射到新地址；自定义地址不被改写。
- 修复切换服务器后，旧服务器的六条待处理 AI 作业阻塞新服务器队列：先按当前服务器筛选，再限制每批数量；回归测试确认只向当前服务器发送其凭据。

## 验收结果

- 完整 Flutter 测试：63 项通过，`/root/.hermes/cache/scratch/jide-test-023.log:83` 为 `00:54 +63: All tests passed!`。
- Android Release：`assembleRelease` 与 `lintRelease` 均通过，`/root/.hermes/cache/scratch/jide-build-023.log:621` 为 `BUILD SUCCESSFUL in 3m 12s`。
- Dart 静态分析：`No issues found!`；APK 有 0 lint 错误、18 lint 警告（Launcher / target API 兼容、资源与性能建议）。资源表确认 `ic_stat_jide`、小组件布局和文案存在，AOT 确认新服务器地址和 WorkManager 入口字串。
- 后端 pytest：36 项通过；仅测试客户端依赖弃用提示。
- 生产 HTTPS 双设备验收：一次性配对、同步上传/下载、重复更新幂等、完成和删除传播、令牌撤销回读、管理退出验证均通过；验收生成的测试设备已撤销、任务已删除。
- 生产上已配置的真实 OpenAI 兼容上游：`POST /api/ai/jobs` 在 0.322 秒返回 202，后台返回并验证任务“取快递”；重复 POST 不重启终态作业；另一设备读取 404、复用编号 POST 得 409。无上游凭据写入源码或报告。
- Flutter/Dart 实际 TLS 客户端对生产服务器完成配对、真实异步 AI 识别、回写同一待办、同步往返与删除，测试通过。临时 Flutter 测试设备已在管理页撤销。
- 外部下载包含 Range (206) 与完整 HTTPS 下载；用有效信任证书及主机名校验下载整包，远端/本地字节哈希一致。
- 对 3,549 行本轮新增或修改内容的常见明文密钥、私钥、危险 shell/eval 模式扫描无命中。
- `artifacts/jide-cloud-acceptance.json` 保存机器可读验收摘要。

## 生产部署

- 服务仍运行 `jide-cloud`，systemd 独立用户，nginx HTTPS `44111` → 回环 `44112`。
- 健康响应：`{"ok":true,"service":"jide-cloud","version":"0.2.2","protocol":1}`；外部核验通过。
- 部署前以 SQLite backup API 快照运行数据库并核对 integrity 及每表行数；快照目录：`/opt/jide-cloud/backups/deploy-0.2.2-20261211-155055`。快照完整性通过；包括既有 `ai_jobs` 表。服务原有任务、配置及设备保留。
- 线上 AI 配置未改写；真实上游请求已经用配置进行验收。
- 新版 TLS 叶证书扩展原 bootstrap 根证书，服务器部署与公网健康 / Flutter TLS 实测已通过。公开根证书及默认端点位于 `lib/cloud_defaults.dart`；私钥留在服务器和仓库外受限 scratch。
- 服务器使用单个 uvicorn worker；后台恢复依赖单 worker 内活动执行追踪，勿擅自开多 worker。
- 本轮客户端为 `0.2.3+5`，服务端仍为已验收的 `0.2.2`；`jide-cloud` 实测 active，本地与远端 `server/app.py` SHA-256 均为 `a7bd991904213c4c2cf8097785c96bec91ae7819cccd8a9a820fd38bac23b0f3`。

## 可复现命令

在 `/root/projects/jide`：

```sh
CI=true FLUTTER_SUPPRESS_ANALYTICS=true /opt/flutter/bin/cache/dart-sdk/bin/dart /opt/flutter/bin/cache/flutter_tools.snapshot --suppress-analytics --no-version-check analyze
CI=true FLUTTER_SUPPRESS_ANALYTICS=true /opt/flutter/bin/cache/dart-sdk/bin/dart /opt/flutter/bin/cache/flutter_tools.snapshot --suppress-analytics --no-version-check test --reporter expanded
/root/.hermes/cache/scratch/jide-backend-venv/bin/python -m pytest server/tests -q
```

在 `android/`：

```sh
CI=true ANDROID_HOME=/root/android/sdk ANDROID_SDK_ROOT=/root/android/sdk ./gradlew :app:assembleRelease :app:lintRelease -Ptarget-platform=android-arm64 -Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle --no-daemon
```

Flutter 实际 HTTPS / async AI 生产验收仅在拥有一次性私人配对 JSON 时显式运行：

```sh
JIDE_LIVE_PAIR=/private/path/to/one-time-pair.json CI=true FLUTTER_SUPPRESS_ANALYTICS=true /opt/flutter/bin/cache/dart-sdk/bin/dart /opt/flutter/bin/cache/flutter_tools.snapshot --suppress-analytics --no-version-check test tool/live_cloud_test.dart --reporter expanded
```

令牌、一次性配对码、管理员登录资料、数据库和 TLS 私钥均不得加入仓库或 APK。

## 明确验收边界

- 没有 Android 真机或模拟器安装验证。因此首次系统通知弹窗、红米澎湃后台保活、通知声音/震动、桌面 Launcher 小组件添加和渲染尚待用户真机确认。
- WorkManager 系统最短周期 15 分钟，但电量、待机与系统策略可再延迟；force-stop 后一般要用户再次打开 App 才恢复后台工作。
- iOS/macOS Xcode 签名及 iOS 小组件不在本轮 Android 交付中；旧描述文件包名与 App 标识仍需匹配。
- 上游真实响应已做本轮云端与 Flutter 客户端的实际验收，但模型的长期质量、厂商停机及配额行为无法通过一次验收保证。
- PR #1 仍处打开状态；本轮没有 commit 或 push。
