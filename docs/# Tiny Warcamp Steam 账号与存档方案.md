# Tiny Warcamp Steam 账号与存档方案

> 日期：2026-07-03  
> 项目定位：准备接入 Steam 的单机游戏  
> 结论：不做自有注册登录系统；做“本地 Profile + Steam 身份适配 + Steam Cloud + 可选幽灵快照后端”。

## 1. 总体决策

Tiny Warcamp 是单机游戏，账号系统的目标不是把玩家拉进一个自有账号体系，而是解决这些问题：

```text
- 区分同一电脑上的不同玩家
- 让 Steam 玩家在不同设备上同步进度
- 给成就、统计、云存档、未来幽灵快照提供稳定身份
- 离线也能玩，不因 Steam 网络状态中断单机体验
- 未来如果做真实幽灵 PvP 快照上传/下载，可以安全验证 Steam 身份
```

因此第一版不做：

```text
- 邮箱 / 手机 / 密码
- 自有账号注册
- 游戏内二次登录
- 第三方账号绑定 UI
- 强制联网
- 自建玩家资料服务器
```

第一版要做：

```text
- 本地 Profile
- SteamIdentity 适配层
- Steam Cloud 存档目录规划
- 离线/Steam 不可用降级
- 后续幽灵快照后端的身份预留
```

## 2. Steam 相关事实

Steam 用户可用 64 位 SteamID 唯一识别。Steamworks 文档建议通过 `ISteamUser::GetSteamID()` 获取当前 Steam 客户端登录账号的 SteamID。

Steam 客户端是否连上 Steam 服务器可通过 `ISteamUser::BLoggedOn()` 判断；但官方文档也提醒，不应因为短暂离线就强行禁用大量功能，很多 API 会自己处理连接状态。

Steam Cloud 可用 Auto-Cloud 或 Cloud API。Auto-Cloud 不需要游戏内写云存档代码，只要在 Steamworks 后台配置需要同步的文件路径；Cloud API 控制更强，但接入成本更高。官方还提供 `{64BitSteamID}` 这类 Auto-Cloud 路径变量，用来让同一台电脑上的不同 Steam 用户隔离存档。

如果未来有自有后端，客户端不应直接“相信自己报上来的 SteamID”。应使用 `ISteamUser::GetAuthTicketForWebApi()` 获取票据，后端再调用 Steam Web API 验票，拿到可信 SteamID。

官方参考：

```text
Steam User Authentication and Ownership:
https://partner.steamgames.com/doc/features/auth

ISteamUser:
https://partner.steamgames.com/doc/api/isteamuser

Steam Cloud:
https://partner.steamgames.com/doc/features/cloud
```

## 3. 身份模型

游戏内部统一使用 `profile_id`，不要让玩法系统直接依赖 Steam API。

```text
ProfileIdentity
- profile_id: String             # 游戏内部身份，如 steam_7656... 或 local_...
- provider: String               # steam / local
- steam_id64: String             # 有 Steam 时填写
- local_uuid: String             # 无 Steam 或开发模式时使用
- display_name: String           # Steam 昵称或本地默认名
- created_at: int
- last_seen_at: int
- schema_version: int
```

推荐规则：

```text
Steam 可用且能拿到 SteamID：
profile_id = "steam_" + steam_id64

Steam 不可用 / 非 Steam 开发运行：
profile_id = "local_" + local_uuid

已有 local 存档，后来从 Steam 启动：
首次进入时执行一次迁移/绑定，把 local 存档复制到 steam_<steam_id64> 下。
默认自动迁移；若未来支持多存档，再做选择 UI。
```

重要边界：

```text
- SteamID 是平台身份，不等于游戏账号登录态。
- 单机玩法不需要后端认证。
- 只有上传/下载公共数据（幽灵快照、排行榜、防作弊统计）时才需要 Steam 票据认证。
```

## 4. 存档与云同步

### 本地目录建议

Godot 侧统一写 `user://` 下的游戏目录，具体物理路径由 Godot/平台决定。

```text
user://
  profiles/
    steam_<steam_id64>/
      identity.json
      progression.json
      settings_profile.json
      runs/
        autosave.json
        slot_1.json
        slot_2.json
      snapshots/
        latest_lineup.json
        upload_outbox/
    local_<uuid>/
      identity.json
      progression.json
      runs/
        autosave.json
  machine_settings.json
  logs/
```

哪些进云：

```text
进 Steam Cloud：
- identity.json
- progression.json
- runs/*.json
- settings_profile.json
- snapshots/latest_lineup.json（如果只用于本地调试/迁移）

不进 Steam Cloud：
- machine_settings.json（分辨率、显示器、音频设备、画质、窗口模式）
- logs/
- crash dumps
- 临时缓存
```

### Steam Cloud 接入策略

第一阶段推荐 Steam Auto-Cloud：

```text
优点：
- 接入快，不需要游戏内直接写 RemoteStorage 代码
- 足够覆盖单机进度/存档同步
- 适合 MVP / Demo / EA 早期

要求：
- 存档文件要小、结构稳定
- 不把机器配置放进云
- Steamworks 后台配置每用户 quota 和文件数
- 使用 SteamID 或 profile_id 隔离同机多用户
```

后续升级 Cloud API 的条件：

```text
- 需要游戏内列出云文件、手动解决云冲突
- 需要细粒度控制上传/下载时机
- 需要动态云同步事件处理
- 需要跨平台路径更强控制
```

## 5. 离线策略

核心原则：离线也能完整玩单机。

```text
Steam API 初始化失败：
- 使用 local profile
- 禁用 Steam 成就/统计/云同步提示
- 不阻止开始游戏

Steam API 初始化成功但 BLoggedOn=false：
- 仍使用 SteamID profile（如果可取得）
- 单机照常玩
- 成就/统计/云同步进入待同步或静默失败
- 不弹阻断性错误

Steam 恢复连接：
- 刷新 Steam 状态
- 尝试提交积压统计/成就
- 云同步交给 Steam 客户端或后续 Cloud API
```

## 6. 幽灵 PvP 快照关系

Steam Cloud 只解决“同一个玩家自己的文件同步”，不适合作为“跨玩家快照池”。如果未来做真实幽灵 PvP，需要单独方案。

### MVP / Demo

```text
- 使用本地 Bot 快照池
- 可保存玩家自己的 latest_lineup.json
- 不上传公共快照
- 不需要自有后端
```

### EA / Alpha

如果要做真实玩家快照池：

```text
客户端：
- 使用 SteamIdentity 获取 steam_id64
- 调用 GetAuthTicketForWebApi 获取票据
- 上传阵容快照、版本号、胜场段、阵容标签、战力估值

后端：
- 调用 Steam Web API AuthenticateUserTicket 验证票据
- 从 Steam 返回结果中取得可信 steam_id64
- 存储去隐私化快照
- 匹配时只返回阵容数据，不返回可识别个人资料，除非明确展示玩家昵称
```

快照数据不要依赖账号系统之外的信息：

```text
GhostSnapshot
- snapshot_id
- owner_steam_id_hash      # 可选；默认不要直接下发 steam_id64
- app_version
- data_version
- wins
- lives
- lineup_entries
- tags
- estimated_power
- created_at
```

## 7. Godot 实现规划

推荐新增模块：

```text
scripts/platform/platform_services.gd
scripts/platform/steam_service.gd
scripts/profile/profile_service.gd
scripts/save/save_service.gd
scripts/snapshot/snapshot_service.gd
```

职责：

```text
SteamService：
- 当前版本不链接 Steam SDK，只提供可替换适配层
- 接入 GodotSteam 后初始化 Steam SDK
- 获取 steam_id64、persona name
- 查询在线状态
- 提交成就/统计
- 未来获取 Web API auth ticket

ProfileService：
- 决定当前 profile_id
- 处理 local -> steam 迁移
- 暴露 current_profile
- 不直接处理玩法存档内容

SaveService：
- 读写 JSON 存档
- 原子写入：先写 .tmp，再替换正式文件
- schema_version 迁移
- autosave / slot save

SnapshotService：
- 从当前阵容生成快照
- 管理本地 Bot / 玩家快照
- 未来处理上传队列
```

初始化顺序：

```text
1. PlatformServices.init()
2. SteamService.try_init()
3. ProfileService.load_or_create_profile(SteamService.identity)
4. SaveService.mount_profile(profile_id)
5. 加载 progression / run autosave
6. 进入主菜单或整备界面
```

当前工程落地状态（2026-07-03）：

```text
已注册 Autoload：
- PlatformServices
- ProfileService
- SaveService
- SnapshotService

已接入主流程：
- 启动时创建/读取 ProfileIdentity
- 以 user://profiles/<profile_id>/runs/autosave.json 保存当前 run
- 操作后自动保存整备状态
- 战斗开始/结算保存 latest_lineup.json
- run 结束写入 progression.json
- 存档写入保留 .bak 备份，主文件损坏时自动回退
- SaveService 已提供手动存档槽 API，UI 尚未接入
- 已新增 Godot headless smoke 测试：test/smoke/account_services_smoke.gd

未接入：
- Steam SDK / GodotSteam
- Steam Cloud 后台配置
- Steam 成就与统计 API
- 真实幽灵 PvP 后端
- 多存档槽 UI
```

## 8. 数据安全与隐私

第一版尽量少收集数据。

```text
本地保存：
- SteamID64（仅本机）
- Steam 昵称（仅显示用，可随时刷新）
- 游戏进度

不保存：
- 邮箱
- 手机
- 真实姓名
- Steam 登录凭据
- Steam session ticket
```

如果未来有后端：

```text
- 不把 Steam Web API Publisher Key 放客户端
- 后端只保存必要的 SteamID / hash / 快照数据
- session ticket 只作短期验证，不落库
- 上传快照前写清楚隐私说明
```

## 9. 落地路线

### 当前版本：正式架构，无 Steam SDK

```text
- 不做临时账号系统，不做邮箱/密码/二次登录
- 已按正式目录结构实现 Profile / Save / Snapshot 服务
- 当前没有 Steam SDK 时使用 local_<uuid>
- 所有玩法存档写入 user://profiles/<profile_id>/
- autosave / progression / snapshot 写入时保留 .bak 容错
- 底层已支持手动 slot，正式 UI 后续接入
- SteamService 保持可替换接口，后续接 GodotSteam 不改玩法层
```

### Steam SDK 接入

```text
- 接入 GodotSteam 或等价 Steamworks GDExtension
- Steam 初始化
- 获取 steam_id64 / display_name
- profile_id 切换为 steam_<steam_id64>
- local 存档迁移到 Steam profile
```

### Steam Cloud

```text
- 配置 Steam Auto-Cloud
- 确认 Windows / Steam Deck / Linux 路径
- 测试同机多 Steam 用户隔离
- 测试断网、换设备、冲突覆盖
- 设置开发者-only cloud 测试
```

### Steam 成就与统计

```text
- 成就：首次通关、特定流派通关、斩首胜利等
- 统计：通关次数、最高胜场、总战斗数
- 离线时缓存，恢复时提交
```

### 真实幽灵快照后端（可选）

```text
- Web API ticket auth
- 快照上传队列
- 快照池与匹配
- 版本兼容与快照淘汰
- 隐私说明
```

## 10. 推荐结论

```text
当前版本：
已做本地 Profile + SaveService + SnapshotService，预留 SteamIdentity，不做自有账号。

Steam 上架前：
接 SteamIdentity + Steam Auto-Cloud + 成就统计。

真实幽灵 PvP 前：
再做后端 Steam 票据认证，不要提前做账号服务器。
```

这条路线最符合“Steam 单机游戏”的玩家预期：打开即玩、离线可玩、Steam 自动托管身份和云存档；我们只在未来真的需要跨玩家快照池时，再引入后端认证。
