# 当前交付与验收

整理日期：2026-12-13。客户端 `0.2.5+7`，服务端健康版本 `0.2.2`，同步协议 `1`。本文件描述当前交接基线；旧记录完整保存在 [docs/history/SELF-BUILD-PRE-HANDOFF.md](docs/history/SELF-BUILD-PRE-HANDOFF.md)，其中旧地址、分支状态和“本轮”仅作历史背景。

## 已交付 APK

- 文件：`jide-cloud-0.2.5-arm64.apk`；package `top.yanjie233.jide`；versionName `0.2.5` / code `7`。
- 11,258,518 bytes；minSdk 24 / targetSdk 36；JNI 与 Flutter AOT 仅 `arm64-v8a`。
- SHA-256：`a75744679c00558ff996827da6b71063f881fe448a25368f3cd54b50d12c0e89`。
- 证书 SHA-256：`0dc0a3a1d2966fe81f1d0098a64b21a3020cff285513aa1a25fd629630e83a36`，与此前本机交付一致；v1（强制 min API23）、v2、v3 验签通过。
- 已通过 Telegram 发送并完整重新下载，字节数和哈希一致。本次 GitHub 交接保留该 APK，不因文档和打包工具整理产生新版本号。
- APK 与完整源码包通过 [GitHub Releases](https://github.com/yanjie233/jide/releases) 分发，Git 中保留源码与证据。

## 0.2.5 兼容修复

Android 7 / SDK24、25 的普通与 Root 测试通知无法使用系统 60 秒超时，旧 Binder 签名也不兼容。此次选择明确限制测试通知为 Android 8.0+，App minSdk 仍为 24。

页面显示原因并禁用两个发送按钮；原生 postTest 与 root(post=true) 在访问 Context / 启动 su 前返回限制；独立 RootIslandEntry 再次检查 SDK。Root 检测与其他任务逻辑保持原有门槛。SDK24/25 与 SDK26 页面边界和原生低 SDK guard 均有回归测试。

## 当前可重复检查

交接时重新执行：

- Flutter analyze：No issues found。
- Flutter 全量：68 项通过。
- Python pytest：36 项通过，1 条 Starlette TestClient 依赖弃用警告。
- Android 原生：9 项通过；Release lint：0 errors / 18 warnings。
- Android 原生测试与 lint 命令带 `-Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle`，在 `android/` 执行。

原始日志 / XML / 警告摘要见 [docs/evidence/](docs/evidence/README.md)，命令见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。历史 0.2.5 release 构建记录为 `BUILD SUCCESSFUL in 25m 22s`；本次主要整理文档与交付工具，不冒称重新进行了真机或生产验收。

## 交接时 CI 时区修正

主分支首次交接 run `49048354599` 中，后端测试和 iOS 未签名构建通过；Flutter 全量在 UTC runner 下有 1 项失败，原因是 `test/async_ai_jobs_test.dart` 将带 `+08:00` 的输入与固定本地 10:30 比较。使用 `TZ=UTC` 在本机复现同样的 8 小时差后，测试改成比较 UTC 的同一时刻，业务解析与已交付 APK 不变。失败原始日志为 `docs/evidence/handoff/ci-utc-test-before.log`；UTC 与 Asia/Shanghai 的定向 3 项各通过，随后 UTC 全量 68 项通过，修正后日志见同目录 `ci-*-after.log`。

## 本次云构建最终结果

[GitHub Actions run 49049188827](https://github.com/yanjie233/jide/actions/runs/49049188827) 已全部成功，构建提交 `f60ac26b8e9ce0d1d43efbcbba336e3b6e8e1cda`；随后提交只补交接文档和证据。backend、android-web、ios-unsigned 三个 job 均成功，云端 Flutter 68 项、后端 36 项通过，Dart analyze 无问题；Android 原生测试、assembleRelease 和 lintRelease 成功（11m 30s），Web 与 iOS 未签名构建成功。原始执行日志及产物摘要见 `docs/evidence/handoff/ci-build-success.*`。

`jide-ci-android-web-0.2.5.zip` 保存完整 CI Android/Web artifact；其中 APK 为 `0.2.5+7`、11,258,381 bytes、仅 arm64，SHA-256 `44afb0634119b799e432c28408efaf842bd4d1ec7128377c1244c01373c3b245`。v1（强制 min API23）、v2、v3 验签通过，CI 证书 `ddd4acf9f3ed9b0b8929b27db143504bdac2f00ea94e2e8dc0cf68e9cc62eb6a` **不同于上方已交付 APK，不能覆盖安装旧包**。该 CI APK 未做设备安装或启动验收；原交付 APK 保留，四项业务缺陷仍未修复。

## 模拟器已验证

Google `sdk_gphone64_x86_64`、Android 15 / SDK35 userdebug（具有运行 arm64 包的环境），对应的安装路径 APK 与交付文件 SHA-256 一致。

- 覆盖安装、启动，普通焦点 payload 通知发送。
- 普通通知后台 60.91 秒、特权 app_process 入口通知后台 61.34 秒后从活动通知移除。
- 普通应用不能用模拟器 stock su 时，页面正确显示拒绝与日志。
- 独立 root shell 运行同一 APK 的 RootIslandEntry，返回 uid=0 / posted=true；通知记录带 opPkg=android 与焦点 payload。
- 清除通知与复制诊断按钮无崩溃；未修改 guest 安全策略。

## 尚未验证或尚未完成

- 独立源码复审发现四项未修复缺陷，且已用隔离诊断复现；见 [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)。本次是现状交接，不能将构建或测试通过视为无缺陷发布。
- Android 7 真机；HyperOS 超级岛实际可见渲染；Magisk / KernelSU 给 App 的授权成功路径。
- 厂商 Doze / 自启动 / 长期后台，重启、force-stop、Launcher 小组件适配与通知声音 / 振动偏好映射。
- 正式固定 Android release 签名；Actions 新 runner 的 debug 证书不保证覆盖旧安装。
- iOS 真机签名、Widget / ActivityKit / APNs；Web 与 Android 的功能对等。
- 后端多 worker / 多实例运行，当前仅支持单 worker。
- 历史 IPv6 下载服务的当前可用性；本次以 GitHub 分发为准。

## 资料与敏感数据范围

源码交接覆盖 Flutter、Android/iOS/Web 工程、server、packages、assets、测试、Gradle wrapper、CI、部署模板、截图和验收日志。旧可分发 APK / ZIP 单独存档到 Release，避免混入源码 Git。

管理员密码、配对码、设备 token、AI Key、数据库、私钥和签名材料未上传。个人 Telegram chat ID 从新综合报告中省略；生产部署没有因本次交接而修改。

后续 AI 请从 [AI_HANDOFF.md](AI_HANDOFF.md) 开始，按源码建立自己的可运行基线。
