# 测试版发布流程

## 版本与源码

Android 发布签名使用维护者未公开的本机 debug keystore；已比对历史 APK，指纹一致。Release 产物只上传匹配该签名的本机构建，GitHub CI 的 Android APK 使用临时 runner 密钥，仅作为 CI 验证，不上传为发行附件。日后轮换签名须使用新包名 / 安装说明，不能声称覆盖安装。不得把签名密钥提交 GitHub。iOS IPA 不签名。

更新 pubspec.yaml、server/__init__.py 和应用版本文案。build 单调递增，预发布标签如 v0.2.9-beta.1；iOS plist 用数值版本 0.2.9 / build 11，文件名保留 beta。

记录实际构建提交；若之后只改文档和证据，在发行 manifest 区分构建提交与发行提交。

## 验证与打包

运行 Flutter analyze / test、Python 测试、Android 原生测试及 lint，区分缺陷复现与修复。iOS 使用 macOS 编译设备版，核对 iphoneos、ARM64、版本和执行位。APK 核对签名与所有 JNI 架构；CI 临时签名不冒充旧安装可覆盖版本。

服务端包解压后实际启动 Uvicorn，检查健康、HTTPS 管理会话、配对、双设备同步、撤销、在线备份与恢复。运行 `python3 tool/check_repository.py` 及 `python3 tool/package_delivery.py`。扫描源码快照与 Git 全历史，精确注明公开指纹误报，不泛化忽略 token。

## 附件

Android ARM64 APK、iOS 未签名设备 IPA、完整源码 ZIP 与 manifest、服务端 ZIP、独立 SERVER_DEPLOYMENT.md、SHA256SUMS.txt、release-manifest.json。

对应源码、GPL 与第三方许可和二进制同时可取得。数据库、凭据、私钥、签名材料及缓存不得进入附件。

## 发布与读回

先建 draft + prerelease，上传准确附件集合，检查名称、字节数、SHA-256 与标签提交再发布。发布后查询 draft / prerelease / tag / assets，下载全部附件比对哈希，核对源码清单。

仓库已公开，默认分支 `main` 保存后续维护内容。已发布标签与附件保留对应版本的源码和证据；文档或资料整理不移动旧标签、不替换既有二进制。新版本按独立标签和附件集合发布，Release 不自动部署生产服务。
