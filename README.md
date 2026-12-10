# 记得 · 前端体验版

@ Yanjie233 · 0.1.0+1

Flutter 共用 Android、iOS 与 Web 页面。本版本完成本地任务流程，未连接云端或系统提醒服务。

## 已可使用

- 首页常驻快录；中文基础时间、优先级及 `#地点提示` 解析；无时间任务可先保存。
- 详情及编辑：标题、行动锚点、备注、四级优先级、置顶、截止时间、独立 1–1440 分钟提醒间隔。
- 每天、工作日、每周、每月、自定义天数重复；可选择上一期未完成时是否生成下一期。
- 按置顶、优先级、截止时间排序；搜索、今天、超时、高优先、无时间筛选。
- 右滑到底完成；放弃、恢复、3 秒撤销；稍后提醒保留原截止，改期修改截止。
- 完成历史、今日结算、批量改到明天、最近七天统计及平均超时统计。
- 提醒间隔、声音秒数及风格、安卓震动强度、熔断次数、静默时段、结算时间、实时展示偏好设置并本地保存。
- 三种尺寸组件及实时展示紧凑态/展开态的 App 内交互预览；完成与稍后提醒操作真实任务，完成提供撤销；中、大组件有快捷录入入口。
- 浅色、深色、跟随系统；JSON 任务备份复制/粘贴导入；诊断日志复制。

## 尚未接入

系统通知及后台调度、自定义通知音频、AI API、账号登录及实时云同步、APNs/小米推送、系统桌面/锁屏组件、ActivityKit 和小米超级岛。设置中的相关开关只保存偏好，组件页面是 App 内预览。

默认催办间隔（紧急到普通）：5 / 10 / 15 / 30 分钟。默认铃声时长：6 / 4 / 2 / 2 秒；iOS 震动受系统控制。此版本不会实际响铃。

周期实例在 App 打开、恢复前台及前台每 30 秒检查时生成。长期离线只生成最近一期，避免历史无限积压。放弃当前周期实例会停止由该实例生成后续任务；已经生成的其他实例单独处理。

备份导入按任务 ID、修改时间合并任务，不覆盖当前设备设置。导出内容包含设置以供查看。本地存储使用 shared_preferences，适合本轮前端体验；后续生产版应迁移事务数据库。

## 开发与验证

本机验证工具链：Flutter 3.50.1 / Dart 3.14.0 / Java 21，Android Gradle Plugin 9.3.2 / Gradle 9.5.0。

```sh
flutter pub get
flutter analyze
flutter test
flutter run
flutter build apk --release --target-platform android-arm64
flutter build web --release
```

如果 Google Maven 下载失败，可使用仅代理 Google 依赖分组的镜像初始化脚本：

```sh
cd android
./gradlew :app:assembleRelease -Ptarget-platform=android-arm64 -Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle --no-daemon
```

SDK 需安装 NDK 28.2.13676358、CMake 3.22.1 及 Android 35 平台（JNI 依赖需要）。release 当前使用调试签名，仅供体验。不要将调试签名作为公开发行密钥。

`tool/capture_test.dart` 可生成真实 Flutter 页面截图，当前字体路径针对本机 Linux；运行 `flutter test tool/capture_test.dart`。截图中的任务由该工具单独创建，正式 App 默认无示例数据。

## iOS

源码包含 Runner 工程。须在 macOS / Xcode 上执行 `flutter build ios --release --no-codesign` 并按合法签名配置签署。当前包名 `top.yanjie233.jide`，与现有描述文件授权的 `com.9htgc.wt5m` 不同，签名时需要匹配。仓库不含用户证书、私钥、描述文件或推送凭据。此 Linux 环境未构建或验证 IPA。

GitHub Actions 工作流提供安卓 APK、Web 和未签名 iOS `.app` 的云构建入口；iOS 云构建尚未实际运行，未签名 `.app` 不能直接安装。
