# ThesisForge 大改版总设计蓝图（Obsidian Terminal v2.0）

> 归档日期：2026-12-25  
> 来源：UX 与视觉审美审计（20 屏双端实测） + 商业策划与漏斗审计 + 首席产品设计师综合架构方案  
> 说明：本文档为开发团队（Sprint 1 → Sprint 2 → Sprint 3）执行大改版的唯一真相源，完整记录已确认的架构调整、设计 Token、8 项 P0 穿帮修复清单与逐 Sprint 验收红线。

## 1. 4 大主导航与路由收敛
1. **市场脉搏 (`pulse`)** — `/`（兼容 `radar`）：首屏直出美股宏观质量与扣 SBC 净回购 + 3 盏普世温度灯 + 40px 免登录周五简报订阅条；单行分段切换 `宏观质量与回购` / `机构 CTA 趋势 (DBMF×KMLM 融合 Carver)` / `进阶对冲实验室 (完整保留 Plan D)`。
2. **聪明钱 (`smart_money`)** — `?view=smart-money`（兼容 `copycat`/`gurus`/`13f`）：头部 6→2 层瘦身（桌面首屏露出 ≥8 行、手机 ≥4 行），30 位大师真实头像 + 季度持仓 + Dossier 与 8,810 全机构 / 2,175 主动基金 13F 洞察，全面加装 `+ 关注 / 13F 披露提醒` 捕获阀，升级 13F 平滑发光曲线与 `⌘K` 全市场 6 格诊股卡。
3. **退休规划 (`plan`)** — `?view=plan`（兼容 `fire`/`lifecycle`）：双模式（45 年退休压测 + 今日入金分配器），滑块升级可手输数字微框、独立年龄/退休步进器、USD/CNY 原生整数预设、热力图 4 阶色带与选中格高亮、3 套主流入金模板（收敛 `$0` 空卡）、1 键同步目标至 Tab 4、场景化合规券商/换汇指引。
4. **我的财富 (`wealth`)** — `?view=wealth`（兼容 `portfolio`/`book`/`holdings`）：统一「1 套 3 合 1 电影级主图、2 种接入（IBKR Flex 自动直驱主图 + 30 秒 3–8 只核心持仓盯市/手工记账）、3 个子视角（目标与简报 / 持仓与 13F 体检 / 被动收入与 IBKR 同步）」，完整保留创始人 IBKR 多账户 + TIPS + 被动收入与 Admin 多用户组合审计。

## 2. Obsidian Terminal v2.0 统一视觉 Token
- Canvas `#06090E` · Surface 1 `#0D141E` · Surface 2 `#131D2B` · Well `#090E16` · Border `rgba(255,255,255,0.075)`
- 唯一交互主色：`#5CE0B5`（Mint）；彻底废除旧版电光蓝 `#52AEF5 / #2563EB`（同步收口 `lib/main.dart` `Palette` 与 `lib/investment_graphite.dart` `_GraphitePalette`）。
- 严格 2 层容器深度；实盘卡片关闭 `_ViewfinderTicksPainter`；单屏彩色胶囊 ≤ 5；顶栏右侧控件统一 `32px / 8px`（移动 `30px / 7px`）；图表强制 `computeCinemaNiceScale()` 整数刻度与参考线不透明底衬；`StockLogo` 暗色 Monogram 兜底消灭白方块；桌面登录弹窗按 Web/iOS 分流做 Stripe 极简版并删除全站 `500/500 Left`。

## 3. 8 项 P0 穿帮与埋点清零清单
1. 宏观图 `10Y TIPS 2.86%` vs `2.5%` 口径统一（曲线末端标现货点 + 图例 2 位小数双标）。
2. DBMF 黄金同日正反双翻（按 `(fund, key)` 去重保留 60 天内最新并印 `MM-DD`）。
3. 巴菲特 `高频主动轮动` 误标（改中位数换手 + Top-10 持有季数，改为 `核心重仓调仓`）。
4. `SPCX / SKHY / AVB` 纯白死方块（`StockLogo` `frameBuilder` 暗色 Monogram + 服务端拦截纯白缓存）。
5. `⌘K` 全市场 8,185 股补齐现价/PE/ROIC/FCF + 大师头像直跳 + 清洗 SEC 机构简称 + `\$3.75T`/千分位格式化。
6. 补全 `retentionTelemetry` 事件白名单、`login_success` 触发与 `userHash` 透传。
7. 更新 `api/og.js` 4 Tab 人话文案并支持 `?symbol=` / `?guru=` 动态 OG。
8. 新增 `server/digestSubscriptions.js`（`POST /api/public/digest-subscribe`）与 `scripts/send_friday_digest.mjs` 真发信闭环。

## 4. 三阶段开发迭代（Sprint 1 → 2 → 3）
- **Sprint 1（首屏翻盘 + 视觉统一 + P0 止血）**：`cinema_kv_theme.dart`, `main.dart`, `investment_graphite.dart`, `investment_radar_home.dart`, `investment_dbmf_macro_sections.dart`, `stock_research.dart`, `stockLogoAssets.js`, `dbmfKmlmDaily.js`, `investmentGuruProfile.js`, `investment_guru_dossier.dart`, `retentionTelemetry.js`, `api/og.js`。
- **Sprint 2（增长飞轮 + 聪明钱瘦身 + 规划器闭环）**：`investment_open_terminal.dart`, `investment_copycat_hub.dart`, `investment_guru_holdings.dart`, `investment_13f_insights.dart`, `publicTerminalRoutes.js`, `digestSubscriptions.js`, `send_friday_digest.mjs`, `investment_fire_lifecycle.dart`。
- **Sprint 3（统一财富驾驶舱 + 冷启动 <3.5s）**：`investment_portfolio_cinema.dart`, `portfolioGoalsRoutes.js`, `investment_portfolio.dart`, `investment_portfolio_home.dart`, `web/index.html`, Admin 漏斗指标扩充。
