# 构建与验证状态

当前测试版为 `0.2.9-beta.1+11`，服务端 `0.2.9-beta.1`，同步协议 `1`。本页区分本版与历史证据，最终附件校验和来源见 Release 的 `release-manifest.json` / `SHA256SUMS.txt`。

## 本版范围

开源许可证与文档重写，移除个人默认服务器和额外信任证书，补充服务端配置初始化、SQLite 在线备份、独立部署文档及完整源码 / 服务端打包。未将 H001 / H003 / H004 的业务修复纳入本轮。

本版验证明细保存在 [release-0.2.9-beta.1](docs/evidence/release-0.2.9-beta.1/)，以该目录真实记录为准。发行 APK、IPA、源码与服务端 ZIP 随同一个 Release 提供。

## 签名与设备

Android 测试版使用本机 debug signing，发布前比对旧 APK 的签名和新包版本 / ABI；Actions 临时 debug 证书不保证可覆盖。iOS 设备包未签名，需要自行签名，尚无真实 iPhone / iPad 安装记录。

HyperOS 真机上岛、Magisk / KernelSU 应用授权、Android 7 真机、长期后台及实际 GPU 折射仍未验收。编译、mock、模拟器和真机结果分别说明。

## 0.2.8 历史基线

Flutter 179 项通过、Android 原生 31 项、lint 0 错误 / 15 警告。Android 15 只读模拟器从 0.2.7 覆盖升级后保留 4 条旧测试待办；点击 / 拖动导航、深浅色、快录键盘、保存和冷启动已验收，崩溃缓冲无新增记录。模拟器软件渲染不代表真机 GPU。

iOS 0.2.8 设备 IPA 云编译成功，验证包名、版本、ARM64、设备平台与可执行位；iOS 26 预览来自模拟器，没有签名及真机安装。历史构建记录见 [run 49477002732](https://github.com/yanjie233/jide/actions/runs/49477002732)。

## 公开仓库维护

`main` 上的文档导航、贡献入口和历史证据目录已按公开仓库整理。此次维护不改变客户端 / 服务端行为或版本；`v0.2.9-beta.1` 标签和 Release 附件继续对应各自记录的构建提交。新提交的检查结果见 [Actions](https://github.com/yanjie233/jide/actions/workflows/build.yml)。

## 资料边界

二进制放 Release，Git 保存源码、资源与脱敏证据。配置、数据库、私钥与签名材料不进入发行。当前 Release 不更新既有生产服务。部署自己的服务器请按 [独立指南](docs/SERVER_DEPLOYMENT.md)，不要复制历史机器位置或服务地址。
