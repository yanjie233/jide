# 开发工具索引

工具链和完整检查命令见 [开发文档](../docs/DEVELOPMENT.md)，发布步骤见 [RELEASING.md](../docs/RELEASING.md)。从仓库根目录运行下列命令，Android Gradle 命令除外。

## 日常检查与打包

- `check_repository.py`：检查 Git 索引文件、客户端 / 服务端版本和 Markdown 本地链接。
- `package_delivery.py`：要求工作树干净，生成完整源码、独立服务端、逐文件 manifest 和 SHA-256 清单。提供 `--apk` 与 `--ipa` 时组装完整发布附件；未提供时仅生成源码预检包。
- `tests/`：打包、逐文件校验、敏感文件排除和脏工作树拒绝的回归。
- `build-network.init.gradle`：项目 Android 构建使用的仓库配置，调用方式见开发文档。

```sh
python3 tool/check_repository.py
.venv/bin/python -m pytest server/tests tool/tests -q
python3 tool/package_delivery.py --out build/source-preflight
```

提交源码和证据后再运行打包器。源码预检包不包含 Android / iOS 二进制，不能作为完整客户端发布结果。

## 诊断与验收

- `diagnostics/known_issues_test.dart`：隔离存储下复现 H001 / H003 / H004，并验证 H002 回归。通过表示与已记录结果相符，不能将其统称为问题已修复。
- `live_cloud_test.dart`：显式选择的真实 HTTPS 配对、AI 和同步检查。仅在已获授权的隔离服务上使用，通过 `JIDE_LIVE_PAIR` 指向不入库的私有 JSON 文件；未设置时跳过。
- `verify_island_emulator.py`：安装 APK 并检查通知、Root 诊断和通知到期。仅用于独立 Google API 35 userdebug 模拟器，要求脚本中的分辨率与设备条件；不要在个人手机上运行。当前版本参数校验不接受 beta 后缀，不作为本版 beta 的通用验收入口。

## 资源与截图

- `make_icons.py`：依赖 Pillow，重新生成 Android / iOS / Web 图标，会修改已跟踪资源。
- `capture_test.dart`：用隔离测试数据生成界面截图，输出到 `JIDE_CAPTURE_DIR` 或本地 `artifacts/`。字体和 Flutter Material Icons 路径需与本机一致。
- `preview_sheet.py`：依赖 Pillow 和中文字体，将 `artifacts/` 中的截图拼成预览图；需先生成输入截图。

截图生成成功不证明设备显示效果。发布前人工检查画面、数据来源与隐私；临时截图不提交。
