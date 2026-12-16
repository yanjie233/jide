# 开发、测试与构建

## 工具链

本版使用 Flutter 3.50.1 / Dart 3.14.0、Java 21、AGP 9.3.2、Kotlin plugin 2.3.21、Gradle 9.5.0 和 Python 3.13。Python 运行依赖固定在 `server/requirements.lock.txt`，测试依赖在 `server/requirements-dev.txt`。

Android SDK 需 platform 35 / 36、build-tools 36.0.0、NDK 28.2.13676358、CMake 3.22.1 与 platform-tools：

```sh
sdkmanager 'platform-tools' 'platforms;android-35' 'platforms;android-36' 'build-tools;36.0.0' 'ndk;28.2.13676358' 'cmake;3.22.1'
flutter pub get --enforce-lockfile
```

配置自己的 `ANDROID_HOME` / `ANDROID_SDK_ROOT`。`android/local.properties` 是机器路径，不提交。Gradle wrapper 与 JAR 随源码提供。

## 检查

```sh
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
python3 -m venv .venv
.venv/bin/pip install -r server/requirements.lock.txt -r server/requirements-dev.txt
.venv/bin/python -m pytest server/tests tool/tests -q
python3 tool/check_repository.py
```

默认测试使用隔离数据与 HTTP mock，不证明真实 AI 提供商行为。Linux CI 可设置 `CI=true` 避免云主机识别探测等待。日期测试使用绝对时刻断言；可在 UTC 与 Asia/Shanghai 验证时区。

## Android ARM64

先运行 `flutter pub get --enforce-lockfile`，再从 `android/`：

```sh
./gradlew :jide_island:testDebugUnitTest :app:assembleRelease :app:lintRelease -Ptarget-platform=android-arm64 -Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle --no-daemon
```

输出在 `build/app/outputs/apk/release/app-release.apk`，Flutter 副本在 `build/app/outputs/flutter-apk/`。测试版仅承诺 `arm64-v8a`，AOT 与传递 JNI 均过滤到 ARM64。不能只改 target-platform 就宣称支持其他架构；需检查包内所有 `lib/<abi>/` 并重新安装验证。

Release 沿用本机 debug signing，v1/v2/v3 均启用。新机器或 CI keystore 可能不同，不保证覆盖安装旧包。固定正式签名应在私有环境配置。发布前执行 `apksigner verify --verbose --print-certs` 比较证书 SHA-256。

## iOS 与 Web

```sh
flutter build web --release --no-wasm-dry-run
flutter build ios --release --no-codesign --build-name 0.2.9 --build-number 11
```

iOS 需 macOS / Xcode。预发布标记保留在应用 UI、文件名和标签，plist 使用数值版本 0.2.9 / build 11。打包与签名见 [IOS-BUILD.md](../IOS-BUILD.md)。Web 是预览目标，本版不提供安装包。

## 服务端本地启动

完整线上步骤见 [服务端独立部署指南](SERVER_DEPLOYMENT.md)。本地需要 Python 和 SQLite：

```sh
.venv/bin/python -m server.manage init --config .local/secrets.json
JIDE_CONFIG="$PWD/.local/secrets.json" JIDE_DB="$PWD/.local/state.sqlite3" .venv/bin/uvicorn server.app:production_app --factory --host 127.0.0.1 --port 44112 --workers 1
```

HTTP loopback 用于健康检查；Secure 管理 Cookie 需 HTTPS 才能完成管理登录。不要为 HTTP 调试关闭 Secure 标记。

## 打包完整源码

先将要交付的源码和证据提交到 Git，确认工作树完全干净，再执行：

```sh
python3 tool/check_repository.py
python3 tool/package_delivery.py --out artifacts
```

脚本先确认工作树干净，再以 Git 跟踪文件选择源码、读取当前已提交的内容；存在已暂存、未暂存或未跟踪改动时会拒绝打包。生成完整源码 ZIP、逐文件 manifest、服务端 ZIP 与 SHA256SUMS。包内含 `SOURCE_MANIFEST.json` 和构建提交，保留 wrapper 执行位。数据库、私钥、签名材料、缓存和二进制产物被拒绝。生成后解压并运行实际测试。

APK / IPA / ZIP 仅放 Release，Git 保存源码与筛选后的证据。

## CI 和 Release

[build.yml](../.github/workflows/build.yml) 在 main、release 分支、PR 和手动运行检查 backend、Android / Web、iOS 未签名设备构建；不部署生产服务。CI 临时 APK 签名不保证可覆盖旧版。

发行流程见 [RELEASING.md](RELEASING.md)。验收对应实际构建提交，分开记录编译、模拟器、真机。`tool/diagnostics/` 中部分测试复现的是已知错误，通过不代表修复。
