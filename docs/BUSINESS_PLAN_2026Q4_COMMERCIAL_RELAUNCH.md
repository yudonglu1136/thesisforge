# ThesisForge × `@thesisforger` 2026 Q4 商业重塑与产品架构总纲 (`Business Plan v2.0`)

> **文档状态**：已获创始人全面采纳定稿（`2026-12-22`）  
> **执行窗口**：**暂缓编码，待两天后 Token 配额刷新（预计 `2026-12-24 / 12-25`）后由 ThesisForge Agent 严格按本方案分阶段执行并上线**  
> **核心原则**：**100% 免费免登录开放全站投研/风控/压测终端**（登录仅用于云端记忆个人参数、年度资产目标与私密组合登记）｜**全站视觉全面升级至最新 Dark-Obsidian Cinema KV 电影级风格**｜**果断砍掉一切冗余模块，聚焦全网唯一稀缺护城河**

---

## 一、战略定位与核心商业诊断

### 1.1 我们真正拥有什么（全网不可替代的 4 项底层资产）
1. **高净值精准流量引擎（`@thesisforger` X 账号）**：
   - 官方受众画像：**`35–44 岁` 高净值职场人群贡献 `40.0%` 收藏与 `35.4%` 新粉**，**iOS 用户占 `71.9%` 收藏**，地域高度集中于 **北美华人（`38.7%` 点赞 / `34.5%` 新粉）+ 港/日/新（`38.2%`）**；主页 `Follow/PV` 转化率在人设对齐期高达 **`49%–73%`**。
2. **华尔街级危机与 CTA 实时风控引擎**：
   - `Crisis Observatory v3.0 (Plan D)`（638 万条真实 MIT OPRA 期权盘口 + CBOE 实时 `QQQ -15% Put` 估值与 VIX 期限结构 + 3 步每日决策台）
   - `CTA Flow Radar`（31 家 SEC 13F 机构校准的 Rob Carver 6 速 EWMAC 资金流曲面 + `10/10` 竭尽买点与 VIX 倒挂护栏）
   - **`DBMF × KMLM` 每日实盘期货持仓追踪器**（`/Users/yudonglu/Documents/gemini/dbmf-cta-tracker`，现成线上接口 `https://dbmf-cta-tracker.vercel.app/api/live`，直连 iMGP 10 大期货 + KraneShares 22 大期货每日持仓、空翻多/多翻空翻转警报与双 CTA 分歧矩阵）
3. **13F 机构共识与可复制实盘蓝图**：
   - `Copycat Playbook / 大师作业`（`80% QQQ + 20% Ex-QQQ 垄断复利者` + 16 位顶级大师 + 51 季 T+45 零前视实盘调仓 + Q1 对冲基金踩雷雷达）与 `8,288` 家 13F 机构流向。
4. **家庭全生命周期与 45 年退休压测系统**：
   - V3 50 年全实盘指数 + 10,000 次蒙特卡洛 45 年退休存活热力矩阵（[fire_10m_cinema_verified_data_v3_real.json](file:///Users/yudonglu/Documents/gemini/turning-time-into-capital-x/fire_10m_rmb_cinema_video_20261221/fire_10m_cinema_verified_data_v3_real.json)）
   - V5 生命周期风险转移 × 极端估值 `3%/月` CTA 阀门实盘决策引擎（[family-asset-dashboard/lifecycle_cta_engine.py](file:///Users/yudonglu/Documents/gemini/family-asset-dashboard/lifecycle_cta_engine.py)）与全周期 `累积入金 vs NAV + 入金柱 + 年目标` 家庭账本视图（[render_invested_vs_nav_chart.py](file:///Users/yudonglu/Documents/gemini/family-asset-dashboard/render_invested_vs_nav_chart.py)）。

### 1.2 必须立刻根治的 3 个旧架构商业死穴
1. **首页硬登录墙杀死 `98%` X 导流**：旧版 `server/index.js` 全局 `app.use("/api", requireAuth)` 与 `LoginScreen` 导致陌生访客点进 `thesisforge.tech` 看不到任何数据直接跳出。
2. **手机端（`< 640px`）反向隐藏了全部王牌模块**：`71.9%` 的高净值收藏用户都在 iPhone 上，旧版却把 `Crisis Observatory`、`CTA Flow Radar`、`Copycat Playbook`、`13F` 在手机端全部藏掉，只给新用户看一个索要 IBKR Token 的空持仓页。
3. **战线过散导致运维黑洞**：大量精力消耗在维护单人永远拼不过 Koyfin/Fiscal.ai 的重型手工个股 PIT 估值、短线突破策略与重叠沙盒上，反而缺少 X 爆款对应的 **FIRE 压测入口** 与 **DBMF/KMLM 每日持仓视图**。

---

## 二、商业模式：100% 免费免登录 PLG 飞轮 × 零阻力变现矩阵

### 2.1 产品开放哲学（创始人硬指令）
- **完全免费、零登录门槛**：全站所有公开投研、危机观测、CTA 资金流、DBMF/KMLM 每日持仓追踪、大师作业 13F、45 年退休压测与生命周期计算器 **100% 免费向全网免登录开放**，桌面端与手机端功能 100% 平权。
- **登录的唯一用途**：**记住个人数据与登记自有组合**——包括云端保存自定义 FIRE/生命周期参数、多账户 IBKR Flex 同步或手工净值/入金登记、自定义年度净资产与年度入金目标、关注清单及个人邮件预警偏好。
- **为什么 100% 免费开放商业上反而更暴利**：在 500–5,000 粉冷启动期，把全网最硬核的免费公开终端放到 X 上，会极大放大小号 `Copy Link`（28× 算法权重）的自传播速度，用极低成本迅速建立 **「中文与海外华人美股风控第一开源/免费终端」** 的绝对心智垄断。

### 2.2 分阶段变现引擎（不收用户门票，照样赚高毛利美金）

| 阶段 | 时间窗口 | 核心变现引擎 | 商业逻辑与为什么「用户不傻依然高转化」 | 务实月度收入目标 |
| :--- | :--- | :--- | :--- | :--- |
| **阶段 1（立刻启动）** | 第 1–2 月（`500 → 2,500` 粉） | **合规跨境多元工具箱 CPA**（IBKR 盈透 + 1–2 家合规港新美券商 + 跨境多币种换汇工具如 Wise + 海外税务工具） | 规避单一 IBKR 审核/地区限制及老股民已有户瓶颈；读者买爱尔兰 UCITS (`XNAS.L`)、欧洲版 CTA (`DBMF.PA`)、美债 `TIPS` 或跨境换汇本来就需要合规渠道，**用户不花一分钱还享官方福利**，券商/工具结算 `$150–$400/合格户`（严禁把返佣放 X Bio 或评论区）；同步保留 **中英文双语（ZH / EN）** 承接 10 倍英文高净值盘子 | `$1,000 – $3,000/月`（月转化 6–15 户） |
| **阶段 2（流量放量）** | 第 3–6 月（`2,500 → 8,000` 粉） | **高净值金融 / 量化 / AI SaaS B端赞助 + 周报邮件广告位 + X 创作者分成** | `35–44 岁 + 北美/港新 + iOS + 真美股投资者` 是全网 CPM 最贵的人群（娱乐号的 10–20 倍）；在网站页眉、周五收盘 30 秒邮件简报与 X 深度长文开放克制的单席位 B 端赞助（美股券商、数据商、海外税务/身份规划、AI 投研工具），单期 `$500–$2,000` | `$3,000 – $8,000/月`（CPA + 2–4 个 B 端赞助） |
| **阶段 3（规模复利）** | 第 6–12 月（`10,000+` 粉 / `1,000+` 活跃登录组合） | **可选云端 Pro 订阅（`$15–$29/月` 或 `$149–$199/年` · 铁律：看大盘永远免费，管自己与省时间收费）** | 公开大盘看板永久免费绝不背刺老粉；Pro 锁定 3 个真刚需：① **全年仅 3–5 次的危机/CTA/V5 拐点秒级推送**（Telegram/Email/Webhook，替用户防踏空/爆仓）；② **多券商 IBKR 自动同步 + 合并家庭资产负债表（含场外低息负债）+ 每月新入金 V5 算单 + 年度审计 PDF**；③ **51 季完整 13F 回溯与多套退休情景云端对比**。前 `500` 名建账用户自动获 `Founding Member` 终身早鸟特权，冷启动期同步拉升注册率 | `$8,000 – $20,000+/月` |

> **合规铁律**：全站每一页面底部与工具页均保持清晰声明——**「历史实盘数据与量化模型演示，仅供研究与教育参考，不构成任何证券买卖建议或持牌投顾服务（NFA）」**；绝不接币圈土狗/交易所返佣/喊单带单广告。

---

## 三、全站视觉升级规范：统一换装最新 Dark-Obsidian Cinema KV 电影级风格

全站 Flutter Web（桌面端 `>= 1100px` 与手机端 `< 640px`）淘汰旧版偏灰沉的 Graphite 卡片风格，**100% 统一重构为 `@thesisforger` 爆款验证的 Dark-Obsidian Cinema KV 视觉语言**：

1. **多层体积暗夜底板与玻璃舞台**：
   - 背景：`radial-gradient` 深黑曜石渐变（`#06090e` → `#0c131d` → `#04070c`），叠加极低透明度精密网格/点阵氛围纹理（`rgba(130, 175, 220, 0.06)`）。
   - 主卡片容器：暗夜磨砂玻璃面板（`rgba(13, 20, 30, 0.86)`，`1px solid rgba(255, 255, 255, 0.08)`，圆角 `14–18px`，顶部 `1px` 高光折射边 `rgba(255,255,255,0.09)`，核心战略驾驶舱角落带精致取景框微折角 `corner ticks`）。
2. **唯一标准电影级调色板（严禁杂色与刺眼高饱和荧光）**：
   - 主文本 `#edf1f5`｜次级说明 `#94a5b6`｜辅助网格线 `rgba(255,255,255,0.07)`
   - **安全/盈利/正凸性薄荷绿**：`#80c6a8`（高光辉光 `#5ce0b5`）
   - **基准/资金流天蓝**：`#7db8f0`
   - **目标/警告/黄金与债券琥珀金**：`#f2bc60`
   - **结构/配置对比丁香紫**：`#b8a1ea`
   - **风险/回撤/破产红海珊瑚红**：`#ec8c98`（深警报 `#ff6b81`）
3. **数据可视化与排版铁律（纯数据、零 AI 文字砖）**：
   - 所有数字强制 `tabular-nums` 等宽对齐，核心大数字采用 **主整数粗白 + 小数/单位柔灰** 分层排版。
   - 所有折线图强制 **双层发光笔触**（外层低透明柔光晕 + 内层锐利主线）+ 垂直方向渐变填充 + 终点双环发光圆点 + 直接锚定拐点的 **1 行半透明胶囊标牌（Pill Callouts）**。
   - **彻底清除大段多行 AI 说明文字卡片**：所有解释性口径与操作手册收进默认折叠的 `Drawer / Accordion`；首屏 100% 留给 0.8 秒直读的红绿灯、曲线、柱状图与热力矩阵。
   - **零波浪号铁律**：全站中文文案禁用英文波浪号字符，统一使用 `–`、`至` 或 `约`。

---

## 四、果断瘦身清单（`该删的果断删`）

以下模块从导航、前端路由、后端公开 API（返回 `410 Gone`，同步登记于 `server/retiredProductRoutes.js`）及常规刷新流水线中**果断移除或归档停更**，释放 `60%+` 运维精力：

| 类别 | 果断删除 / 停更的模块 | 涉及代码与配置 | 处理方式 |
| :--- | :--- | :--- | :--- |
| **策略冲突项** | **Hot Breakout Pullback（短线突破回踩）** | `lib/investment_breakout_pullback.dart`、`server/config/hot-breakout-pullback-dashboard.json`、`scripts/build-breakout-pullback-artifact.py` | **彻底移除** UI 入口与路由，API 返回 `410`，停跑构建脚本 |
| **自我证伪项** | **QQQ ⇄ SCHD Valuation & Panic Rotation** | `lib/investment_qqq_schd_rotation.dart`、`server/config/qqq-schd-rotation-dashboard.json`、`scripts/build-qqq-schd-rotation-artifact.py` | **彻底移除** UI 入口与路由，API 返回 `410`，停跑构建脚本 |
| **脱节卖方项** | **Discover -> AI Insights 独立大模块** | `lib/investment_ai_insights.dart`、`lib/investment_ai_insights_export.dart` | **从主导航移除**（保留底层只读兼容或归档 `410`） |
| **冗余沙盒项** | **Strategy Builder / Rule Portfolios / 独立 Options Hedge Lab / Legacy Fundamentals** | `lib/investment_strategy_lab.dart`、`lib/investment_rule_portfolios.dart`、`lib/investment_strategy_hedge.dart`、`lib/investment_fundamentals.dart` | **全部下线精简**，不再让用户面对 5 个互相打架的实验器 |
| **重运维黑洞** | **重型手工个股 PIT 估值维护（`BA.L`/`LSEG` PDF 拆解、30 票手工拆 transcript）** | `server/valuation*` 手工运维任务与首页独立 `Research` 大 Tab | **停止手工重度个股覆盖**；仅保留 `Cmd+K` 全局搜索唤出的轻量「个股基础财务快照 + 13F 机构持仓背书抽屉」，不再与 Koyfin/Fiscal.ai 拼百科全书 |
| **过早基建项** | **原生 iOS App Store 审核与 macOS `.dmg` 打包** | `ios/`、`web/download/` | **冻结暂停**，全力打磨响应式 Flutter Web + PWA（桌面与手机双端 100% 一致流畅） |

---

## 五、全新四大核心板块架构（桌面端 & 手机端 4-Tab 100% 平权）

无论是桌面左侧 Cinema 导航栏（`>= 1100px`）还是手机底部 4-Tab 导航栏（`< 640px`），**全端完全统一为以下 4 个核心入口**，且前 3 个 Tab **100% 免登录、完全免费直接开放**。

**全站全局体验打磨 4 项标配（直击 iPhone / X 内置浏览器痛点）**：
1. **顶栏极简双切换**：常驻轻量 **`USD / ¥` 全站币种汇率切换**（照顾中产 FIRE 算人民币 `¥1,000万` 与美股实盘看美元 `$` 的无缝切换）+ 保留 **中/英双语（`ZH / EN`）切换**。
2. **0.2 秒首屏秒开壳（防 X 内置浏览器冷启动跳出）**：在 `web/index.html` 内联暗夜黑曜石 Cinema KV 静态骨架屏（带品牌顶栏与加载微光），让 iPhone 4G/5G 访客 `0.2 秒` 即见专业终端质感，后台静默加载 Flutter CanvasKit。
3. **4 大页面专属 X 社交大图预览（`og:image` / `twitter:card`）**：为 `/`、`/?view=fire`、`/?view=copycat`、`/?view=portfolio` 在 Vercel 边缘层分别注入 16:9 Cinema KV 专属预览图与精准标题，让 X 发帖链接自带高点击率卡片。
4. **1 键「脱敏分享卡」病毒裂变**：在 Tab 2（FIRE 存活热力图）与 Tab 4（我的资产进度）提供 1 键生成 Cinema KV 分享图 PNG（**Tab 4 强制隐去绝对金额，仅保留收益率曲线、年度完成百分比与 `thesisforge.tech` 水印**），方便用户安全晒到微信群与 X。

### Tab 1 · 首页 & 全天候风控雷达（`/` · 100% 免费免登录 · 核心流量承接页）
把原本分散的危机与 CTA 模块全部融为一座 **「3 秒读懂结论、10 秒判别大盘风险与 CTA 点位」** 的电影级实时作战台：
1. **顶部「今日 1 句话人话总判条」+ 3 盏实时红绿灯信标**：
   - **⓪ 3 秒人话总判条（规则引擎自动生成，非量化新手零门槛）**：置于页面最上方，用 1 句清晰人话把下方 4 大引擎汇总成操作参考（例如：`大盘估值偏高且 AI CapEx 压低回购，短期无恐慌、CTA 仍多头 → 新入金按常规节奏配置，暂未触发抄底或止盈开关`），同时在 `EWMAC`、`125DTE`、`OPRA Skew`、`Cash ERP`、`DFII10` 等专业术语旁配备极轻的 `?` 单句人话悬浮解释胶囊。
   - **① 危机观测灯（`Crisis Observatory v3.0 Plan D`）**：实时 `QQQ / VIX / VIX3M` 期限结构、`-15% Put` 11 年 OPRA 贵贱分位、4 张极简决策卡（`Base 0.20%` / `Single-Slot 1×1.25%` / `V2 50/50 止盈` / `Dual-CTA CONT_2M`）+ `>=125 DTE` CBOE 实时合约估值表。
   - **② CTA 资金流灯（`CTA Flow Radar`）**：Rob Carver 6 速 EWMAC 实时水位 `F`、31 家 13F 校准的 `SPY/QQQ` 5D/10D 价格冲击资金流曲面、Carver 竭尽抄底信号（`10/10` 胜率）与 VIX 倒挂断崖警报。
   - **③ `DBMF × KMLM` 每日实盘持仓与 CTA 点位判别器（全新整合！）**：
     - **数据源**：直接打通现有 [`/Users/yudonglu/Documents/gemini/dbmf-cta-tracker`](file:///Users/yudonglu/Documents/gemini/dbmf-cta-tracker) 管线（生产端实时拉取或同步 `https://dbmf-cta-tracker.vercel.app/api/live` / `cta_dashboard.json`，后端 `15m` 缓存代理为 `GET /api/public/dbmf-kmlm-daily`）。
     - **核心看板模块（Cinema KV 视觉重构）**：
       - **今日异动警报带**（`intelligence.alerts` & `intelligence.recentFlips`）：自动高亮 `空翻多 / 多翻空` 方向反转、单日/周度大额调仓与双 CTA 剧烈分歧。
       - **DBMF（10 大核心期货）× KMLM（22 大商品/外汇/主权债期货）多空敞口对比矩阵**（`intelligence.crossMatrix` + `dbmf.latest` + `kmlm.latest`）：清晰展示两大标杆 CTA 机构此刻对 **美股（S&P/EAFE/EM）、美债（2Y/10Y/30Y）、美元/日元/欧元、黄金/原油/农产品** 的真实方向与仓位权重。
       - **CTA 点位联合判断卡**：把 **Carver 6 速 EWMAC 模型水位** 与 **DBMF/KMLM 真实机构多空仓位 + 相对 QQQ 峰值超额收益** 放在同一屏，帮助用户一眼判断当前是 **「适合逢低攒 CTA」**、**「CTA 正在慢熊中对冲发力」** 还是 **「触发 S9 慢熊止盈抄底 QQQ 点位」**。
   - **④ 美股宏观质量、净回购与涨幅归因温度计（`US Market Quality, Buyback & Return Gauge` · 全自动 PIT 聚合 · 设计友好极简版）**：
     - **定位与克制原则**：**绝不新增第 5 个 Tab，绝不同屏平铺 4 张大图**；作为 Tab 1 下半区的长期基本面底盘，用「同舞台双视角切换」同时回答 **「美股是不是真赚现金、贵不贵、AI CapEx 有没有抽干回购、指数涨幅靠盈利还是靠炒估值」** 四个核心问题，并为 Tab 2 的 V5 双门与极端估值阀门提供底层宏观读数。
     - **设计友好渐进式布局（桌面双栏并排 / 手机优雅纵排、零认知过载）**：
       1. **顶部 1 行极简切换栏 + 4 枚等宽 KPI 胶囊（桌面 4×1 / 手机规整 2×2）**：
          - 左侧 4 选 1 范围切换胶囊：`全美股` ｜ `纳指 100` ｜ `标普 500` ｜ `Mag7 vs 其余493`。
          - 右侧 4 枚等宽数字胶囊：`市值加权 ROIC`（含历史分位）、`加权 FCF Yield`、`Cash ERP vs 10Y TIPS`、**`TTM 净回购率（扣 SBC）`**（跌穿 `0.50%` 现金流压舱石警戒线自动亮琥珀/珊瑚红预警色）＋ 1 枚人话状态灯（`🟢 便宜囤股区` / `🟡 常态盈利牛` / `🔴 重资产透支或估值警戒`）。
       2. **同舞台「2 选 1 视角切换」双图 Cinema KV（页面永远只展示 2 张高留白主图）**：
          - **视角 A（默认）· `质量与估值`**：
            - **左图 · 盈利质量 vs 重资产吞噬（2000–2026 PIT 历史双曲线）**：薄荷绿发光曲线 `市值加权 ROIC (%)` 叠加琥珀金发光曲线 `CapEx / 经营现金流 (%)`（右上角支持一键切 `FCF Margin (%)`），在 `2000 科网`、`2008 危机`、`2024–26 AI CapEx 抬升` 锚定单行胶囊标签。
            - **右图 · `Cash ERP` 股债性价比温度计（2000–2026）**：天蓝发光曲线 `市值加权 FCF Yield (%)` 对比珊瑚红虚线 `10Y TIPS 实际利率 (DFII10)`，中间绿/红渐变填充直观显示超额现金回报带，并标出 V5 双门警戒水平金线（`Cash ERP = +1.00%`），点击胶囊可一键直达 Tab 2 测算个人仓位。
          - **视角 B（一键切换）· `净回购与涨幅归因`**（直接复用已验证 PIT 算法 [`turning-time-into-capital-x/qqq_pit_net_buyback_20261219/extract_pit_qqq_buybacks.py`](file:///Users/yudonglu/Documents/gemini/turning-time-into-capital-x/qqq_pit_net_buyback_20261219/extract_pit_qqq_buybacks.py)）：
            - **左图 · 27 年 PIT 真实净回购水位（扣 SBC）vs 季度 CapEx 挤压**：薄荷绿发光曲线 `TTM 净回购率（扣 SBC）` 叠加珊瑚红水平警戒虚线 `0.50% 现金流压舱石`（标注历史 `>0.50%` 未来 1 年胜率 `87.5%`、跌穿后需甄别高估值 CapEx 周期），背景叠加琥珀金半透明 `季度 CapEx 总额` 柱状图，直观呈现资本开支对股东回报的实时挤压。
            - **右图 · 指数上涨成分四因子拆解（瀑布/堆叠柱）**：右上角提供紧凑周期胶囊 `1Y ｜ 3Y ｜ 5Y ｜ 2010–2025 长周期`，将指数年化总收益精确拆解为 **`盈利增长 (EPS)` / `估值扩张 (PE)` / `真实净缩股 (扣SBC)` / `股息 (Dividend)`** 四个贡献柱（百分点与占比一目了然），破除“涨全靠回购”或“纯泡沫”的盲猜。
       3. **默认折叠的轻量双标签抽屉（保证首屏极致清爽，按需点开）**：
          - **标签 1 · `11 大行业 ROIC×FCF 贡献`**：干净横向渐变贡献条展示各行业对美股加权 ROIC 与 FCF 的真实贡献（`+pp`），不做密密麻麻的数据表墙。
          - **标签 2 · `权重巨头净回购撕裂榜`**：横向正负对比条列出前 10 大权重股的毛回购、SBC 吞噬、真实净回购金额与 `CapEx/OCF`，一眼看清谁在硬扛护盘（如 AAPL/NVDA）、谁已转入净稀释（如 GOOGL/META/AMZN）。
     - **零手工运维数据源（`GET /api/public/us-market-quality`）**：由新增脚本 `scripts/build-us-market-quality-artifact.py` 整合 `extract_pit_qqq_buybacks.py` 逻辑，从本地 Fact OS（Sharadar `SF1` PIT 季度财报 `ncfcommon/sbcomp/capex/fcf/ncfdiv/shareswadil/netinc` + 市值 + 指数价格 + FRED `DFII10`）每财报季一趟预计算生成 `< 500 KB` 静态 JSON（`server/config/us-market-quality-dashboard.json`），运行时 `O(1)` 内存与 ETag 响应，零单票手工维护负担，且每财报季可直接复用为 `@thesisforger` 的季度 X 爆款母题图。
2. **页面底部极简转化与回访入口**：
   - 折叠式「实盘落地工具箱」（如何配置 `XNAS.L` / `DBMF.PA` / `TIPS`，涵盖 IBKR + 合规港新美券商备选 + 多币种跨境换汇工具如 Wise）+ 轻提示「想记录自己账户净值、入金柱与年度目标？10 秒免费登录开启我的资产（前 500 名建账自动获 `Founding Member` 终身早鸟徽章）」+ 极克制的 **「周五收盘 30 秒风控简报（Email 订阅）」** 一键勾选。

### Tab 2 · 退休与生命周期压测（`/?view=fire` · 100% 免费免登录 · X 爆款直达承接页）
直接承接 `@thesisforger` 在 X 上最高转化的家庭财富与退休内容：
1. **模块 A · 45 年极端危机退休存活热力镜子矩阵（1 秒对号入座）**：
   - 完整交互版 **V3 50 年全实盘指数 + 10,000 次保守蒙特卡洛压测**：
   - 默认直接展示双矩阵 Cinema KV（左：**高息红利 SCHD 10%/30% 税** vs 右：**S4 双频盾 + 弹性护栏**，`¥800万–¥2,000万 × ¥30万–¥60万含国际学校`），并允许用户自由滑动调整 **初始本金、年通胀支出、税率（`10% 协定税 / 30% 预扣税 / 爱尔兰 UCITS`）、是否启用弹性护栏**，实时刷新存活率与 4 场历史噩梦（1976 滞胀 / 2000 科网 / 2008 雷曼 / 2022 股债双杀）净值曲线。
2. **模块 B · V5 生命周期风险转移 × 3%/月 CTA 极端估值阀门入金器**：
   - 直接将 [`family-asset-dashboard/lifecycle_cta_engine.py`](file:///Users/yudonglu/Documents/gemini/family-asset-dashboard/lifecycle_cta_engine.py) 数学规则（Phase 1 年轻期 1.5x 安全帽 + 双门过滤 / Phase 2 锁债 + CAPE≥32 或 QQQ PE≥35 触发 3%/月换 CTA / Phase 3 S9 慢熊 180 天三枪收割 + 365 天锁仓 + TIPS 负利差防火墙）封装为无状态公开计算接口 `POST /api/public/lifecycle-evaluate`。
   - 用户输入年龄、退休年限、当前权益/CTA/负债与本次新入金金额，立刻输出当前所处阶段与标准化配置参考；**登录后自动记住个人家庭参数与负债表，每次打开无需重填**。

### Tab 3 · 大师作业 & 13F 机构流向（`/?view=copycat` · 100% 免费免登录）
保留平台最具传播力和季度留存力的机构研究模块，全面换装 Cinema KV 风格：
1. **大师作业（`Copycat Playbook`）**：默认旗舰 **`80% QQQ + 20% Ex-QQQ 垄断复利者`**（`Top-5 信念加权` ⇄ `Top-8 等权`）12 年连续日度 MTM 曲线、当季买卖单（含「比大师买得更便宜」筛选）、Q1 对冲基金踩雷雷达、16 位顶级大师全景矩阵与 51 季历史调仓回放。
2. **8,288 家 13F 机构共识（`13F Insights`）**：集中度榜、净买入榜、净卖出榜与板块轮动热力图。
3. **轻量个股抽屉（取代旧版重型 Research Tab）**：点击任意标的或使用 `Cmd+K` 搜索，弹出暗夜玻璃抽屉展示 Fact OS 现成核心财务指标（营收/毛利率/ROIC/FCF Margin）+ 哪些大师持有该股，不再维护重型手工个股估值。

### Tab 4 · 我的资产（`/?view=portfolio` · 需登录登记与记忆自有数据）
**严格按创始人指令，把现有 [family-asset-dashboard](file:///Users/yudonglu/Documents/gemini/family-asset-dashboard) 家庭净资产报告中最直观、最有激励感的核心视图，用 Dark-Obsidian Cinema KV 风格原汁原味搬进 `ThesisForge`：**

1. **未登录状态（零冷场演示态 + Founding Member 钩子）**：
   - 不展示空屏或报错，而是展示一套 **100% 脱敏模拟样例组合（Cinema KV Demo Preview）**，让陌生访客一眼看懂登录后能拥有多惊艳的家庭资产驾驶舱，顶部配极简 1 键免费登录按钮（Email 6 位验证码 / Google / 密码直登）与「前 500 名建账获 `Founding Member` 徽章」轻提示。
2. **登录后 30 秒极速开账引导（解决 95% 新人不会首日配 IBKR Token 的冷启动门槛）**：
   - 首次登录且尚无资产记录时，不直接甩出复杂的 IBKR Flex Token 表单，而是弹出极简 **「30 秒极速开账卡片」**——仅需填 **3 项核心数字**：① `当前总净资产`、② `历史累计投入本金`、③ `今年净资产目标 & 年度储蓄目标`（支持一键切 `USD / ¥`），点击完成**立即渲染出第一版 Cinema KV 净值对比主图与金色目标线**！
   - 后续日常只需点 1 下 **`+ 记一笔入金`（5 秒完成）** 即可持续长出入金柱子；等形成黏性后，再随时在设置中一键接入 **IBKR Flex 只读自动同步**。
3. **登录后常态驾驶舱（私人加密数据，AES-GCM + Supabase UUID 隔离）**：
   - **核心主图 1 · 全周期「累积入金线 vs 家庭总 NAV 曲线 + 周期入金柱子 + 年度目标线」三合一电影级主图**：
     - **发光薄荷绿主曲线**：总净资产 `Total NAV` 连续轨迹（支持 `全周期 / YTD / 1Y` 切换，悬浮显示当日 NAV、累计净赚、TWR 时间加权收益）。
     - **天蓝阶梯基准线**：`累积净投入本金线（Cumulative Net Deposits）`，曲线与本金线之间的渐变面积直观呈现 **累计投资净赚（绿色盈余 / 珊瑚红浮亏）**。
     - **底部叠加柱状图（`入金柱子`）**：按月/按周精确展示每一笔真实 `CASH_IN`（薄荷绿柱）与 `CASH_OUT`（珊瑚红柱）现金流柱子，清晰复盘自己的储蓄与定投执行力！
     - **发光琥珀金水平虚线（`年度目标线`）**：直接叠加在主图上标出用户自己设定的 **「今年净资产目标」**，右侧胶囊显示实时进度（如 `已完成 82.4% · 距年底目标差 $XXk`）；右上角配 **1 键「脱敏分享卡」按钮**（隐藏具体金额、仅晒进度百分比与曲线）。
   - **核心模块 2 · 自定义年度目标设置面板（`我的目标 · 可随时编辑持久化`）**：
     - 新增后端加密表/字段（`user_wealth_goals` 或扩展 `user_preferences`，路由 `GET / PUT /api/portfolio/goals`），允许每位登录用户自由配置并云端记住：
       1. **年度净资产目标**（`annualNavTargetUsd` / 支持 USD 与 RMB 切换显示）
       2. **年度新入金/储蓄目标**（`annualDepositTargetUsd` — 配套进度条与剩余月均需入金测算）
       3. **长期退休里程碑**（`targetRetireAge`、`targetRetirementNavUsd`、`annualExpenseUsd` — 与 Tab 2 FIRE/Lifecycle 引擎双向联动！）
       4. **场外低息负债登记**（可选登记房贷/低息信用贷余额与利率，自动计算真实「合并资产负债表杠杆」与「合并净资产」）
       5. **周五收盘 30 秒邮件简报开关**（`weeklyDigestEnabled`，默认引导一键开启：每周五收盘发送 3 盏风控灯状态 + DBMF/KMLM 有无空翻多 + 个人年度目标进度，成为强留存回访引擎）
   - **核心模块 3 · 多账户资产接入 + 被动收入 + V5 入金建议**：
     - 完整保留现有 **多账户 IBKR Flex 只读同步**、**5 秒快速手工记账（`+ 记一笔入金/净值快照`）**、**已确认被动收入账本（股息 + 期权权利金 + TIPS 债息）**、**持仓分布环图与个股/期权/债券明细**，并在顶部嵌入 1 张联动 Tab 2 的 **「本次新入金按 V5 规则配置建议卡」**。

---

## 六、后端安全、公开/私有 API 切分与「先免费跑黏性、未来平滑收费」底座

### 6.1 公开/私有 API 白名单切分契约（零数据泄露硬底线）

拆除全局 `app.use("/api", requireAuth)` 时，必须执行 **白名单公开 + 默认闭锁私有（Fail-Closed）** 安全架构：

| 路由分组 | 鉴权策略 | 包含端点 | 安全红线 |
| :--- | :--- | :--- | :--- |
| **公开只读数据面** | **无需登录**（IP 限流 + Vercel Edge CDN 缓存 `Cache-Control: public, s-maxage=300, stale-while-revalidate=3600`） | `/api/health`、`/api/auth/warmup`、`/api/public/crisis-observatory`、`/api/public/tail-surface`、`/api/public/cta-flow-radar`、`/api/public/dbmf-kmlm-daily`、`/api/public/us-market-quality`、`/api/public/fire-matrix`、`/api/public/lifecycle-evaluate`、`/api/public/guru-copycat-playbook`、`/api/public/gurus/*`、`/api/public/13f-insights`、`/api/public/ticker-snapshot/:symbol`、`/api/public/tips-catalog`、`/api/public/telemetry/event`（匿名脱敏事件写入，严格限流，不加公共缓存） | **严禁返回任何用户 PII、IBKR Token、私有持仓或内部数据库路径**；仅读公共预计算只读快照（严禁用户请求期现抓外部接口）；通过 Vercel CDN 边缘缓存抗住 X 爆款瞬时万级并发，确保 AWS EB 后端零穿透压力与零账单飙升 |
| **私有用户数据面** | **强制 `requireAuth`**（Supabase JWT + UUID 严格隔离） | `/api/user/me`（含账号分层与权益快照）、`/api/portfolio/*`、`/api/portfolio/goals`、`/api/portfolio/manual-deposits`、`/api/user/preferences`、`/api/user/saved-fire-profile` | 保持 `USER_DATA_ROOT` AES-GCM 加密与 `0700` 权限，未登录一律返回 `401` |
| **支付回调预留面** | **签名强校验（未配密钥返回 `501`）** | `/api/billing/webhook`（预留 Stripe / Lemon Squeezy 验签与权益同步入口） | 严禁在无密钥时放行伪造回调；冷启动免费期默认关闭 |
| **管理与内部运维面** | **强制 `requireAdmin` / Loopback Only** | `/api/admin/*`（含 `/api/admin/retention-summary`、`/api/admin/entitlements`）、`/api/internal/*` | 保持原有管理员白名单与内网回环隔离 |
| **已退役模块** | **直接拦截返回 `410 Gone`** | `/api/investment/breakout-pullback*`、`/api/investment/qqq-schd-rotation*`、`/api/investment/ai-insights*`、`/api/investment/value-flow*`、`/api/investment/strategy-rules*` | 统一写入 `server/retiredProductRoutes.js`，在鉴权与代理前拦截 |

### 6.2 先免费跑用户黏性、未来一键切换收费的后台底座（Day-1 预埋、零重写）

**核心策略**：上线初期用 **`BILLING_ENFORCEMENT_MODE=free_open`** 全员免费畅享、零付费墙打扰，先把用户日/周回访习惯和组合黏性跑扎实；同时后台第一天就按商业级 SaaS 标准铺好 **「权益分层引擎 + 留存与黏性埋点」**，未来开启收费时只需切换配置与接入 Stripe/Lemon Squeezy，**无需重构数据库、无需改前端架构、且能优雅保护早期老粉**：

1. **声明式权益与套餐引擎（`server/auth/entitlements.js` + `GET /api/user/me`）**：
   - **用户权益数据模型（持久化于后端受保护存储，按 Supabase UUID 索引）**：
     - `planTier`：`free` ｜ `founding_member`（冷启动期核心老用户标记，未来开启付费时可一键授予终身免费或半价护航，绝不背刺老粉）｜ `pro` ｜ `team`
     - `planStatus`：`active` ｜ `trialing` ｜ `past_due` ｜ `canceled`
     - `planExpiresAt`、`billingProvider`（`none` / `stripe` / `lemonsqueezy`）、`externalCustomerId`、`earlyAdopterSince`（首次建档日期）。
   - **细粒度功能开关与配额矩阵（`FEATURE_ENTITLEMENT_MATRIX` + `requireEntitlement(featureKey)` 中间件）**：
     - 环境变量 `BILLING_ENFORCEMENT_MODE` 支持三档平滑切换：`free_open`（当前默认：全站 100% 免费开放，但完整记录功能使用频次）→ `soft_limit`（仅提示额度与 Pro 预告）→ `enforced`（正式按套餐鉴权）。
     - **永远免费引流层（`free_forever` · 写入页面承诺，绝不背刺老粉）**：Tab 1 全部雷达（危机观测 / CTA 资金流 / DBMF×KMLM / 宏观质量与回购）、Tab 2 45 年 FIRE 基础压测与 V5 计算器、Tab 3 当季大师作业与 13F 核心看板、Tab 4 单账户手工记账与年度目标。
     - **未来可平滑分级的高黏性 Pro 能力（`pro_ready` · 目标定价 `$15–$29/月` 或 `$149–$199/年`，当前 `free_open` 免费放行；前 `500` 名建账用户自动标记 `founding_member` 终身早鸟特权）**：
       1. `alerts.realtime_push`（**最高刚需**：全年仅 3–5 次的危机灯变色、VIX 倒挂、DBMF/KMLM 空翻多、S9/V5 止盈抄底阀门实时邮件/Telegram/Webhook 预警）
       2. `portfolio.multi_account_limit`（多券商 IBKR Flex 自动同步 + 合并家庭资产负债表含场外低息负债 + 每月新入金精准 V5 算单）
       3. `portfolio.annual_audit_export`（一键导出个人年度资产/税务审计 PDF/CSV、51 季完整 13F 历史回溯导出）
       4. `fire.multi_scenario_cloud_save`（多套家庭退休/换房/子女国际学校情景云端保存对比）
   - **管理员一键控权接口（扩展 `server/adminPortfolioUsersRoute.js`）**：
     - `GET / POST /api/admin/entitlements`：查看全部注册用户分层分布，支持管理员手动为指定用户授予/调整 `founding_member` 或 `pro` 权益与有效期；
     - `POST /api/billing/webhook`：预埋 Stripe / Lemon Squeezy 幂等回调骨架与签名校验，冷启动期未配密钥严格返回 `501`（Fail-Closed）。

2. **轻量隐私友好用户黏性与留存埋点（`server/analytics/retentionTelemetry.js`）**：
   - **零第三方广告追踪像素、不采集任何 PII**，用每日盐值哈希匿名访客 ID + 登录用户 UUID 落盘轻量 SQLite 聚合表，在 `GET /api/admin/retention-summary` 一眼看清何时到达「开启收费临界点」：
     - **核心留存指标**：`DAU / WAU / MAU`、`WAU/MAU 黏性比`、新访客与登录用户的 **D1 / D7 / D30 留存率**；
     - **模块回访热力**：Tab 1（4 块细分点击/视角切换）、Tab 2（FIRE 滑块/V5 测算次数）、Tab 3（大师作业/13F/Cmd+K 查询）、Tab 4（登录转化率、首次入金柱登记率、年度目标设定率）；
     - **高意愿付费前置信号（PQL — Product Qualified Leads）**：自动统计「近 4 周每周回访 ≥ 3 天」「已设置个人年度目标」「已绑定 IBKR 或持续记录 ≥ 2 个月入金柱」的深度黏性用户数——**建议达成阶段门槛（如 `WAU >= 1,000` 且 `D30 >= 25%` 或深度建账用户 `>= 200`）后，再将 `BILLING_ENFORCEMENT_MODE` 从 `free_open` 切换为 `enforced`！**

---

## 七、AWS 冗余资产与旧版本彻底清理规范（降本 + 部署包瘦身 + 零误删红线）

历史迭代在仓库与 AWS（Application `thesisforge-api` / Environment `thesisforge-api-prod` / Elastic Beanstalk S3 桶 / EC2 宿主机 / CloudWatch）中积累了大量退役大文件与历史版本，必须在重塑上线过程中彻底清理瘦身：

### 7.1 代码库与 AWS 部署包瘦身（直砍 `> 13 MB` 死快照）
- 剥离并归档以下已退役模块的超大 JSON 配置与停用脚本，**禁止再被 `scripts/package-aws-backend.sh` 打包上传至 AWS**：
  - `server/config/hot-breakout-pullback-dashboard.json`（`4.5 MB`）
  - `server/config/investor-style-sp500.json`（`2.6 MB`）+ `investor-style-dashboard.json`（`2.6 MB`）+ `investor-style-nasdaq100.json`（`1.3 MB`）
  - `server/config/qqq-schd-rotation-dashboard.json`（`1.5 MB`）
  - `server/config/rule-universe-qqq.json`（`616 KB`）、`qqq-hedge-catalog.json`（`260 KB`）、`investor-strategy-taxonomy.json`（`68 KB`）、`ai-insights-universe.json` 等。
- 同步清理 Vercel 与 AWS EB 环境变量中已废弃的旧配置项（如 `ONTOLOGY_API_ORIGIN`、`ONTOLOGY_HEALTH_URL`、`ONTOLOGY_SNAPSHOT_PATH`）及对应的死代码引用。

### 7.2 AWS 云端旧版本与冗余资源自动化清理（`scripts/cleanup-aws-redundancy.mjs`）
编写可重复执行的审计与清理工具 `scripts/cleanup-aws-redundancy.mjs`，**默认强制 `--dry-run` 只输出清单与预计释放体积/月省费用，经人工核对确认后再加 `--execute` 执行**：

1. **Elastic Beanstalk 旧应用版本垃圾回收（`thesisforge-api`）**：
   - 枚举全部 EB Application Versions，**硬保护当前线上运行版本（`thesisforge-api-prod` 正在跑的 VersionLabel）＋ 最近 `5` 个已验证稳定版本**，批量删除其余几十上百个历史积灰版本（附带 `--delete-source-bundle` 同步清掉对应旧 S3 Zip）。
   - 为 `thesisforge-api` 永久开启 **EB Application Version Lifecycle Policy**（`MaxCountRule: 10`, `DeleteSourceFromS3: true`, `ServiceRole` 合规绑定），从根源杜绝未来再次堆积！
2. **S3 部署桶与临时文件清理（强受保护白名单）**：
   - 清理 S3 中孤立陈旧的 `thesisforge-*.zip` 部署包、已完成核验并打 `.done` 标记的临时 `guru-price-repairs/` 对象、以及过期未完成的分段上传（Abort Incomplete Multipart Uploads）。
   - **绝对禁止触碰清单**：用户加密备份前缀（`user-data-backups`）、当前生产数据库与回滚快照、Fact OS 原始不可变归档（`raw/`）。
3. **云端僵尸资源巡检与账单止血（仅报告，逐项确认后再删）**：
   - 检查是否存在已停用的旧 EB 环境、未挂载的孤立 EBS 卷（`available` 状态）、超龄过期 EBS 快照（**强制保留最近 `2` 份已验证完整快照**）、未绑定实例的闲置 Elastic IP、已退役 Ontology/Lightsail 残留资源；
   - 将相关 **CloudWatch Log Groups** 统一设定 **`14–30 天` 自动过期保留策略**（杜绝 `Never Expire` 无限累积日志存储费）；
   - 清理 EB EC2 宿主机 `/tmp/thesisforge-*.zip`、旧版 staging 残片与过量轮转日志，核验根卷可用空间充足。

### 7.3 清理前硬安全门禁（零事故底线）
- 执行任何 `--execute` 清理动作前，**必须先成功运行一次 `node scripts/backup-aws-user-data.mjs`** 并校验最新加密用户数据备份可完整读取；
- 严禁删除正在使用的 `thesisforge-api-prod` 环境、活跃 SQLite 数据盘、`USER_DATA_ROOT` 加密目录、`backend.thesisforge.tech` 绑定的 Elastic IP 及本地 `data/fact_os/raw`。

---

## 八、两天后（Token 刷新后）ThesisForge Agent 5-PR 落地排程

> **硬约束**：本方案于 `2026-12-22` 完成同步归档，**不在今日执行代码改动或部署**；待两天后 Token 刷新、用户发出执行指令后，ThesisForge Agent 严格按以下 5 个原子阶段推进并每阶段跑通全部质量门禁：

- **PR 1 · 拆登录墙 + 果断裁剪冗余模块 + 公开 API 白名单与 CDN 抗并发 + 权益/留存底座**
  - 更新 `server/retiredProductRoutes.js` 下线 `Breakout` / `QQQ-SCHD` / `AI Insights` / 冗余策略沙盒，并把 `> 13 MB` 退役 `server/config/*.json` 移出 AWS 部署包；
  - 将 `server/index.js` 拆分为公开只读白名单（统一附带 Vercel Edge 缓存头 `Cache-Control: public, s-maxage=300, stale-while-revalidate=3600` 抗住 X 爆款并发）与严格 `requireAuth` 私有路由，确保私密路由未登录仍 100% 返回 `401`；
  - 落地 `server/auth/entitlements.js`（默认 `BILLING_ENFORCEMENT_MODE=free_open` 全员免费放行 + 前 `500` 名建账自动 `founding_member` + `pro` 分层模型 + `GET /api/user/me` + `/api/admin/entitlements` + fail-closed `/api/billing/webhook` 骨架）与 `server/analytics/retentionTelemetry.js`（DAU/WAU/D7/D30/PQL + `/api/admin/retention-summary`）；
  - 移除 Flutter 首屏强制 `LoginScreen`，在 `web/index.html` 加入 `0.2s` Cinema KV 静态骨架屏与 4 个 Tab 专属 `og:image` 社交预览元数据，并将桌面与手机 `< 640px` 导航统一重构为 4-Tab 平权架构（顶栏带 `USD / ¥` 币种与 `ZH / EN` 双语切换）。
- **PR 2 · 全站 Dark-Obsidian Cinema KV 视觉升级 + Tab 1（3 秒总判 + 危机/CTA/DBMF×KMLM + 宏观质量/回购/归因）+ Tab 3**
  - 在 `lib/` 建立统一 `CinemaKvTheme`（黑曜石底板、玻璃卡片、发光曲线、胶囊标签、零大段文字卡）；
  - Tab 1 顶部增加规则生成的 **「今日 1 句话人话总判条」** 与专业术语 `?` 单句人话解释；接入 `dbmf-cta-tracker` 每日持仓 API/快照（`GET /api/public/dbmf-kmlm-daily`），与 `Crisis Observatory` + `CTA Flow Radar` 融合为全新免费首页 Tab 1；
  - 新增自动化预计算脚本 `scripts/build-us-market-quality-artifact.py`（融合 `extract_pit_qqq_buybacks.py` 扣 SBC 净回购与指数四因子涨幅归因逻辑）与只读接口 `GET /api/public/us-market-quality`，在 Tab 1 下半区以设计友好极简版落地「美股宏观质量、净回购与涨幅归因温度计」（4 范围切换 + 4 枚 2×2 KPI 胶囊 + 同舞台双视角切换：`质量与估值` ⇄ `净回购与涨幅归因` + 默认折叠的「11 行业贡献 / 权重巨头净回购撕裂」双标签抽屉）；
  - 同步把 Tab 3（`Copycat Playbook` + `13F Insights` + 轻量个股抽屉 + 多元合规实盘工具箱）换装 Cinema KV 风格。
- **PR 3 · 上线 Tab 2 免登录 `FIRE 45 年压测 + V5 生命周期计算器` + 1 键脱敏分享卡**
  - 将 `fire_10m_cinema_verified_data_v3_real.json` 引擎与 `lifecycle_cta_engine.py` 规则迁入后端公开接口 + Flutter 交互热力矩阵与滑块 + 1 键 Cinema KV 分享图导出；
  - 登录用户支持保存个人家庭参数并在切换设备时自动恢复。
- **PR 4 · 升级 Tab 4 `我的资产`（30 秒极速开账 + 累积入金/NAV/入金柱/年度目标 + 周五邮件简报订阅）**
  - 实现「30 秒极速开账」（3 项初始数字直出主图）+ 5 秒 `+ 记一笔入金` + `GET / PUT /api/portfolio/goals` + 周五收盘 30 秒邮件简报偏好开关（`weeklyDigestEnabled`）；
  - 用 Cinema KV `CustomPainter` 实现三合一主图（发光 NAV 曲线 + 累积净入金阶梯线 + 入金/出金柱状图 + 可自定义年度目标水平金线与进度条）+ 1 键隐藏绝对金额的脱敏分享卡导出，前端同步接入 `/api/user/me` 权益展示（免费期零弹窗、展示 `Founding Member` 徽章位）。
- **PR 5 · AWS 冗余清理与旧版本 GC + 全端验收上线**
  - 先跑 `node scripts/backup-aws-user-data.mjs` 完成用户加密备份核验；
  - 新增并运行 `scripts/cleanup-aws-redundancy.mjs --dry-run`，输出待清理 EB 旧应用版本、S3 旧包、CloudWatch 保留期、孤立 EBS/快照/旧环境变量与 EC2 空间审计报告，经创始人确认后 `--execute` 清理并启用 EB Lifecycle Policy（`MaxCountRule: 10`, `DeleteSourceFromS3: true`）；
  - 执行全套质量门禁：`flutter analyze`、`flutter test`、`npm run test:server`、`npm run test:proxy`、`npm run test:performance`、Playwright 桌面 `1440×900` + 手机 `390×844`（未登录公开态 + 登录后私有态双端零报错、零横向溢出）、提交 `trunk` 推送 GitHub、部署瘦身后的 AWS EB + Vercel 并核验 `thesisforge.tech` 与 `www.thesisforge.tech` 双域名一致。

---

## 九、v3.0 商业与架构演进增补（2026-12-25 · AI-Native MCP + GEO + 零激励裂变增长飞轮）

结合 2026–2027 年 AI 分发范式迁移（用户在 Claude / ChatGPT / Cursor 内完成投资研究而非频繁跳转孤立网页）与 Flutter Web CanvasKit 天然不被搜索引擎/AI 爬虫索引的短板，商业计划升级为 **「Web 极速终端 × 原生 Remote MCP 协议 × GEO 事实索引页 × 零激励社交裂变」四位一体商业闭环**：

1. **原生 Remote MCP 服务器 + OpenAPI 3.1（把独家数据库直接插进 Claude / ChatGPT / Cursor）**
   - 公开端点：`POST https://www.thesisforge.tech/mcp`（Streamable HTTP JSON-RPC 2.0）与 `GET /.well-known/mcp.json`、`GET /openapi.json`。
   - **免费免登录即可实测（45 次/分钟限流）**，直接暴露 ThesisForge 8 大独家时点量化能力：美股宏观质量与净回购温度计、DBMF×KMLM CTA 实盘持仓、8,185 美股 10 年财报、红利通道、8,810 家 SEC 13F 机构/主动资金流向、30 位大师持仓档案、45 年 FIRE 蒙特卡洛压测、V5 生命周期分批入金引擎。
   - **商业化锚点强化**：未来 `Pro`（`$19/月` 或 `$149/年`）不再只卖网页图表，而是具备极强机构级护城河——**无限额度 Personal MCP Key + 私有家庭资产/IBKR/TIPS 专属 MCP 工具 + 危机/大V异动实时推送**。
2. **GEO / LLM SEO 引擎（破除 Flutter Canvas 对 AI 搜索引擎的隐身盲区）**
   - 根路径部署 `/llms.txt`、`/llms-full.txt`（实时水合最新 VIX/DBMF/净回购与大师持仓数字）、`/robots.txt`（显式欢迎 `GPTBot`、`ClaudeBot`、`PerplexityBot`）、`/sitemap.xml`。
   - 服务端直出 Dark-Obsidian 语义化 HTML + `application/ld+json` 结构化事实页：`/facts`、`/facts/macro`、`/facts/cta`、`/facts/gurus`、`/facts/fire`、`/facts/stock/:symbol`，确保 ChatGPT Search / Claude Web / Perplexity / Google 直接抓取引用 ThesisForge 一手实盘数据并导流回终端。
3. **「一键喂给 Claude」+ 零激励病毒式退休体检卡**
   - 在个股财务抽屉、大师档案、大盘脉搏顶栏嵌入 **`✨ 喂给 Claude`**（一键复制当前标的完整实盘数据 + 投研专家提示词），以及 **`🔌 接入 AI`** 原生连接器弹窗（含 Claude/Cursor/ChatGPT 配置模板与**在线实测 8 大 MCP 工具 Playground**）。
   - Tab 3 `退休规划` 升级 URL 参数深链（`?view=plan&cap=1500&spend=60&tax=wht10&flex=1`）、**无按钮纯净版电影 KV「45 年退休体检等级卡（A+/A/B/C）」** PNG 导出，以及一键「复制战绩发 X/微信」，以“展示理性与安全垫”的天然炫耀感替代补贴激励，驱动自然转发与回访。
