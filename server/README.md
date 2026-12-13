# 记得云端服务

FastAPI + SQLite，服务端健康版本 `0.2.3`、同步协议 `1`。管理网页与 API 共用 HTTPS 来源。完整项目交接见 [AI_HANDOFF.md](../AI_HANDOFF.md)，架构见 [docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md)。

## 目录

- `app.py`：认证、一次性配对、revision 同步、删除记录、OpenAI 兼容代理。
- `static/`：无外部 CDN 的管理页。
- `deploy/`：systemd、nginx 和安装脚本模板。
- `tests/`：认证 / CSRF / 特殊字符密码 / 双设备同步 / AI 校验。

## 配置与启动

安装 `requirements.txt` 中的依赖。创建仓库外配置 JSON，内容只有 `admin_password_hash`，哈希可在 Python 中生成：

```python
import getpass, json
from pathlib import Path
from server.app import hash_password
path = Path('/etc/jide-cloud/secrets.json')
path.write_text(json.dumps({'admin_password_hash': hash_password(getpass.getpass('管理员密码: '))}))
path.chmod(0o600)
```

不要把密码拼入 shell、仓库或 URL。生产部署配置目录 `root:jide-cloud 750`，配置文件 `root:jide-cloud 640`，数据库目录只允许服务用户访问。`deploy/install.py` 从 `/opt/jide-cloud/server/deploy/` 安装并验证 nginx、启动服务，适合已准备 Python venv、nginx 和 TLS 证书的主机。

```sh
JIDE_CONFIG=/etc/jide-cloud/secrets.json JIDE_DB=/var/lib/jide-cloud/state.sqlite3 /opt/jide-cloud-venv/bin/uvicorn server.app:production_app --factory --host 127.0.0.1 --port 44112
```

`deploy/nginx.conf` 监听 44111，代理回环 44112。证书路径 `/etc/jide-cloud/server.pem` 与 `/etc/jide-cloud/server.key`。保留其他站点配置，不覆盖已有服务。首次上线后检查 systemd、`nginx -t`，并从外部执行带 `--cacert` 的 HTTPS 健康探测。

## 使用与安全边界

- 管理员登录后生成配对码；24 小时有效且只能用一次。设备获得独立 Bearer 令牌，后台可撤销。
- 管理员 Cookie 为 Secure / HttpOnly / SameSite Strict。写接口同时校验 CSRF 和来源，SQL 使用参数绑定，页面用 textContent 展示内容。
- 所有配对设备属于同一份个人任务空间；不是多租户账号系统。仅给自己的设备配对。
- 同步以 revision 检查冲突，删除使用 tombstone。恢复数据库应保留 meta / tasks 的一致性；云端版本小于设备 cursor 时设备会提示重新配对。
- AI 默认关闭；填写 HTTPS OpenAI 兼容地址（含 API 前缀，例如 `/v1`）、模型、Key 后启用。「测试解析」不创建任务。
- 管理页可直接编辑“任务解析提示词”，最多 12000 字；首次及留空使用内置中文提示词。“恢复默认提示词”后需保存；测试使用已保存的提示词与时限，不创建任务。
- 固定 JSON 字段 / 日期 / 时区约束会附加到自定义提示词后。可选 anchor / note / repeat 的 null 按无地点、无备注、不重复兼容，due 保持带时区的分钟或秒精度校验；失败区分网络、超时、HTTP、截断和字段错误，只输出脱敏诊断。
- 新 AI 配置和请求默认 60 秒。App 的异步作业至少申请 60 秒，上游实际时限仍取设备请求与服务器设置的较小值；原有显式服务器配置不会被升级覆盖。
- AI Key 保存于受文件权限保护的数据库，管理接口只返回 has_key，不返回密钥。空 Key 保留已有值；勾选清除才删除。
- SQLite 运行目录包含任务、AI 配置和会话，应限制访问。使用 sqlite3 backup API 做一致性备份，不在服务运行时只复制主数据库文件而忽略 WAL。
- 绑定域名后用可信证书替换自签名证书，更新 nginx，再在 App 中修改地址和重新配对。

## 检查

```sh
python -m pytest server/tests -q
systemctl status jide-cloud
journalctl -u jide-cloud -n 80 --no-pager
curl --cacert /path/to/public-cert.pem https://HOST:44111/api/health
```

健康响应包含 `ok: true`、`service: jide-cloud`、`version: 0.2.3`、`protocol: 1`。历史客户端 0.2.3 的真实公网验收覆盖配对、上传下载、完成 / 删除传播、重复请求、撤销访问、登录退出，以及已配置上游的真实异步 AI 结果，记录见 `../artifacts/jide-cloud-acceptance.json`。它不代表当前服务器状态；交接时默认仅运行隔离测试，详见 `../SELF-BUILD.md`。

## 异步 AI 作业

- `POST /api/ai/jobs` 以 202 返回作业编号；请求的 `request_id` 为 16–96 位 ASCII 字母、数字、下划线或连字符。设备应持久化此编号并重复使用，网络重试不创建新作业。
- `GET /api/ai/jobs/{id}` 返回 `queued / running / completed / failed` 和经过严格校验的结果。只能读取提交设备的作业；同 ID 的其他设备提交返回 409。
- 请求和结果存 SQLite，保留 7 天；终态清除原始请求数据。启动迁移旧表并恢复待执行作业；设备与 generation 共同约束最终写回，过期作业的迟到结果不会串入复用 ID。
- 全局并发上限为 3，排队不占用上游超时；实际请求的时限取服务器配置与设备请求中较短值。SQLite 锁有限重试，持续失败保留请求，在后续 GET / 同 ID POST 时恢复。
- 当前调度只支持单个 uvicorn worker；不要增加 `--workers` 或多实例共享同库，执行状态的内存索引用于识别无人执行的作业。
- App 前台快速检查，Android WorkManager 联网时按最短 15 分钟周期检查；系统可继续延迟。用户编辑、完成、删除后本地拒绝迟到覆盖。
- 运行目录备份必须使用 SQLite backup API，包含 `ai_jobs`。不要将数据库、AI Key、管理员密码或会话放进下载目录或 Git。
