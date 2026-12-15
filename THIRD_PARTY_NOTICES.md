# 第三方组件与许可证

项目自有源码使用 [GPL-3.0-only](LICENSE)。依赖、SDK 和移植算法保留各自版权；本项目的 GPL 声明不替代第三方许可证。

## Glasmio

Android 玻璃折射与拖动指示器参考 [NEORUAA/Glasmio](https://github.com/NEORUAA/Glasmio)，固定参考提交 `c0c1950b757e48cba9e44ec153e54452b48d37a3`，Apache-2.0。修改涉及将 Kotlin 的边缘位移、胶囊形状和手势锚点适配到 Flutter Runtime Shader。没有包含上游字体和符号数据。

完整上游许可证、版权和修改说明随应用资源分发，见 [assets/licenses/Glasmio.txt](assets/licenses/Glasmio.txt)。本项目的实现位于 `lib/android_glass.dart` 和 `shaders/glasmio_lens.frag`。

## 客户端依赖

Flutter / Dart SDK 使用其发行版附带的许可证。直接依赖及解析后的版本以 `pubspec.yaml`、`pubspec.lock` 为准；`material_ui`、HTTP、通知、安全存储、桌面组件、SQLite 等组件的许可文本由 Flutter 的 `NOTICES.Z` 机制随构建分发。`workmanager` 使用 MIT，`flutter_timezone` 使用 Apache-2.0，`sqlite3` 使用 MIT，其他组件分别保留 BSD、MIT、Apache 等原许可。

Linux 开发依赖链中的 `dbus` 使用 MPL-2.0；本轮仅交付 Android / iOS 客户端，不将该依赖误标为客户端 GPL 源码。重新发布其他平台时，应审查最终依赖集合和对应许可要求。

## 服务端依赖

FastAPI 使用 MIT，Uvicorn 和 HTTPX 使用 BSD-3-Clause。间接依赖的精确版本记录在 `server/requirements.lock.txt`。分发自行制作的二进制、容器或依赖副本时，需保留各组件的许可证及版权声明；本次服务端附件提供项目源码和依赖安装清单。

## 重新分发

修改后分发项目时应保留 `LICENSE`、`NOTICE`、本文件和第三方许可，并向接收二进制的人提供相应版本的完整对应源码及构建方法。源码包包含 Android / iOS 工程、本地插件、Shader、资源、服务端和构建脚本。品牌归属行 `@ Yanjie233` 不代表第三方代码由本项目独立创作。
