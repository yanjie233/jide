# 记得云端服务

版本 `0.2.9-beta.1`，同步协议 `1`。Python 3.13、FastAPI 和 SQLite 为本人多设备提供同步、持久化 AI 作业和同源管理页。所有已配对设备共享一份任务空间，不是多人账号服务。

**安装和运维步骤单独整理在 [服务端部署指南](../docs/SERVER_DEPLOYMENT.md)。**

## 目录

- `app.py`：测试工厂 `create_app` 与生产入口 `production_app`。
- `manage.py`：初始化私有配置、SQLite 在线备份。
- `static/`：不依赖 CDN 的管理页面。
- `deploy/`：systemd、Nginx、示例配置和安装脚本。
- `requirements.lock.txt`：固定运行依赖；`requirements-dev.txt`：测试依赖。
- `tests/`：认证、CSRF、同步、AI 和运维命令回归。

## 本地运行

```sh
python3 -m venv .venv
.venv/bin/pip install -r server/requirements.lock.txt -r server/requirements-dev.txt
.venv/bin/python -m server.manage init --config .local/secrets.json
JIDE_CONFIG="$PWD/.local/secrets.json" JIDE_DB="$PWD/.local/state.sqlite3" .venv/bin/uvicorn server.app:production_app --factory --host 127.0.0.1 --port 44112 --workers 1
```

管理页 Secure cookie 需要 HTTPS。线上必须经过使用可信证书的 HTTPS 反向代理。

## API 摘要

- `GET /api/health`：健康、服务端版本与同步协议。
- `POST /api/admin/login` / `logout`：管理员会话，写请求需 CSRF。
- `POST /api/admin/pairing`：生成一次性配对码。
- `POST /api/pair`：配对后签发设备 token。
- `POST /api/sync`：按 cursor / revision 同步任务、冲突与 tombstone。
- `POST /api/ai/jobs`、`GET /api/ai/jobs/{id}`：持久化 AI 作业，按提交设备访问。
- 管理 API：设备撤销、概览、日志、AI 配置及测试、修改管理员密码；详细契约以 app.py 与测试为准。

AI 默认关闭，需管理员配置 HTTPS OpenAI 兼容端点、模型和 Key。Key 存在 SQLite，只返回是否已配置。作业请求 ID 复用可重试，约 7 天清理；任务执行属于单一进程，**仅支持一个 worker / 实例**。禁止配置多个 Uvicorn workers。

## 检查

```sh
.venv/bin/python -m pytest server/tests -q
curl --fail http://127.0.0.1:44112/api/health
```

项目自有源码采用 [GPL-3.0-only](../LICENSE)。数据库、管理员配置、AI Key、设备 token 和证书私钥不属于发布源码。
