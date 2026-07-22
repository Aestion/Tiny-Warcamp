# 迁移前 Run 实现快照（常量 / 经济 / Bot 波次 / 评分）

> 本文只记录 2026-07-13 审计时的迁移前代码状态，**不是正式玩法真源**。正式目标是策划案 v3.0 的 8 胜/5 士气/10 初始金币/75 秒与按战斗序号经济；迁移步骤见 `docs/superpowers/plans/2026-07-13-formal-v3-development-plan.md`。当前实现真源：`scripts/run/run_controller.gd`、`scripts/run/economy.gd`、`data/game_rules.json`。

## 1. Run 常量

```text
STASH_CAPACITY  = 10        # 暂存区容量
BASE_POP        = 6         # 初始人口上限
TARGET_WINS     = 10        # 迁移前旧实现；v3 目标为 8（第 8 胜是最终要塞）
STARTING_LIVES  = 5         # 迁移前字段；v3 改名 morale/士气
STARTING_GOLD   = 12        # 迁移前旧实现；v3 目标为 10
RUN_PLAYING / RUN_WON / RUN_LOST   # run 状态
```

## 2. 开局阵容（seed_starting_state）

玩家开 run 即拥有并全部部署：

```text
warrior  pos (0.40, 0.36)   # 前排
pawn     pos (0.40, 0.64)   # 前排
archer   pos (0.20, 0.36)   # 后排
tower    pos (0.12, 0.66)   # 建筑
```

pos 为部署区归一化坐标 (0~1)。current_pop=3（tower 建筑无 pop），pop_limit=6。

## 3. 经济

### 收入公式

```text
income_for_round(round, wins, streak, won)
  = 5 + min(round, 5) + wins + (3 if won) + streak_bonus(streak)

streak_bonus: <2 -> 0; ==2 -> 1; >=3 -> 2
```

### 计算顺序（apply_battle_result）

```text
胜：wins++; win_streak++; income = income_for_round(true);  gold += income
败：lives--; win_streak = 0;  income = income_for_round(false); gold += income
然后 round_index++; 再判通关/淘汰
```

当前代码还会把摧毁敌方核心 +2、己方核心高血 +1 加入当局金币；v3 将移除这两项当局金币，只保留战果分/成就。

## 4. 商店加权（shop_weight_for，per-unit）

```text
base = 10
wins >= 2 时：pawn -> 7；lancer / monk / barracks / monastery -> 14；其余 -> 10
材料（素材）恒 10
```

抽取按权重加权池；enforce_shop_shape 保证每刷 ≥2 单位、≤2 素材。

> 与策划案 v3.0 §E 的按战斗序号 rarity 模型不同：当前实现仍用 wins + per-unit 权重，必须在 M1 替换。

## 5. Bot 阵容模板（bot_entries_for_wins）

按当前胜场选波。代码只定义 0~4 与一个默认模板，胜场 5~9 会重复默认模板；pos 为敌方部署区归一化坐标。

```text
wave 0（第1波）:
  pawn     (0.34, 0.38)
  warrior  (0.34, 0.64)
  archer   (0.16, 0.38)

wave 1（第2波）:
  warrior      (0.38, 0.32)
  shield_guard (0.42, 0.62)
  archer       (0.16, 0.42)
  barracks     (0.14, 0.72)

wave 2（第3波）:
  warrior   (0.36, 0.34)
  lancer    (0.55, 0.74)
  archer_ii (0.15, 0.38)
  tower     (0.14, 0.78)

wave 3（第4波）:
  warrior_ii  (0.36, 0.32)
  sword_guard (0.43, 0.62)
  monk        (0.16, 0.62)
  war_banner  (0.20, 0.38)
  tower       (0.12, 0.80)

wave 4（第5波）:
  shield_guard     (0.36, 0.30)
  heavy_cavalry    (0.58, 0.78)
  marksman         (0.13, 0.36)
  great_monastery  (0.16, 0.62)
  arrow_tower      (0.15, 0.16)

wave 5+（重复默认模板）:
  warrior_ii     (0.36, 0.28)
  shield_guard   (0.40, 0.58)
  heavy_cavalry  (0.60, 0.78)
  bishop         (0.14, 0.56)
  marksman       (0.12, 0.32)
  elite_barracks (0.16, 0.78)
  arrow_tower    (0.15, 0.14)
```

## 6. 评分

```text
battle_score: 胜 650 / 败 180（report 未给 score 时的默认值）
total_score += battle_score 每场
通关额外：total_score += lives * 300 + gold * 20
```

## 7. 侦查文案（enemy_scout_text）

按优先级返回第一条命中：

```text
1. 有 lancer      -> "敌方有侧翼突袭"
2. 有治疗         -> "敌方有治疗续航"   (monk / bishop / monastery)
3. 有 spawner     -> "敌方会持续增援"   (barracks)
4. 有 tower       -> "敌方有建筑防线"
5. 远程 >= 1      -> "敌方远程较多"     (archer / marksman)
   兜底            -> "敌方以近战为主"
```

`enemy_wave_name` = "第 N 波"，N = clamp(wins+1, 1, TARGET_WINS)。

## 8. 败因检测（detect_loss_cause，仅玩家败时填 report.loss_cause）

```text
1. report.message 含「核心」 -> "核心基地被斩首，末端防守空虚"
2. backline_died[player]     -> "后排被切，弓手/修士过早阵亡"
3. damage_dealt_by(player) < damage_dealt_by(enemy) * 0.7
                             -> "输出不够，兵太少或被挡住"
4. 兜底                       -> "阵容强度不足，试着合成进阶或调整站位"
```

backline 角色 = archer / monk / marksman。败因阈值 0.7 为初值，实测后调。

## 9. 2026-07-14 formal-v3 正式平衡基线

本节覆盖上文迁移前快照。当前正式规则、阵容池和报告入口分别为：

```text
data/game_rules.json
data/bot_lineups.json
tools/validate_bot_pool.gd
tools/run_balance_matrix.gd
tools/export_balance_report.gd
test_output/m5_balance_all_theaters_fair_certified_v3.json
test_output/m5_balance_greenfields_positioning_certified_v3.json
```

### 9.1 内容覆盖

- 3 个数据驱动战区：开阔平原、双桥河谷、破碎关隘。
- 144 个常规 Bot 快照、48 个最终要塞快照；已通过人口、建筑位、坐标、CP、阶段、战区、军械包和角色校验。
- 标准军械包覆盖 20 个单位形态、15 个建筑形态、6 种素材、25 条配方。
- 主要构筑标签覆盖前排远程、人海、斩首、阵地、成长、治疗、攻城和混合构筑。

### 9.2 可复现公平矩阵

三战区认证报告 `m5_balance_all_theaters_fair_certified_v3.json` 共 336 场：

| 指标 | 当前结果 | 正式门槛 | 状态 |
|---|---:|---:|---|
| 战斗中位时长 | 39.3 秒 | 35~55 秒 | 通过 |
| 总超时率 | 11.9048% | <10% | 未通过 |
| 全局最高流派胜率 | 54.7619% | <=55% | 通过 |
| 单战区最高流派胜率 | 64.2857% | <=55% | 未通过 |
| 单战区最高超时率 | 15.1786% | <10% | 未通过 |

主要流派全局胜率：斩首 47.6%、阵地 54.8%、成长 48.8%、治疗 45.2%、混合 50.0%、远程 46.4%、攻城 54.8%、人海 52.4%。逐战区最高值分别为平原 60.7%、关隘 60.7%、河谷 64.3%；超时率分别为 15.2%、11.6%、8.9%。

独立站位报告 `m5_balance_greenfields_positioning_certified_v3.json` 共 224 场/112 对站位扰动；近似战力样本 60 对，翻转率 30.0%（全部样本 31.25%），位于 20%~40% 目标区间。公平矩阵不做站位扰动，因此不使用其中的 0% 字段验收站位。

### 9.3 调参结论与发布纪律

- 已验证并撤销“弱化斩首首个模板”“增强混合第二模板”“提前静态僵局结算”和全局节奏 2.05/2.15；这些候选会制造 59.5%~64.3% 的新霸主或掩盖真实僵局。
- 进一步验证并撤销战区专属阵容覆盖、60 秒后伤害强化、援军封锁和全军急袭。最优候选把平原超时率降至 10.7%、最高流派降至 57.1%，但仍未越过正式门槛，且关隘没有同步改善；因此不把未经三战区完整认证的新机制混入发布基线。
- 保留两项仅作用于冷启动 Bot 的模板修正：远程 v1 的第二神射手改为 Archer II，混合 v1 的 Lancer II 改为 Lancer。它们把全局最高流派从 58.3% 降至 54.8%，不改变玩家单位数值与配方。
- 当前认证基线通过全局流派、中位时长和站位翻转门槛；总超时 11.9%、逐战区流派/超时仍是正式版未关闭门槛。下一轮应针对平原/关隘持久战和河谷路线偏置做地图级迭代，每次候选修改都必须重新跑 336 场公平矩阵与独立站位矩阵。
- 标准 Run 时长、败因识别率、人工复核一致率及战报后的有效调整率必须由真实玩家遥测/标注样本验收，不能用 Bot 自对局替代。

### 9.4 2026-07-14 第二轮战区候选验证

- 地图几何候选全部撤销：平原“延长接敌、缩短核心路程”得到 64.3% 最高流派与 16.1% 超时；关隘放宽通道虽把超时降到 9.8%，却把攻城推到 67.9%；河谷加宽桥口得到 60.7% 最高流派与 13.4% 超时。
- 河谷进一步完成 17 组聚焦阵容/站位候选与一轮 112 场合并矩阵。最接近候选为中位 46.8 秒、最高流派 57.1%、超时 10.7%，两项均只差一场，但仍不满足正式门槛。
- 已验证的变量包括精锐/普通/突击兵营、侧翼单位替换、弓手阶级、神射手与修士等战力替换、兵营前后位置及桥口对齐。多个单项能改善胜率或超时，但组合后会把优势转移给成长、攻城、阵地或远程，未得到三项同时通过的候选。
- 所有未通过候选均已恢复，`data/theaters.json`、正式战斗规则和认证 Bot 阵容保持 336 场认证报告对应的基线；候选报告仅保存在 `test_output/m5_candidate_*.json` 供后续复盘。

### 9.5 AI/寻路修复后的最终认证基线

本节为当前正式结论，覆盖 9.2–9.4 的历史失败基线。近战越步接触、近距离跨障碍寻路与受阻治疗行为修复后，旧报告不再作为发布证据；机器人阵容使用公开内容与合法部署重新认证，没有隐藏属性或战区乘区。

最终报告：

```text
test_output/m5_balance_all_theaters_fair_ai_final.json
test_output/m5_balance_greenfields_positioning_ai_final.json
test_output/m5_candidate_ai_contact_clip_v53_greenfields.json
test_output/m5_candidate_ai_contact_clip_v54_highlands.json
test_output/m5_candidate_ai_contact_clip_v55_riverlands.json
```

336 场三战区公平矩阵：

| 指标 | 最终结果 | 正式门槛 | 状态 |
|---|---:|---:|---|
| 战斗中位时长 | 42.95 秒 | 35~55 秒 | 通过 |
| 总超时率 | 5.3571% | <10% | 通过 |
| 全局最高流派胜率 | 52.3810% | <=55% | 通过 |
| 单战区最高流派胜率 | 53.5714% | <=55% | 通过 |
| 单战区最高超时率 | 7.1429% | <10% | 通过 |

逐战区结果：

| 战区 | 场次 | 中位时长 | 超时率 | 最高流派胜率 |
|---|---:|---:|---:|---:|
| 绿野 | 112 | 40.48 秒 | 4.46% | 53.57% |
| 高地 | 112 | 41.95 秒 | 4.46% | 53.57% |
| 河谷 | 112 | 46.25 秒 | 7.14% | 53.57% |

独立站位矩阵共 224 场/112 对扰动；近似战力样本 88 对，结果翻转率 39.7727%，满足 20%~40% 门槛。全部样本翻转率 41.9643%，只作观察；正式站位门槛按策划约定使用近似战力样本，避免阵容强度差异冒充站位价值。

阵容池最终为 144 个常规快照和 48 个最终要塞快照，192 个快照全部通过人口、建筑位、坐标、足迹重叠、CP、阶段、战区、军械包与角色校验。`tools/generate_bot_pool.py` 固化生成源；建筑第二列间距为部署区宽度的 0.26，可清除最大 82px 建筑足迹。

因此 M5 的本地量化平衡门槛已关闭。标准 Run 时长、败因识别率、人工复核一致率与战报后有效调整率仍必须由真实玩家样本验证，不能用 Bot 自对局替代。
