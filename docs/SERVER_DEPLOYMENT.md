# 服务端部署指南

本文对应 Jide **0.2.9-beta.1**，同步协议 **1**。目标是本人多设备自托管：Python 3.13 + FastAPI + SQLite，Nginx 提供 HTTPS，systemd 守护单个 Uvicorn worker。无需 MySQL、Redis、Docker 或 Node.js。

所有配对设备共享同一份任务空间。不要把配对码发给其他人；本服务没有多人账号或租户隔离。安装前了解 [隐私](PRIVACY.md)、[安全边界](../SECURITY.md) 和 [已知问题](KNOWN_ISSUES.md)。

## 1. 准备条件

下面按 Debian 13 编写，需要 sudo / root、Python 3.13、可解析到服务器的域名，以及可以从公网访问的 TCP 80 / 443。其他发行版需调整包管理命令；Python 版本不要依赖系统猜测。

示例域名一律为 `cloud.example.com`，**执行前替换成你自己的域名**。若配置 AAAA，IPv6 必须实际可达；否则删除错误 AAAA。已有网站共用 Nginx 时只新增本服务配置，不覆盖其他站点。

```sh
sudo apt-get update
sudo apt-get install -y python3.13 python3.13-venv nginx certbot unzip curl ca-certificates
```

此处未给所有主机承诺固定内存和容量。AI 在外部接口执行，本机保存请求与 SQLite；按任务量、日志与备份规模监控磁盘。确认 44112 不对公网开放，云安全组和主机防火墙仅开放所需入口。

## 2. 下载与核验

从 [Release](https://github.com/yanjie233/jide/releases/tag/v0.2.9-beta.1) 下载 `jide-server-0.2.9-beta.1.zip` 和 `SHA256SUMS.txt`。仓库和 Release 已公开，可直接使用浏览器下载；已配置 GitHub CLI 的使用者也可运行 `gh release download`。公开附件无需在 URL 中携带 token。

```sh
sha256sum jide-server-0.2.9-beta.1.zip
unzip -t jide-server-0.2.9-beta.1.zip
```

将打印哈希与 SHA256SUMS 中同名行核对。完整附件同时下载时可用 `sha256sum -c SHA256SUMS.txt`。ZIP 顶层为 `jide-server/`，保留 server/、docs/ 和许可证；不要只复制 app.py。

```sh
unzip jide-server-0.2.9-beta.1.zip
sudo install -d /opt/jide-cloud
sudo cp -a jide-server/. /opt/jide-cloud/
cd /opt/jide-cloud
sudo python3.13 -m venv /opt/jide-cloud-venv
sudo /opt/jide-cloud-venv/bin/pip install -r server/requirements.lock.txt
```

源代码由 root 管理，服务用户只需读取。可在隔离环境安装 requirements-dev.txt 并运行 `python -m pytest server/tests -q`，生产运行不需要 pytest。

## 3. 用户、目录与私有配置

首次安装创建无登录服务账户。若账户已存在，跳过 useradd：

```sh
sudo useradd --system --home /var/lib/jide-cloud --shell /usr/sbin/nologin jide-cloud
sudo install -d -o root -g jide-cloud -m 0750 /etc/jide-cloud
sudo install -d -o jide-cloud -g jide-cloud -m 0700 /var/lib/jide-cloud
sudo /opt/jide-cloud-venv/bin/python -m server.manage init --config /etc/jide-cloud/secrets.json
sudo chown root:jide-cloud /etc/jide-cloud/secrets.json
sudo chmod 0640 /etc/jide-cloud/secrets.json
```

init 交互读取两遍管理员密码（至少 12 字符），保存 scrypt 哈希，不回显密码，拒绝覆盖已有配置。自动化可以用 `--password-file` 读取预先以 0600 创建的私密文件；不要把密码作为命令参数、环境日志或 shell 历史。

配置 JSON 的结构见 `server/deploy/secrets.example.json`，它只是说明，不能直接复制为有效配置。当前登录依据 admin_password_hash；session_secret 是初始化生成的预留字段，不代表会话由它加密。浏览器会话实际存 SQLite。不要修改 hash 文本来设置新密码，登录后使用管理页修改密码。

运行路径：

- `/opt/jide-cloud`：发布源码和静态页面。
- `/opt/jide-cloud-venv`：该版本运行依赖。
- `/etc/jide-cloud/secrets.json`：私有管理员配置。
- `/var/lib/jide-cloud/state.sqlite3`：任务、设备、会话、AI Key 和作业；可能还有 -wal / -shm。

数据库与备份没有透明加密，服务器管理员可读取。不要放进 Nginx 下载目录、Git、Release 或公共网盘。

## 4. 启动 systemd 服务

```sh
sudo install -m 0644 server/deploy/jide-cloud.service /etc/systemd/system/jide-cloud.service
sudo systemctl daemon-reload
sudo systemctl enable --now jide-cloud
sudo systemctl status jide-cloud --no-pager
curl --fail http://127.0.0.1:44112/api/health
```

正常健康结果：

```json
{"ok":true,"service":"jide-cloud","version":"0.2.9-beta.1","protocol":1}
```

模板绑定 `127.0.0.1:44112`，读取 JIDE_CONFIG / JIDE_DB，使用 **--workers 1**，仅信任 loopback 代理头，限制可写目录并设置 UMask。异步 AI 执行归属依赖进程内索引，不能增加 worker 或运行多实例共享同库。

HTTP 回环用于健康检查，管理登录使用 Secure cookie，需完成 HTTPS 后再操作。若放到自定义目录，必须相应更新 WorkingDirectory、ExecStart、环境变量和 ReadWritePaths。

## 5. 域名和 HTTPS

先为 ACME challenge 准备 Web 根目录：

```sh
sudo install -d -m 0755 /var/www/letsencrypt
sudo editor /etc/nginx/sites-available/jide-cloud
```

首次申请证书时该文件先只包含下面的 HTTP server，并将域名替换为实际值：

```nginx
server {
    listen 80;
    listen [::]:80;
    server_name cloud.example.com;
    location /.well-known/acme-challenge/ {
        root /var/www/letsencrypt;
    }
    location / { return 404; }
}
```

```sh
sudo ln -s /etc/nginx/sites-available/jide-cloud /etc/nginx/sites-enabled/jide-cloud
sudo nginx -t
sudo systemctl reload nginx
sudo certbot certonly --webroot -w /var/www/letsencrypt -d cloud.example.com
```

然后把 `server/deploy/nginx.conf` 的完整内容放到该站点文件，替换 **server_name 和证书路径** 中的域名。模板由 443 代理到 127.0.0.1:44112，80 保留 challenge 并重定向到 HTTPS。Host 保留客户端端口，转发来源与协议，AI 读取超时 130 秒。

```sh
sudo nginx -t
sudo systemctl reload nginx
curl --fail https://cloud.example.com/api/health
sudo certbot renew --dry-run
```

用你发行版的 certbot 定时器负责续签；证书更新后需 reload Nginx，可安装 deploy hook：

```sh
sudo install -d /etc/letsencrypt/renewal-hooks/deploy
sudo editor /etc/letsencrypt/renewal-hooks/deploy/reload-nginx
```

脚本内容：

```sh
#!/bin/sh
nginx -t && systemctl reload nginx
```

设为 0755，再检查 `systemctl list-timers '*certbot*'`。本项目客户端不附带个人自签名证书，应使用系统信任的完整证书链，不要用 curl -k 或关闭主机名校验来假装 TLS 正常。

`server/deploy/install.py` 是给已准备完成主机的辅助脚本，会复制源码中的 Nginx 模板并重启服务。它不安装依赖、不申请证书、不填域名；若使用必须先把模板改成真实配置。推荐按上述手动步骤审查后安装。

## 6. 登录、配对和 AI

1. 浏览器打开 `https://cloud.example.com/`，用初始化密码登录。
2. 生成一次性配对码；默认 24 小时有效，使用一次即失效。
3. App「设置 → 云端同步与 AI」填写同一 HTTPS 地址、设备名称、配对码并连接。
4. 用一条无隐私测试任务核对同步，管理台撤销不再使用的设备。

发行版没有默认云端。Android、iOS 都填自己的服务地址；旧自签名部署须迁到可信 HTTPS。恢复旧库或切换服务前先读 H001，旧 cursor 可能使重配对失败。

AI 默认关闭。在管理页填写 OpenAI 兼容 HTTPS base URL（例如带 /v1）、模型和 Key，再启用。测试解析不创建任务。可编辑中文任务提示词，固定字段和日期约束仍保留。Key 保存到数据库，读取接口只显示是否存在；空 Key 保留旧值，勾选清除才删除。

作业返回 202 后异步执行，并发上限 3；请求和结果保留约 7 天，终态清除请求，启动会恢复可执行作业。上游时限受服务器与设备较短配置限制。AI 不可用时客户端保留本地任务。

## 7. 日志与健康检查

```sh
sudo systemctl status jide-cloud --no-pager
sudo journalctl -u jide-cloud -n 80 --no-pager
sudo nginx -t
curl --fail https://cloud.example.com/api/health
```

管理页提供脱敏服务记录。不要把完整 journal、请求头、数据库或私人任务直接贴到公开 Issue。监控磁盘、进程、HTTP 错误与备份恢复结果；HTTP 200 健康只说明服务入口响应，不证明 AI、同步、通知或真机功能全部正常。

## 8. 在线备份

使用 SQLite backup API 捕获已提交的 WAL 内容，不能运行中只复制主 .sqlite3 文件：

```sh
sudo install -d -o root -g root -m 0700 /var/backups/jide-cloud
cd /opt/jide-cloud
sudo /opt/jide-cloud-venv/bin/python -m server.manage backup --db /var/lib/jide-cloud/state.sqlite3 --out /var/backups/jide-cloud/state-before-upgrade.sqlite3
sudo install -m 0600 /etc/jide-cloud/secrets.json /var/backups/jide-cloud/secrets-before-upgrade.json
```

backup 拒绝覆盖输出，完成后执行 integrity_check。示例固定文件名只用于首次操作；定期备份应使用新文件名并设保留策略。另保存对应版本源码、依赖清单和自定义代理配置到私密位置，备份不上传 Release。定期在隔离目录恢复并启动，只有能恢复的备份才可用于回滚。

## 9. 升级

1. 导出客户端 JSON，并完成上节数据库及配置备份，记录旧版本和源码。
2. 验证新版 ZIP、阅读 CHANGELOG 和迁移说明。不要直接覆盖正在运行的源码。
3. `sudo systemctl stop jide-cloud`，将旧 `/opt/jide-cloud` 与 venv 保存到私密回滚目录。
4. 将新包内容放到新的 `/opt/jide-cloud`，重建 venv 并按锁文件安装；保留原配置和数据目录的权限。
5. 检查 systemd / Nginx 模板差异，不盲目覆盖自定义域名与证书。
6. 启动单 worker，核对本地和公网健康、登录、配对设备及测试任务同步，观察日志。

数据库表创建及部分旧列迁移在启动时执行，AI 旧表可能被升级；协议版本不变不意味着旧源码可无条件读取新库。失败时使用与旧源码匹配的备份回滚。

## 10. 恢复和回滚

先停止服务，把当前数据库和旁路文件移到私密隔离目录；保留失败现场，不对运行中的 SQLite 直接替换文件。恢复选择的旧源码、venv、配置和一致性备份，再设数据库属主 jide-cloud、权限 0600。

旧库的 -wal / -shm 不能与恢复的主库混用。服务停止后将三者一起移走，恢复一个由 backup API 生成的完整主库，再启动让 SQLite 自行创建旁路文件。

恢复会丢掉备份之后的修改，可能使客户端 cursor 大于服务器。先从客户端导出最新任务并保留旧设备令牌状态，阅读 H001；不能承诺单靠重配对一定解决。不要未经确认清除客户端数据。凭据疑似泄露时从管理页撤销设备、修改密码、替换 AI Key。

## 11. 常见问题

- **服务启动失败**：核对 venv 路径、Python 版本、JIDE_CONFIG / JIDE_DB、目录遍历与属主权限，读取 journal；不要把 secrets.json 打印到日志。
- **登录后仍未登录**：确认使用 HTTPS、浏览器接受 Secure cookie、代理 Host 与协议一致。HTTP 回环不支持完整管理登录。
- **403 CSRF**：重新登录，使用同源管理页，检查域名 / 端口与反向代理 Host。
- **401 配对失败**：配对码过期或用过，设备令牌被撤销；生成新码，不重复使用旧码。
- **429**：触发短时间尝试限制，等待五分钟再试。
- **409 同步**：可能是恢复旧库或来源切换后的 cursor 问题；先备份并读已知问题，不删除任务试错。
- **502 / 504 或 AI 失败**：检查上游 base URL、模型、Key、超时及网络；健康接口正常不证明 AI 可用。
- **database locked**：确认一个 worker / 一个实例、可靠本地磁盘与正确权限，排查长事务，不启用多 worker 掩盖问题。
- **TLS 失败**：核对 DNS、AAAA、证书有效期、完整链和域名。不要关闭客户端校验。
- **后台延迟**：Android WorkManager 由系统调度，最短周期不是精确送达承诺；iOS 没有对等后台方案。

公开反馈前脱敏，安全问题按 SECURITY.md 私下报告。
