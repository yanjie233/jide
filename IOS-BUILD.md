# iOS 构建与签名

测试版客户端 `0.2.9-beta.1+11`，iOS bundle `top.yanjie233.jide`，CFBundleShortVersionString `0.2.9`，build `11`，最低 iOS 15，ARM64。

**Release IPA 未签名，不能直接安装；尚未在真实 iPhone 或 iPad 安装验证。** 构建、模拟器与真机证据分别列于 [SELF-BUILD.md](SELF-BUILD.md)。

iOS 26 起顶部操作区和快录背景使用 `UIGlassEffect`、底栏使用原生 `UITabBar`；旧系统走兼容路径，代码在 `ios/Runner/GlassViews.swift`。iOS 没有 Android 桌面组件、WorkManager、小米焦点或 Root 功能，也没有 iOS Widget、ActivityKit、APNs。

## Actions 云构建

[build.yml](.github/workflows/build.yml) 的 `ios-unsigned` 在 macOS runner 执行：

```sh
flutter pub get --enforce-lockfile
flutter build ios --release --no-codesign --build-name 0.2.9 --build-number 11
```

流程将设备版 `Runner.app` 放进 `Payload/`，验证 plist 的 `DTPlatformName=iphoneos`、包名、ARM64、主程序和 framework 执行权限，并确认没有 provisioning profile，然后打包为 IPA。模拟器 app 不能伪装成设备 IPA。

有仓库访问权限时，可在 Actions 页面运行 Build Jide，或：

```sh
gh workflow run build.yml --repo yanjie233/jide --ref main
```

下载 `jide-ios-unsigned` artifact，解开外层 ZIP 得到 IPA。外层 artifact 与 IPA 是不同字节流；以 Release 的 `SHA256SUMS.txt` 核对内部 IPA。

## 手动打包

需 macOS、兼容 Flutter 3.50.1 的 Xcode 和设备 SDK。构建后使用全新目录：

```sh
mkdir -p build/ipa-staging/Payload
ditto --norsrc build/ios/iphoneos/Runner.app build/ipa-staging/Payload/Runner.app
```

核对主程序和 framework 架构及执行权限后，在 staging 目录 ZIP `Payload/`。不要将 `Runner.app.zip` 只改扩展名为 `.ipa`。

## 自行签名

在 `ios/Runner.xcworkspace` 配置自己的 Apple Developer Team、获授权 App ID、证书与 matching provisioning profile：

```sh
flutter build ipa --release --build-name 0.2.9 --build-number 11
```

也可用支持目标能力的侧载工具签署未签名设备 IPA。证书、描述文件、私钥和账号信息不进 Git 或 Release。没有对应材料只能交付未签名包，不能声称可直接安装或已上架。

真实设备验收还需检查启动、本地保存、通知权限、云端配对、浅深色、键盘和列表末项交互。
