# 验收证据索引

## 0.2.6 当前验证

`release-0.2.6/` 保存本轮输入框、中文时间、本地/云端 AI、岛汇总与展开详情的验证。后端 0.2.3 已实际部署；真实 App TLS 客户端与既有 GLM 完成一次隔离异步解析（标题买早餐、due=now+1小时），测试设备随后撤销。测试与构建日志包含 mock / 模拟器 / 真实上游的不同范围，应按各自说明使用。

- `flutter-test.log`、`backend-test.log`、`checks.json` 与 `TEST-*.xml`：最终完整回归与原生结果。
- `android-release.log`、`apk-signature.log`、`apk-verification.json`：最终构建、签名、ABI、版本与 AOT 端点核验。
- `device-acceptance.json`、`device-install.log`、`keyboard-device-check.json` 和 `keyboard-visible.png`：实际安装、设备 APK 哈希、启动及键盘可见性；不代表 HyperOS 真机通过。
- `download-verification.json`：完整 HTTPS 下载的大小与哈希回读核验。
- `cloud-deploy.json`、`app-tls-live-ai.log`：部署源码回读与真实 App 客户端 AI 往返，未保存凭据。
- `source-review-initial.json`、`native-review-initial.json` 为初审发现的两处 P2；它们已修复，最终限定复审见 `boundary-review-final.json`，回归覆盖正文“小周1小时后”和前台详情时间刷新。初审与最终验证分开保留。
- `secrets-scan.json`：当前 255 个源码文件的 gitleaks 检查范围。原始扫描返回 3 项，均为 `apk-signature.log` 中公开签名公钥的哈希，逐项复核后确证凭据为 0；保留原始 exit code 和误报解释。完整源码、Release 和本地临时工具的范围见项目交接说明。

## 0.2.5 交接重新执行（2026-12-13）

`handoff/`：

- `flutter-analyze.log`：No issues found。新增显式诊断脚本后的复查为 `flutter-analyze-with-diagnostics.log`，同样无问题。
- `flutter-test.log`：68 项完整 Flutter 测试通过，包含 SDK26 边界。
- `backend-test.log`：36 项后端测试通过，1 条 TestClient 依赖弃用警告。
- `native-test-and-lint.log`：使用项目规定的 AGP 参数与 init script，原生测试 / Release lint 通过。
- `TEST-*.xml`：原生 9 项（旧 SDK 门槛 2、任务策略 4、Root 身份解析 3），无失败。
- `lint-summary.json`：0 errors / 18 warnings，保留警告类别和位置。
- `source-review.json`：独立业务源码复审发现四项未修复逻辑缺陷；不应把现有测试通过等同于审查通过。
- `tools-review.json`：交付打包与参数化设备脚本的独立只读复审通过；审查时旧归档已在最终交付前重新打包。设备脚本只核对 versionCode，且清除发生在通知到期后，不能据此断言已校验 versionName 或清除了活跃通知。参数化设备流程仍未重跑。
- `known-issues-reproduction.log`：当前源码四项错误行为的隔离复现成功；脚本在 `tool/diagnostics/known_issues_test.dart`，不是修复通过证明。
- `ci-utc-test-before.log`：首次主分支 CI 的原始失败，固定本地时间断言在 UTC 时区错差 8 小时。
- `ci-utc-test-after.log`、`ci-shanghai-test-after.log`：修正为比较同一 UTC 时刻后，三个异步 AI / 组件测试在两种时区均通过。
- `ci-utc-full-after.log`：时区断言修正后的 UTC 全量测试，68 项全部通过。
- `ci-build-success.json`、`ci-build-success.log`：run 49049188827 的三个 job 全部成功，保留实际构建提交、68/36 项测试、Android 原生测试 / release / lint、Web、iOS 未签名构建输出及云端产物哈希。CI APK 签名不同于已交付 APK，未做新设备验收。

测试默认不写生产服务器。部分文件为 UP-TO-DATE 是 Gradle 对未改源码的增量判断，不能冒称进行了新设备验收。

## 已交付 0.2.5 的构建与设备证据

`release-0.2.5/`：

- `android-release.log`：构建、原生测试、lint 的原始输出。
- `flutter-test-before-sdk26-boundary.log`：SDK26 页面补充前的 67 项全量通过。
- `sdk26-boundary.log`：追加边界后岛模块 5 项通过。
- `flutter-analyze.log`：当时静态检查。
- `device-test.log`、`device-acceptance.json`：Google Android 15 userdebug 模拟器，安装哈希、普通及特权入口通知和后台到期。
- `verify_original.py.txt`：当时实际运行的脚本，按文本保存以区分历史证据和当前工具。它含当时机器路径；可参数化版本为 `tool/verify_island_emulator.py`。

完整结构化摘要在根目录 `artifacts/jide-island-acceptance-0.2.5.json`。其中 `/root/...` 为证据产生时的机器位置，以上副本可随源码取得；个人 Telegram 路由 ID 已省略。

## 历史云端验收

`artifacts/jide-cloud-acceptance.json` 对应客户端 0.2.3 / 服务端 0.2.2 的真实 HTTPS 配对、双设备同步和真实上游 AI 验收。该历史交接没有写入生产服务；0.2.6 的当前真实验证见上方独立目录。

## 明确不包含

原始个人数据库、配置密钥、配对 JSON、管理员 cookie、签名材料、可能包含配对码的管理截图、完整系统 dumpsys 和聊天历史未上传。保留的是经检查的相关构建 / 测试日志与验收摘要。

这些证据不证明 Android 7 真机、HyperOS SystemUI 超级岛、Magisk / KernelSU 应用授权或长时间后台行为已经通过；这些边界请继续真机验证。
