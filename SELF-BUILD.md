# 记得 · 本轮交付记录

## 范围

Flutter 本地前端体验版，版本 0.1.0+1，显示名“记得”，版权 @ Yanjie233。
Android/iOS 共用 lib 下代码，额外提供 Web 构建。系统通知、AI、云同步、系统组件尚未接入，UI 中标注状态。

## 验证证据

- 功能与交互：13 项测试通过（`proc_790428f6d8a3`，`00:20 +13: All tests passed!`）。
- 静态检查：`No issues found! (ran in 20.8s)`。
- 五页截图工具：`proc_f5e3245e1a30`，`00:11 +1: All tests passed!`。
- 截图检查：任务、编辑、复盘、设置和实时展示预览；任务筛选改为 Wrap，避免右侧截断。
- Android 构建：`BUILD SUCCESSFUL in 58s`，145 actionable tasks。
- APK：`build/app/outputs/flutter-apk/app-release.apk`，SHA-256 `bd19c2e24049654bd6f94a2a04ea6b11bdbac794884862751f9ab7a1fc960a2c`。
- 包信息：`top.yanjie233.jide` / 显示名“记得” / versionCode 1 / versionName 0.1.0 / arm64-v8a。
- 签名：apksigner 验证通过；v2=true、v3=true，v1=false；当前是本机 debug 签名体验包。
- Web：`build/web/` 已成功构建。
- GitHub：源码不含签名材料；私密仓库和 Actions iOS 未签名构建由后续远程验证。

## 构建工具链与排障

Flutter 3.50.1，Dart 3.14.0，Java 21，Gradle 9.5.0，AGP 9.3.2。
SDK `/root/android/sdk`；NDK 28.2.13676358；补装 JNI 模块需要的 Android 35 平台与 CMake 3.22.1。
Google Maven IPv4 返回 404、IPv6 返回 200；使用按 Google 分组限制的 Aliyun 镜像。
`tool/build-network.init.gradle` 对 settings dependencyResolutionManagement 和 legacy buildscript 分别注入镜像，兼容 Flutter included build 的仓库策略。

```sh
CI=true ANDROID_HOME=/root/android/sdk ANDROID_SDK_ROOT=/root/android/sdk ./gradlew :app:assembleRelease -Ptarget-platform=android-arm64 -Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle --no-daemon
```

SDK 安装用任务私有 hosts 文件与 JAVA_TOOL_OPTIONS，不修改 /etc/hosts。机器专用文件不打入源码。

## 重要文件

- `lib/domain.dart`：任务模型、本地写入队列、中文解析、周期、备份。
- `lib/main.dart`：主导航、任务、操作、历史、结算和统计。
- `lib/task_editor.dart`：编辑表单与校验。
- `lib/settings_page.dart`：设置、诊断、备份、组件预览。
- `lib/live_preview.dart`：按规则筛选的紧凑/展开实时展示预览。
- `test/`：解析、顺延与改期、排序、周期、备份、页面交互。
- `.github/workflows/build.yml`：安卓/Web 和未签名 iOS 云构建入口，尚未在 GitHub 实际运行。

## 交付限制

Android 为 arm64 release，使用本机 debug 签名，仅供体验。iOS Runner bundle ID 为 `top.yanjie233.jide`，与用户现有描述文件授权包名不符，后续签名需匹配；源码中不含证书、私钥或描述文件。备份导入合并任务，不覆盖本机设置。系统定时催办与声音时长仍未实际接入。
