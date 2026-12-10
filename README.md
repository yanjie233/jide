# 记得

@ Yanjie233 · 0.2.0+2

Flutter Android / iOS 客户端，本地优先记录任务，可连接自托管云端同步和 OpenAI 兼容 AI 接口。

## 本轮可使用

- 中文一句话录入；标题、行动锚点、备注、四级优先级、置顶、截止及单任务提醒间隔。
- 首页搜索左侧显示「已同步 / 同步中 / 同步失败」，点击手动同步。默认自动同步；本地变更后约 700ms 上传，App 运行时每 30 秒下载更新，恢复前台时再检查一次。
- 设置中使用 HTTPS 地址与一次性配对码连接服务器。任务、完成状态、删除和撤销可跨设备同步。冲突保留云端版本并创建本地副本；离线失败保留本地任务。
- AI 可使用服务器配置或在 App 内配置 OpenAI 兼容地址、模型和 Key。也可关闭 AI。AI 返回经过任务字段校验后先保存到本地，再进入同步；错误、无效格式、未配置或超时都会提示并回退本地。
- App AI 超时范围 1–120 秒，默认 20 秒；服务器 AI 有独立上限，采用两者较短的时间。超时后的迟到结果不会创建第二条任务。
- 后端管理页：管理员登录、设备配对 / 撤销、任务统计、服务记录、AI 配置 / 测试、修改管理员密码。
- 每天、工作日、每周、每月、自定义天数重复；右滑完成及 3 秒撤销；取消确认；稍后提醒保留原截止，改期才改变截止。
- 搜索及筛选、复盘、完成历史、JSON 备份导入导出、诊断日志、浅色 / 深色主题。
- Android / iOS 本机通知调度接口已接入。通知权限、实际触发和后台表现仍需设备验证，声音时长和强度偏好尚未逐项映射到系统通知。

## 连接云端

1. 打开部署后的管理页，用管理员密码登录，点击「生成配对码」。
2. App「设置 → 云端同步与 AI」填写服务器地址、设备名称、一次性配对码，点击「连接并配对」。
3. 录入任务后可查看首页同步状态；失败原因在连接页和诊断日志中显示。
4. 在管理页配置 AI，或在 App 中选择「App 内配置 OpenAI 兼容接口」，填写以 `/v1` 等 API 前缀结尾的 HTTPS 地址、模型和 Key。完整 `/chat/completions` 地址也支持。

管理页使用独立管理员会话，设备使用可撤销令牌。管理员密码用 scrypt 哈希；设备令牌和本机 AI Key 使用平台安全存储，备份不包含这些凭据。云端数据库包含任务及服务器 AI Key，应按私密数据管理。

初始 IPv6 地址和公开自签名证书位于 `lib/cloud_defaults.dart`。App 在保留系统根证书的同时信任该公开证书，不关闭证书校验；浏览器会提示自签名证书。绑定域名后应换成可信 HTTPS 证书，并在 App 中改为域名重新配对。Web 构建使用浏览器的证书策略；跨来源连接还需单独配置反向代理策略。

## 后端

FastAPI + SQLite，运行文件与配置模板见 [server/README.md](server/README.md)。默认不启用上游 AI，未配置时本地解析仍可用。

```sh
python3 -m venv .venv
.venv/bin/pip install -r server/requirements.txt pytest
.venv/bin/python -m pytest server/tests -q
```

## 开发与验证

工具链：Flutter 3.50.1 / Dart 3.14.0 / Java 21，AGP 9.3.2 / Gradle 9.5.0。

```sh
flutter pub get
flutter analyze
flutter test
flutter run
flutter build web --release
cd android
./gradlew :app:assembleRelease -Ptarget-platform=android-arm64 -Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle --no-daemon
```

Android SDK 需 NDK 28.2.13676358、CMake 3.22.1、Android 35 和 36 平台。Gradle 直接从 pubspec.yaml 读取版本，避免旧 local.properties 产生错误版号。当前 release 用本机 debug 签名，仅供体验；GitHub Actions 的临时 debug 证书可能不同，不能据此保证覆盖本机签名的安装包。

`tool/capture_test.dart` 为隔离测试任务生成页面截图，字体路径针对本机 Linux。`tool/live_cloud_test.dart` 是可选真实服务验收，需通过 `JIDE_LIVE_PAIR` 指向仓库外的私密 JSON 文件（server / code / name），默认测试不会访问服务器。

## 验证范围与限制

本轮已完成 33 项 Flutter 测试、4 项后端测试、静态检查、真实 IPv6 HTTPS 双设备同步验收、App 网络客户端真实配对 / 上传 / 下载 / 删除，以及管理页手机和桌面浏览器检查。真实 AI 上游尚未填写；兼容协议及格式 / 超时错误路径使用受控测试验证，不能视为真实模型质量验收。

自动同步在 App 可运行时执行，系统杀进程后不会持续联网。当前不提供 APNs / 小米云推送、系统组件、ActivityKit 或小米超级岛；App 内预览不等于系统组件。本地任务持久化仍用 shared_preferences，后续大量数据可迁移事务数据库。

周期任务在打开、恢复前台及前台每 30 秒检查时生成；长期离线只生成最近一期。备份按 ID 和修改时间合并任务，不覆盖设备设置。

## iOS 与云编译

Runner 包名 `top.yanjie233.jide`。macOS / Xcode 可执行 `flutter build ios --release --no-codesign`，仓库包含 Keychain 配置，不包含用户私钥、描述文件或推送凭据。安装必须使用匹配包名的签名。

GitHub Actions 提供 Android APK、Web、后端测试和未签名 iOS `.app`。旧版本 iOS 云构建已成功；新版结果以 Actions 实际状态为准。未签名 `.app` 不能直接安装，本轮没有手机安装实测。
