# iOS 构建说明

## GitHub Actions

`.github/workflows/build.yml` 的 `iOS unsigned` job 会在 macOS runner 上执行：

```sh
flutter build ios --release --no-codesign
```

产物是未签名的 `Runner.app` 压缩包，不能直接安装到 iPhone。需要在 macOS/Xcode 中使用与 `PRODUCT_BUNDLE_IDENTIFIER` 匹配的签名配置重新构建或签名。

当前 Runner bundle ID 是 `top.yanjie233.jide`。已有描述文件授权的包名不同，不能直接用于本工程；不要把描述文件、证书、私钥或 APNs 密钥提交到仓库。

## 真正可安装版本

需要用户提供或在 Apple Developer 账号中配置：

- App ID：`top.yanjie233.jide`
- 开发/发布证书
- 匹配的 provisioning profile
- 如接入 Widget/共享数据，再配置 App Group 和扩展签名

获得这些材料后，在 macOS 执行：

```sh
flutter pub get
flutter build ipa --release
```

没有 macOS/Xcode 时，本机只能验证 Dart/Flutter 代码，不能声称已生成或安装 IPA。
