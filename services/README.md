# Tiny Warcamp 幽灵对手服务

这里提供 `formal-v3.0` 的可部署参考服务，面向封闭测试和首发小规模流量。客户端断网、超时或收到非法阵容时，会继续使用本地合法缓存，再回退到内置 Bot；服务不可用不会阻断单机流程。

## 已实现边界

- `POST /v1/snapshots`：上传匿名阵容快照。
- `POST /v1/ghost-match`：按规则集、数据版本、应用版本、战区、内容包和快照角色做硬隔离匹配。
- `GET /v1/rulesets/formal-v3.0`：查询当前可匹配协议。
- `POST /v1/battle-results`：幂等上报匿名战果。
- `GET /healthz`、`GET /readyz`：存活与持久化就绪检查。

服务端会重新计算人口、建筑位和战力，验证学说上限、内容包、部署边界、单位重叠与横向通路。相同 ID 的完全相同请求视为安全重试；相同 ID 但内容不同会返回 `409 idempotency_conflict`，不会覆盖原记录。

联网快照只含随机匿名 `owner_id`。本地/Steam 档案 ID、平台来源、姓名和操作轨迹不会进入上传队列，也不会出现在匹配响应或服务日志中。

## 本地运行

直接运行：

```powershell
python services/ghost_api_server.py --host 127.0.0.1 --port 8787 --data-file services/data/ghost_store.json
python services/smoke_ghost_api.py --base-url http://127.0.0.1:8787
```

容器运行：

```powershell
$env:GHOST_API_TOKEN = "仅用于封闭测试的随机访问令牌"
docker compose -f services/compose.yaml up -d --build
python services/smoke_ghost_api.py --base-url http://127.0.0.1:8787 --token $env:GHOST_API_TOKEN
```

基础 Compose 只把端口绑定到 `127.0.0.1`，不会直接暴露开发端口。数据保存在 `ghost-data` 卷；容器以非 root 用户、只读根文件系统和无额外 Linux capability 运行。

## 公网 HTTPS

先把域名 A/AAAA 记录指向服务器，并只开放 80/443，然后执行：

```powershell
$env:GHOST_DOMAIN = "ghost.example.com"
$env:GHOST_API_TOKEN = "封闭测试访问令牌；公开测试可留空"
docker compose -f services/compose.yaml -f services/compose.public.yaml up -d --build
python services/smoke_ghost_api.py --base-url "https://$env:GHOST_DOMAIN" --token $env:GHOST_API_TOKEN --expect-https
```

`Caddyfile` 自动申请证书、限制请求体并添加基础安全响应头。正式客户端只接受 HTTPS；HTTP 仅允许 `127.0.0.1`/`localhost` 调试地址。

封闭测试令牌只是流量入口控制，不是反作弊秘密：桌面客户端中的令牌可被提取。公开运行应依赖服务端强校验、限流和监控，不应把客户端令牌当作玩家身份凭据。

## 配置

| 环境变量 | 默认值 | 说明 |
| --- | --- | --- |
| `GHOST_HOST` | `127.0.0.1`（容器内为 `0.0.0.0`） | 监听地址 |
| `GHOST_PORT` | `8787` | 监听端口 |
| `GHOST_DATA_FILE` | `services/data/ghost_store.json` | 原子写入的持久化文件 |
| `GHOST_API_TOKEN` | 空 | 非空时要求 Bearer token |
| `GHOST_RATE_LIMIT_PER_MINUTE` | `120` | 每个匿名来源每分钟请求数 |
| `GHOST_MAX_BODY_BYTES` | `256000` | 最大 JSON 请求体 |
| `GHOST_TRUSTED_PROXIES` | 空 | 仅可信反向代理网段可提供真实来源 IP |

客户端配置位于 `project.godot`：

```ini
network/ghost_api_base_url="https://ghost.example.com"
network/ghost_api_token="封闭测试令牌或空字符串"
```

仓库默认 URL 和令牌都为空，因此开发包与离线发行包不会误连外部服务。

## 验证

```powershell
python -m unittest discover -s services -p "test_*.py" -v
docker compose -f services/compose.yaml build
```

完整验收还应执行 Godot 全量 GUT、容器重启持久化测试，以及目标 HTTPS 域名上的 `smoke_ghost_api.py --expect-https`。详细上线与回滚步骤见 `docs/superpowers/plans/2026-07-15-ghost-service-deployment.md`。
