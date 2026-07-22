# Tiny Warcamp 开发文档索引

> 本目录（docs/superpowers）存放开发过程的设计稿与实现记录。**玩法设计真源是项目根目录《# Tiny Warcamp 玩法策划案.md》（正式版规则 v3.0）**；本文档树是它的展开、实现决策与历史记录。旧 v2.x 规格只作为迁移前实现背景，冲突时以 v3.0 为准。

## 目录结构

```text
docs/superpowers/
  README.md                  <- 本文件（索引 + 版本路线 + 协作约定）
  specs/                     <- 设计稿与技术参考（活跃）
    architecture-notes.md    <- 跨系统实现不变量（从实现计划提炼）
    balance-data.md          <- 迁移前 run 常量/经济/bot 波次/评分 实现快照
    2026-07-13-formal-core-loop-review.md       <- v3 核心循环复盘与定案依据
    2026-06-28-battle-scene-terrain-design.md   (未实现)
    2026-06-28-prep-ui-redesign-design.md        (部分实现)
    2026-07-03-recipe-mechanisms-design.md       (已实现)
    2026-07-04-p3-economy-battle-report-design.md(已实现)
    2026-07-04-p4a-gamedb-json-design.md         (已实现)
    2026-07-04-p4b1-run-controller-design.md     (已实现)
    2026-07-04-p4c-shop-panel-design.md          (已实现)
    2026-07-06-p1-battle-navigation-design.md    (已实现)
    2026-07-06-save-slot-select-design.md        (已实现)
  plans/
    2026-07-13-formal-v3-development-plan.md    <- 正式版 v3 七里程碑开发计划
    archive/                 <- 已完成的 TDD 实现计划（历史归档）
```

## 与策划案 v3.0 的关系

- **策划案 v3.0** = 玩法设计真源（8 胜/5 士气、军情侦察、正式经济、75 秒战斗、公平超时、军械包 Meta，以及数值表 §A~商店 §E）。
- **specs/** = 各子系统的实现设计稿（架构决策、数据 schema、接线点），是策划案之下的工程层。
- **2026-07-13-formal-core-loop-review.md** = 从旧方案到 v3 定案的设计论证与风险记录。
- **plans/2026-07-13-formal-v3-development-plan.md** = 当前正式开发顺序、代码落点、测试与验收门。
- **architecture-notes.md** = 迁移前工程不变量与避坑记录；v3 开发完成一项就同步修订一项。
- **balance-data.md** = 当前已落地旧规则的实现快照，用于差距审计，不再代表正式目标数值。

> 当前代码仍有 10 胜、12 初始金币、90 秒、按 wins 加权商店等 v2.x 遗留；正式目标与迁移顺序以 v3 开发计划为准，不能把 `balance-data.md` 的旧快照当成新需求。

## 正式版路线图

```text
M0 规则、数据与存档基线
M1 标准 Run、经济、商店与最终要塞
M2 军情、侦察与战备决策 UI
M3 正式战斗规则与确定性结算
M4 战报、回放与可解释反馈
M5 三战区、完整内容、Bot 与军械包 Meta
M6 真实幽灵服务、全局 UI/UX 与发布验收
```

每个里程碑都以正式范围交付，不再维护“16 配方/单地图/6 胜”裁剪路线。

## 协作约定（Codex + Claude）

```text
Codex：
- 总体推进、任务拆分、工程落地、代码整合与验证
- 保护项目一致性，避免不同建议互相打架
- 最终修改文件、运行检查、向用户汇报进度

Claude（CLI / Code）：
- 作为子协作者参与明确、低风险、边界清楚的任务
- 适合：方案建议、结构评审、实现草案、风险补充、数据表/阵容/数值初稿
- 不直接作为最终裁决，输出由 Codex 复核后采用
- 不直接决定核心玩法方向、不未经复核大范围改文件、不负责最终测试结论
```

标准协作流程：

```text
1. Codex 明确当前阶段目标与约束
2. Codex 用 claude -p 发起非交互任务（或在 Claude Code 内委托子代理）
3. Claude 输出建议或草案
4. Codex 读取并筛选可采用部分
5. Codex 将采用内容落到代码或文档
6. Codex 运行验证并记录结果
```

## 状态图例

- **已实现**：设计已落地，spec 反映当前实现（个别有注记的代码落点偏移）。
- **部分实现**：核心已落地，部分子项待完成。
- **未实现**：设计稿在前，尚未落地（如地形系统）。
- **历史归档**（plans/archive/）：已完成的 TDD 实现计划，仅作历史记录；独有数据已提炼到 architecture-notes / balance-data。
