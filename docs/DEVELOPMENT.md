# 开发、构建与源码交付

## 工具链

当前项目使用 Flutter 3.50.1（Dart 3.14.0）、Java 21、AGP 9.3.2、Kotlin plugin 2.3.21、Gradle 9.5.0。版本源是 `pubspec.yaml`、`android/settings.gradle.kts` 与 Gradle wrapper；不要在交接时顺手升级依赖。

Android SDK 需平台 35 / 36、build-tools 36.0.0、NDK 28.2.13676358、CMake 3.22.1、platform-tools。用 sdkmanager 安装，保留完整 SDK 包元数据。

```sh
sdkmanager 'platform-tools' 'ndk;28.2.13676358' 'platforms;android-35' 'platforms;android-36' 'cmake;3.22.1' 'build-tools;36.0.0'
flutter pub get
```

`flutter pub get` 生成本地 Flutter 工程信息；`android/local.properties` 包含机器 SDK 路径，应留在本机。`gradlew`、`gradlew.bat` 和 wrapper JAR 已随源码提供。

## Flutter 与 Python

在仓库根目录：

```sh
flutter analyze
flutter test --reporter expanded
python3 -m venv .venv
.venv/bin/pip install -r server/requirements.txt pytest
.venv/bin/python -m pytest server/tests -q
```

源码测试默认不访问既有生产服务器；HTTP mock 不证明真实上游质量。Python CI 使用 3.13。自动化环境可设置 `CI=true`，避免 Flutter 启动时云主机识别探测阻塞。带时区输入应断言同一绝对时刻，不依赖运行机器时区；可用 `TZ=UTC CI=true flutter test test/async_ai_jobs_test.dart` 与 `TZ=Asia/Shanghai CI=true flutter test test/async_ai_jobs_test.dart` 检查。

## Android Release

先在根目录执行 `flutter pub get`，然后在 `android/` 执行：

```sh
./gradlew :jide_island:testDebugUnitTest :app:assembleRelease :app:lintRelease -Ptarget-platform=android-arm64 -Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle --no-daemon
```

确定 `ANDROID_HOME` / `ANDROID_SDK_ROOT` 指向自己的 SDK。`tool/build-network.init.gradle` 是既有 Maven 镜像补充配置；网络失败应查看实际下载错误，不要删除插件、资源或 TLS 校验来规避。

输出主要在 `build/app/outputs/apk/release/app-release.apk`；Flutter 的 APK 输出副本在 `build/app/outputs/flutter-apk/`。原生测试报告 `build/jide_island/test-results/testDebugUnitTest/`，lint 报告 `build/app/reports/lint-results-release.*`。

当前 APK 仅 arm64：build.gradle.kts 对 AOT 目标和传递依赖 JNI 同时做过滤，并压缩 JNI。不能只更改 `-Ptarget-platform` 就宣称支持 x86 / x86_64 / armeabi-v7a。若调整 ABI，必须检查包内每个 `lib/<abi>/`、安装和启动。

Release 使用本机 debug keystore，v1/v2/v3 均启用。Actions 新 runner 的 debug keystore 通常不同，**不保证覆盖安装旧 APK**。正式固定签名应另行通过安全 Secrets 配置；仓库与源码包不含私钥。`apksigner verify --verbose --print-certs` 核验证书；如 minSdk 选择 v2 验证，可加 `--min-sdk-version 23` 单独核查 v1。

## Web 与 iOS

```sh
flutter build web --release --no-wasm-dry-run
flutter build ios --release --no-codesign
```

iOS 命令需要 macOS / Xcode，输出未签名 Runner.app，不能直接安装；详见 `IOS-BUILD.md`。Web 原生集成受平台限制；HTTPS 证书 / CORS 由浏览器处理。

## 模拟器验收脚本

`tool/verify_island_emulator.py` 保留了 0.2.5 使用过的验收流程，并将机器路径改为参数：

```sh
python3 tool/verify_island_emulator.py artifacts/jide-cloud-0.2.5-arm64.apk --serial emulator-5580 --out artifacts/device-check
```

只在**专用 Google Android 15 userdebug 测试模拟器**执行：需要 su 允许 shell/root、1080×2400 页面、原有引导已关闭。脚本会覆盖安装、授予通知权限、启动 / 停止 App、点击页面、发普通和特权测试通知、观察到期并保存 UI / 通知 dump；包含有限等待，总计数分钟。脚本不是任意手机测试器，stock su 拒绝断言不适用于已经有 Magisk 授权的真机。不要把专用设备的 dumpsys / UI dump 上传前不经检查。

`--help` 可查看选项；脚本参数化后的相同流程没有在新的模拟器重跑，历史运行证据位于 `docs/evidence/release-0.2.5/`。

独立工具复审通过，另有两项覆盖限制需继续完善：当前脚本只检查 `versionCode`，`--version` 中的 `versionName` 未与设备单独比对；点击清除按钮前通知已到期，所以报告中的 `clear_notifications=passed` 仅证明该条件下点击未崩溃且通知为空，不能证明清除了仍活跃的通知。后续可增加版本名称检查，并在清除前重新发送和确认通知活跃。复审与处理说明见 `docs/evidence/handoff/tools-review.json`。

## 可选真实云端测试

`tool/live_cloud_test.dart` 使用实际 App TLS 客户端。只有明确授权且有隔离测试条件时才执行。通过仓库外 JSON 提供 `server` / `code` / `name`：

```sh
JIDE_LIVE_PAIR=/private/one-time-pair.json flutter test tool/live_cloud_test.dart --reporter expanded
```

会配对测试设备并创建、同步、删除自己的测试任务；结束后从管理端撤销测试设备。不要把 JSON、token 或配对码提交。

## 完整源码包

`tool/package_delivery.py` 从 **Git index（已跟踪文件）** 打包完整源码，包含 server、packages、assets、docs、tests、平台工程与 CI；版本从 pubspec.yaml 读取。

```sh
python3 tool/package_delivery.py
python3 tool/package_delivery.py --web
```

默认输出 `artifacts/jide-source-<version>.zip`、逐文件 manifest 和 SHA256SUMS；`--web` 要求先构建 `build/web` 并额外打包 Web。新文件先经检查和 `git add` 才会进入包；脚本拒绝缺失、symlink、构建缓存、数据库、私钥等敏感路径。ZIP 内保持可执行权限并包含 `SOURCE_MANIFEST.json`，可用于逐项核验。

APK、源码 ZIP 和其他二进制归档放 GitHub Release；Git 记录源码、资源与经检查的验收证据。历史存档文件名、大小和哈希在 `docs/HISTORICAL_ARTIFACTS.json`，旧版只作历史参考。历史机器的本地缓存、真实运行数据与凭据不属于可分发源码。

## GitHub Actions

`.github/workflows/build.yml` 提供 backend、android-web、ios-unsigned 三个 job；main / 云同步分支 push 或手动触发。Android 包与 Web、未签名 iOS app 作为 Actions artifacts。CI 不自动部署服务，不注入管理员密码或上游 AI Key。

每次上传后检查对应 commit 的实际 run。历史 CI 成功不能代表当前 commit 成功，未签名 iOS 编译成功也不能代表真机可安装。
