# Tiny Warcamp 幽灵对手服务上线手册

状态：生产候选（封闭测试 / 首发小规模）  
协议：`v1` / `formal-v3.0` / data version 3  
镜像：`tiny-warcamp-ghost:0.3.1`

## 1. 上线门槛

- 一台可长期运行 Docker Compose 的 Linux 主机，建议至少 1 vCPU、1 GB RAM、10 GB 可持久化磁盘。
- 独立域名已解析到主机；公网只开放 TCP 80/443 和 UDP 443，不开放 8787。
- 已决定封闭测试是否启用访问令牌。令牌只能控制测试入口，不承担玩家认证或反作弊职责。
- 已准备监控：HTTPS 可用性、`/readyz`、5xx/429 比例、容器重启次数、持久化卷容量。
- 正式客户端的服务 URL 必须是 HTTPS；未取得域名和证书前保持项目默认空 URL。

## 2. 首次部署

在服务器保存仓库的发行副本，进入工程根目录。创建只对管理员可读的 `.env`：

```dotenv
GHOST_DOMAIN=ghost.example.com
GHOST_API_TOKEN=替换为随机长令牌或公开测试时留空
GHOST_RATE_LIMIT_PER_MINUTE=120
```

启动并确认两个容器健康：

```bash
docker compose -f services/compose.yaml -f services/compose.public.yaml up -d --build
docker compose -f services/compose.yaml -f services/compose.public.yaml ps
docker compose -f services/compose.yaml -f services/compose.public.yaml logs --tail=100 ghost caddy
```

服务日志是单行 JSON，只记录请求 ID、路径、状态、耗时和不可逆的短来源摘要，不记录请求正文或玩家档案标识。

## 3. 公网终验

在服务器外部网络执行：

```bash
python services/smoke_ghost_api.py \
  --base-url https://ghost.example.com \
  --token "$GHOST_API_TOKEN" \
  --expect-https
```

必须看到 12 项检查全部通过，包含：健康、就绪、规则集、上传、精确重试、ID 冲突、匹配、隐私、自身排除、战果、战果重试和非法内容拒绝。

随后用与发行包一致的客户端配置做一次真实流程：启动游戏、完成一场战备和战斗、退出重进，并确认：

1. 在线时可获得 `remote_ghost` 或下一轮缓存的 `cached_ghost`。
2. 关闭网络后仍能进入战斗，来源回退为合法缓存或 `bot_fallback`。
3. 恢复网络后上传队列自动清空；服务拒绝的项目移入本地 rejected 目录，不形成死循环。
4. 服务端匹配响应不含 `owner_id`、`owner_profile_id` 或 `provider`。

## 4. 备份与恢复

持久化格式为 `store_version: 2` 的单文件 JSON，写入使用临时文件、落盘同步和原子替换。默认保留最近 5,000 份快照与 20,000 条战果。

每天至少备份一次 `ghost-data` 卷；升级前必须额外备份。备份期间可短暂停服以获得最清晰的一致性边界：

```bash
docker compose -f services/compose.yaml -f services/compose.public.yaml stop ghost
docker run --rm -v tiny-warcamp-ghost_ghost-data:/source:ro -v "$PWD/backups:/backup" alpine \
  tar -czf /backup/ghost-data-$(date +%F-%H%M%S).tar.gz -C /source .
docker compose -f services/compose.yaml -f services/compose.public.yaml start ghost
```

恢复时先停止服务，把目标备份解压到空卷，再启动并检查 `/readyz` 的快照/战果数量。旧参考服务的无版本 JSON 不会被静默迁移；若已有真实旧数据，应离线转换后再替换，不能让新服务覆盖原文件。

## 5. 监控阈值

- `/healthz` 连续 2 次失败：检查容器进程和主机资源。
- `/readyz` 任意一次 503：停止导流，优先检查卷权限、磁盘满或存储文件损坏。
- 5 分钟内 5xx 超过 1%：回滚并保留日志与存储备份。
- 429 持续超过请求量 5%：先排查攻击或客户端重试风暴，再决定是否调整限流。
- P95 响应超过 500 ms：检查磁盘写入延迟；当前 JSON 存储只适合首发小规模，增长到高并发前应在保持 API 合同不变的前提下迁移到带唯一约束和事务的数据库。

## 6. 回滚

1. 停止新版本导流，但保留卷和日志。
2. 备份当前 `ghost-data`。
3. 把 Compose 镜像标签改回上一已验收版本并重新启动。
4. 如果存储格式不兼容，恢复与旧镜像配套的备份；不要让旧程序直接写入新格式文件。
5. 重新执行健康检查和公网冒烟，再恢复客户端入口。

客户端天然具备离线安全回退，因此服务回滚期间不需要阻断游戏启动或战斗流程。

## 7. 尚未本地完成的外部项

- 真实公网主机、DNS、HTTPS 证书和防火墙终验。
- 正式发行包中的 URL/封闭测试令牌注入。
- 真实玩家流量下的延迟、匹配多样性与限流阈值校准。

这三项需要实际基础设施或测试参与者，不能由本地代码验证替代。
