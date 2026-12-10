# 记得 · 云同步版交付记录

## 当前版本

- 源码版本 `0.2.1+3`；Android 包名 `top.yanjie233.jide`，显示名“记得”，版权 `@ Yanjie233`。
- 安装包：`artifacts/jide-cloud-0.2.1.apk`，21,133,580 bytes。
- SHA-256：`e3d6dd51ce24a47721bb4f8dcd3ef16da3b1df85b6017523a889bd2f85a0e0ea`。
- 使用本机 debug 证书，v2/v3 签名有效。证书 SHA-256 `0dc0a3a1d2966fe81f1d0098a64b21a3020cff285513aa1a25fd629630e83a36` 与上一版交付一致。
- Flutter AOT 为 `arm64-v8a`；部分 JNI 依赖另含其他 ABI。通知图标 `ic_stat_jide` 已在最终资源表校验存在。
- 本记录替代 `0.2.0+2`；修复空轮询期间两端并发修改导致下一轮覆盖云端的边界。

## 已实现

- 本地优先任务同步：任务、完成、取消、删除和撤销；离线修改保留，恢复网络后重试。
- 首页搜索左侧三态图标：已同步 / 同步中 / 同步失败，点击手动同步，未配对进入连接设置。
- 默认自动同步，本地变更约 700ms 后上传，App 打开期间每 30 秒检查，恢复前台时检查。
- 云端与 App 内两种 OpenAI 兼容 AI，严格校验格式；AI 结果先本地持久化，再上传云端。
- App AI 超时 1–120 秒，默认 20 秒；失败、超时、未配置或不合格结果会提示并使用本地解析，迟到结果不再创建重复任务。
- 云端 FastAPI + SQLite 管理页：密码登录、一次性设备配对、撤销设备、统计/记录、AI 配置与测试、修改密码。
- 管理员密码只保存 scrypt 哈希，设备令牌和 App AI Key 使用平台安全存储；仓库不含运行凭据。
- 保留既有 UI 变更：任务卡片无完成对勾、右滑到底完成/3 秒撤销、无灰色教程块、无时间筛选收入右侧菜单。
- Android / iOS 本地通知调度接线；通知操作和后台表现仍须真机验证。

## 验证结果

- 完整 37 项 Flutter 测试通过：`proc_28132bbb1dd5`，`00:28 +37: All tests passed!`。
- `flutter analyze`：`No issues found! (ran in 5.5s)`。
- 后端 4 项 pytest 通过；仅测试库弃用提示。
- 真实公网 HTTPS 双设备验收：一次性配对、上传/下载、重复去重、完成/删除传播、撤销令牌、退出登录全部通过。测试任务已删除。
- 修复后的 App 实际 TLS 客户端：公网配对、AI 未配置回退、上传/下载/删除通过，`tool/live_cloud_test.dart` exit 0。
- 管理页 Playwright：手机 393px、桌面 1366px 均无横向溢出，无脚本异常；错误密码、登录、配对、AI 配置/未配置错误、退出登录通过。
- 页面截图测试通过：`tool/capture_test.dart`，`00:05 +1: All tests passed!`。
- Android 最终构建：`proc_0618430cc0ea`，`BUILD SUCCESSFUL in 3m 32s`，285 tasks。
- Web 0.2.1 构建：`proc_c48eca84feaa`，`✓ Built build/web`，70.4s。
- 对 133 项 Git 文件扫描未发现私钥、常见生产令牌、生产管理员密码或已列出的危险执行/SQL拼接模式。
- 已用先失败后通过的回归修复重新配对地址/凭据混用、冲突期间编辑覆盖远端、无效 AI 日期被自动换算。最终独立复核另发现空轮询期间的并发编辑边界，已增加覆盖云端编辑和云端删除两种分支的回归并修复。
- 早期审查因上游模型过滤中断；后续限定范围独立复核未发现后端同步事务或上游失败返回的明显功能阻断。范围外安全性及真机表现没有据此保证。

## 线上服务

- 临时管理地址：`https://[2409:8a55:864:d9d1:3e15:c2ff:fec2:ba]:44111`。
- `jide-cloud` systemd 服务以独立用户运行，nginx HTTPS 44111 代理 `127.0.0.1:44112`，开机启动。
- 源码 `/opt/jide-cloud/server`；venv `/opt/jide-cloud-venv`；配置 `/etc/jide-cloud/secrets.json`；数据库 `/var/lib/jide-cloud/state.sqlite3`。
- systemd 设置 `NoNewPrivileges`、`ProtectSystem=strict`、`ProtectHome`；只有私有数据库目录可写。
- TLS 暂用含公网 IP 的自签名证书。App 追加公开证书到系统根信任，保留主机名与证书校验；浏览器有证书提示。
- `/downloads/` 对应 `/opt/jide-cloud/downloads/`。上传使用 `.pending` 文件，校验哈希后再更名为正式 APK。
- 直链 `https://[2409:8a55:864:d9d1:3e15:c2ff:fec2:ba]:44111/downloads/jide-cloud-0.2.1.apk` 已完成严格 TLS 全量下载校验，21,133,580 bytes 与本地 SHA-256 一致；HTTP 200、Range 206、APK MIME 均正确。临时传输监听已关闭。
- 域名映射后需部署匹配域名的可信证书，在 App 更新地址并重新配对。
- SSH 私钥、管理员哈希和测试登录资料仅位于仓库外私密 scratch，不得提交。

## 工具链与命令

Flutter 3.50.1，Dart 3.14.0，Java 21，Gradle 9.5.0，AGP 9.3.2。SDK `/root/android/sdk`；NDK 28.2.13676358；平台 35/36；CMake 3.22.1；build-tools 36.0.0。

在 `android/` 中执行：

```sh
CI=true ANDROID_HOME=/root/android/sdk ANDROID_SDK_ROOT=/root/android/sdk ./gradlew :app:assembleRelease -Ptarget-platform=android-arm64 -Pflutter.internal.agpVersion=9.3.2 -I ../tool/build-network.init.gradle --no-daemon
```

Flutter 可靠入口：

```sh
CI=true FLUTTER_SUPPRESS_ANALYTICS=true /opt/flutter/bin/cache/dart-sdk/bin/dart /opt/flutter/bin/cache/flutter_tools.snapshot --suppress-analytics --no-version-check test --reporter expanded
```

Google Maven 的机器网络限制通过 `tool/build-network.init.gradle` 处理。CI 使用相同 Gradle 入口，固定 Android packages，Web 跳过无关 wasm dry run。

## 主要文件

- `lib/cloud_controller.dart`：安全凭据、自动同步、配对、AI等待和回退。
- `lib/sync_engine.dart`：revision / cursor / 删除记录 / 冲突副本。
- `lib/ai_parser.dart`：OpenAI兼容请求、严格任务/日期校验、超时。
- `lib/connection_page.dart`：云端、AI 与超时配置。
- `lib/network_client_io.dart`：系统信任根与公开 bootstrap 证书。
- `lib/domain.dart`：本地模型、持久化、快录、周期与备份。
- `lib/local_reminders.dart`、`reminder_planner.dart`：本地通知接线和计划。
- `server/app.py`、`server/static/`、`server/deploy/`：服务器、管理页和部署模板。
- `.github/workflows/build.yml`：后端测试、Android/Web 和未签名 iOS 编译。

## 验收边界

- 尚未在用户 Android 真机安装；系统通知、后台限制与实际声音/震动需用户实测。
- 尚未提供真实 AI 上游 endpoint/model/key，不能宣称真实模型已接通。接口格式、时区、超时和回退已受控验证。
- 云构建已补入 Gradle wrapper。0.2.1 提交 `c9f828a` 对应运行 `48602382979` 已全部成功：后端测试、Android release、Web release、未签名 iOS 编译与产物上传。完整本地测试和本地 Android/Web 构建也通过。未签名 iOS 包不能直接安装。
- Runner bundle ID 为 `top.yanjie233.jide`，与用户原描述文件授权包名不匹配，签名需单独处理。
- 当前为单人任务空间，所有配对设备访问同一份任务。
