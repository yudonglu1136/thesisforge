# ThesisForge Dev Agent Handoff — 2026 Q4 Commercial Relaunch (5-PR Execution Brief)

> **Status**: SYNCED & LOCKED (`2026-12-22`) — **DO NOT execute code edits or deployments until the founder triggers start after token refresh (around `2026-12-24 / 12-25`).**  
> **Authoritative Spec**: [`docs/BUSINESS_PLAN_2026Q4_COMMERCIAL_RELAUNCH.md`](BUSINESS_PLAN_2026Q4_COMMERCIAL_RELAUNCH.md) & [`AGENTS.md`](../AGENTS.md) (Top Banner + Section 14).  
> **Repo Root**: `/Users/yudonglu/Documents/gemini/thesisforge` (Branch: `trunk`).

---

## 1. Non-Negotiable Founder Decisions (Read First)

1. **100% Free, Zero-Login Open Terminal (Desktop & Mobile `<640px` Full 4-Tab Parity)**:
   - Remove the global `LoginScreen` gate (`lib/main.dart`) and split `server/index.js` into **Fail-Closed Public Read-Only Whitelist (`/api/public/*`)** vs **Strict `requireAuth` Private User Data (`/api/user/*`, `/api/portfolio/*`)** vs **`requireAdmin` (`/api/admin/*`)**.
   - **Login is ONLY for saving user-specific data**: personal settings, saved FIRE/Lifecycle inputs, editable annual wealth/deposit goals, and private multi-account portfolio/IBKR registration (`Tab 4 · 我的资产`). Logged-out visitors on Tab 4 see a zero-PII Cinema KV Demo Preview + 1-click Login CTA.
2. **Full-Site Visual Upgrade to Dark-Obsidian Cinema KV (`v7.3`)**:
   - Canvas `#06090e` to `#0c131d` with subtle dot/grid atmosphere; glass cards `rgba(13,20,30,0.86)` with `1px solid rgba(255,255,255,0.08)` borders & corner viewfinder ticks; luminous dual-layer glow curves + vertical fills; canonical palette (`#80c6a8/#5ce0b5` Mint, `#7db8f0` Sky, `#f2bc60` Amber Gold, `#b8a1ea` Lilac, `#ec8c98` Coral); `tabular-nums`; 1-line translucent pill callouts; **ZERO dense multi-line AI prose boxes** (move explanations into collapsed drawers); **ZERO ASCII tilde characters** in copy.
3. **Decisive Pruning (`该删的果断删`)**:
   - Add to `server/retiredProductRoutes.js` (`410 Gone`, `Cache-Control: no-store`, before auth/proxy): `Hot Breakout Pullback`, `QQQ ⇄ SCHD Rotation`, standalone `AI Insights`, `Rule Portfolios`, `Strategy Builder`, standalone `Options Hedge Lab`, legacy `Fundamentals`, and heavy manual single-stock PIT PDF/transcript underwriting (`Research` tab replaced by `Cmd+K` lightweight Fact OS snapshot + 13F drawer).
   - Strip `> 13 MB` retired `server/config/*.json` dead snapshots out of `scripts/package-aws-backend.sh` (`hot-breakout-pullback-dashboard.json`, `investor-style-*.json`, `qqq-schd-rotation-dashboard.json`, `rule-universe-qqq.json`, `qqq-hedge-catalog.json`, etc.) and clean obsolete `ONTOLOGY_*` env vars.
   - Freeze iOS App Store & macOS `.dmg` work; focus 100% on responsive Flutter Web + PWA.

---

## 2. External Source Modules to Integrate (Read-Only Reference Paths Inside `/Users/yudonglu/Documents/gemini`)

| Target Module | Source Reference on Disk / Live API | Backend Endpoint |
| :--- | :--- | :--- |
| **Tab 1 · `DBMF × KMLM` Daily Tracker** | [`/Users/yudonglu/Documents/gemini/dbmf-cta-tracker`](file:///Users/yudonglu/Documents/gemini/dbmf-cta-tracker) & `https://dbmf-cta-tracker.vercel.app/api/live` | `GET /api/public/dbmf-kmlm-daily` (`15m` cache + fallback snapshot) |
| **Tab 1 · US Macro Quality, Net Buyback & Return Attribution Gauge (NO 5th Tab)** | Local Fact OS (`Sharadar SF1` PIT + FRED `DFII10`) + verified PIT ex-SBC buyback algorithm in [`turning-time-into-capital-x/qqq_pit_net_buyback_20261219/extract_pit_qqq_buybacks.py`](file:///Users/yudonglu/Documents/gemini/turning-time-into-capital-x/qqq_pit_net_buyback_20261219/extract_pit_qqq_buybacks.py) | `GET /api/public/us-market-quality` (quarterly precomputed static JSON `< 500 KB`) |
| **Tab 2 · FIRE 45Y Survival Matrix** | [`turning-time-into-capital-x/fire_10m_rmb_cinema_video_20261221/fire_10m_cinema_verified_data_v3_real.json`](file:///Users/yudonglu/Documents/gemini/turning-time-into-capital-x/fire_10m_rmb_cinema_video_20261221/fire_10m_cinema_verified_data_v3_real.json) | `GET /api/public/fire-matrix` |
| **Tab 2 · V5 Lifecycle × 3%/mo CTA Valve** | [`family-asset-dashboard/lifecycle_cta_engine.py`](file:///Users/yudonglu/Documents/gemini/family-asset-dashboard/lifecycle_cta_engine.py) & [`family-asset-dashboard/LIFECYCLE_CTA_STRATEGY.md`](file:///Users/yudonglu/Documents/gemini/family-asset-dashboard/LIFECYCLE_CTA_STRATEGY.md) | `POST /api/public/lifecycle-evaluate` |
| **Tab 4 · Portfolio Visual Parity (Login Required)** | [`family-asset-dashboard/render_invested_vs_nav_chart.py`](file:///Users/yudonglu/Documents/gemini/family-asset-dashboard/render_invested_vs_nav_chart.py) | `GET / PUT /api/portfolio/goals` + existing `/api/portfolio/*` |

---

## 3. Strict 5-PR Execution Sequence (Run Full Gate Per PR)

1. **PR 1 · Open Access + Module Pruning + Edge CDN Spike Shield + Free-First Entitlements & Retention Telemetry**
   - Public/private API split (`server/index.js`) with **`Cache-Control: public, s-maxage=300, stale-while-revalidate=3600`** on all `/api/public/*` read endpoints (zero on-request upstream scraping; shields AWS EB/SQLite from X viral traffic spikes); `server/retiredProductRoutes.js` updates; strip `> 13 MB` dead config bundles.
   - Build `server/auth/entitlements.js` (`BILLING_ENFORCEMENT_MODE=free_open` default, automatic `founding_member` badge for first `500` portfolio builders, `planTier`: `free`/`founding_member`/`pro`/`team`, `earlyAdopterSince`, `requireEntitlement(featureKey)` with clear "public market data free forever vs personal automation Pro" boundary, `GET /api/user/me`, admin `GET/POST /api/admin/entitlements`, fail-closed `POST /api/billing/webhook` returning `501` without provider secrets).
   - Build zero-PII `server/analytics/retentionTelemetry.js` (`POST /api/public/telemetry/event` + `GET /api/admin/retention-summary` for DAU/WAU/MAU, D1/D7/D30, module heat, PQL count).
   - Remove Flutter global `LoginScreen`; add instant `0.2s` Cinema KV HTML skeleton in `web/index.html` + dedicated 16:9 Cinema KV `og:image`/`twitter:card` tags for all 4 tab URLs; unify Desktop + Mobile `<640px` into 4-Tab navigation with global top-bar **`USD / ¥` currency toggle** + **ZH/EN bilingual parity**.
2. **PR 2 · Full Cinema KV Visual Overhaul + Tab 1 (`3-Sec Verdict + Crisis + CTA + DBMF×KMLM + Macro Quality/Buyback/Attribution`) + Tab 3 (`Copycat + 13F + Cmd+K + Multi-Tool CPA Box`)**
   - Shared `CinemaKvTheme` across Flutter web.
   - Add single-line rule-generated **「今日 1 句话人话总判条」** at top of Tab 1 + lightweight `?` single-sentence jargon tooltips (`EWMAC / 125DTE / Cash ERP / DFII10`) so non-quant HNW X visitors grasp the actionable takeaway in 3 seconds.
   - Tab 1 Lower Section Macro Gauge MUST stay ultra-clean: 4-scope pills (`全美股 / 纳指100 / 标普500 / Mag7 vs 其余493`) + 4 equal-width KPI pills (`ROIC / FCF Yield / Cash ERP / TTM Net Buyback ex-SBC`, `4×1` desktop / `2×2` mobile) + **in-stage 2-view toggle** (**View A `质量与估值`** vs **View B `净回购与涨幅归因`**, strictly 2 charts visible at once!) + collapsed-by-default dual-tab drawer (`11-Sector +pp` ｜ `Top-10 Mega-Cap Net Buyback Divergence`).
   - Tab 3 & Tab 1 footer compliant Execution Toolbox covers multi-channel tools (IBKR + 1–2 compliant HK/SG/US brokers + cross-border FX like Wise) + Friday post-close 30-second digest opt-in.
3. **PR 3 · Tab 2 (`FIRE 45Y Heatmap + V5 Lifecycle Deposit Planner`) + 1-Click Share Card**
   - Free zero-login interactive sliders + tax-rate selector (`10% / 30% / UCITS`) + guardrails toggle + 1-click Cinema KV PNG share-card export + logged-in cloud profile persistence.
4. **PR 4 · Tab 4 (`我的资产` — 30-Sec Quick Start + Cumulative Deposit/NAV/Deposit Bars/Annual Target + Friday Digest Opt-In)**
   - Implement **30-second Quick Onboarding** (3 initial inputs: current total NAV, cumulative historical deposits, annual NAV & deposit goals -> instant Cinema KV chart without forcing IBKR Flex setup on Day 1) + 5-second `+ 记一笔入金` + `GET/PUT /api/portfolio/goals` + `weeklyDigestEnabled` opt-in (`Friday close 30s signal + goal progress email`) + 1-click anonymized PNG share card (hiding absolute amounts, showing only % progress & curve + `thesisforge.tech` watermark).
   - Keep full IBKR multi-account Flex sync, optional off-broker low-rate debt lines, passive income ledger, and live V5 deposit guidance card.
5. **PR 5 · AWS Redundancy & Old-Version Cleanup + Full Production Verification**
   - **Mandatory Pre-Cleanup Backup**: Run `node scripts/backup-aws-user-data.mjs` and verify integrity FIRST.
   - Build `scripts/cleanup-aws-redundancy.mjs` (`--dry-run` default report, `--execute` ONLY after founder sign-off):
     - Prune old Elastic Beanstalk `thesisforge-api` application versions (strictly keeping live version + last 5 verified versions) and enable permanent EB Lifecycle Policy (`MaxCountRule: 10`, `DeleteSourceFromS3: true`).
     - Delete orphaned S3 deploy zips & verified `.done` `guru-price-repairs/` objects while strictly protecting encrypted user backups, active DBs, and Fact OS `raw/`.
     - Set `14–30d` CloudWatch log retention, clean EC2 `/tmp` & staging leftovers, report orphaned EBS volumes/snapshots/EIPs/old environments for explicit confirmation.
   - **Release Gates**: `flutter analyze`, `flutter test`, `npm run test:server`, `npm run test:proxy`, `npm run test:performance`, Playwright Desktop (`1440×900`) + Mobile (`390×844`) across BOTH logged-out public & logged-in private modes (`0` console/page errors, `0` horizontal overflow), commit `trunk`, push GitHub, deploy AWS EB + Vercel, verify `https://thesisforge.tech` & `https://www.thesisforge.tech` point to identical latest deployment.
