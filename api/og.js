const OG_CARDS = {
  zh: {
    wealth: {
      title: "ThesisForge · 生命周期杠杆与战略风险终端",
      description:
        "双 IBKR 实盘净值曲线、今年按时退休达标金线、I/W 动态杠杆指令与 45 年抗危机矩阵。",
      image: "https://www.thesisforge.tech/og/og-wealth-zh-v2.png"
    },
    plan: {
      title: "ThesisForge · 45 年抗危机退休压测与达标线",
      description:
        "基于 1976–2026 真实指数与四场历史大股灾逐月购买力回放，测算 45 年退休安全底线与今年 NAV 达标线。",
      image: "https://www.thesisforge.tech/og/og-plan-zh-v2.png"
    },
    pulse: {
      title: "ThesisForge · 美股宏观质量与 CTA 趋势脉搏",
      description:
        "27 年 PIT 美股盈利质量、扣 SBC 真实净回购、Cash ERP 与 DBMF × KMLM 32 期货每日趋势跟踪。",
      image: "https://www.thesisforge.tech/og/og-pulse-zh-v2.png"
    },
    smart_money: {
      title: "ThesisForge · 30 位投资大师与 8,810 家 13F",
      description:
        "追踪 30 位顶级投资大师最新季度 13F 重仓共识、8,810 家机构持股脉搏与 8,185 家美股动态三大财报。",
      image: "https://www.thesisforge.tech/og/og-smart-zh-v2.png"
    }
  },
  en: {
    wealth: {
      title: "ThesisForge · Lifecycle Leverage & Crisis Risk OS",
      description:
        "Dual-IBKR consolidated ledger, backward-PV year-end target line, I/W dynamic leverage rules & 45-year crisis survival matrix.",
      image: "https://www.thesisforge.tech/og/og-wealth-en-v2.png"
    },
    plan: {
      title: "ThesisForge · 45-Year Crisis Stress Test & Target NAV",
      description:
        "1976–2026 real-CPI crash replays & 10,000-path stress testing comparing Balanced Shield vs 60/40 and Dividend SCHD.",
      image: "https://www.thesisforge.tech/og/og-plan-en-v2.png"
    },
    pulse: {
      title: "ThesisForge · US Macro Quality & CTA Flow Pulse",
      description:
        "27-year point-in-time ROIC, net buybacks ex-SBC, Cash ERP vs 10Y TIPS, and daily DBMF × KMLM 32-futures trend radar.",
      image: "https://www.thesisforge.tech/og/og-pulse-en-v2.png"
    },
    smart_money: {
      title: "ThesisForge · 30 Investing Gurus & 8,810 13F Flows",
      description:
        "Track quarterly SEC 13F consensus across 30 top investors, 8,810 institutions, and 8,185 dynamic US equity financials.",
      image: "https://www.thesisforge.tech/og/og-smart-en-v2.png"
    }
  }
};

function escapeHtml(s) {
  return String(s || "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function formatCapLabel(capK) {
  const n = Number(capK);
  if (!Number.isFinite(n) || n <= 0) return "";
  return n >= 1000 ? `$${(n / 1000).toFixed(2)}M` : `$${Math.round(n)}k`;
}

export default function handler(request, response) {
  const url = new URL(request.url, "https://www.thesisforge.tech");
  const view = String(url.searchParams.get("view") || url.searchParams.get("mode") || "wealth")
    .trim()
    .toLowerCase();
  const langParam = String(url.searchParams.get("lang") || "").trim().toLowerCase();
  const campaignParam = String(
    url.searchParams.get("utm_campaign") || url.searchParams.get("campaign") || ""
  )
    .trim()
    .toLowerCase();
  const isEn =
    langParam === "en" ||
    /(^|_)en($|_)/.test(campaignParam) ||
    campaignParam.startsWith("en_") ||
    campaignParam.endsWith("_en");
  const lang = isEn ? "en" : "zh";
  const cards = OG_CARDS[lang];

  const symbol = String(url.searchParams.get("symbol") || url.searchParams.get("candidate") || "")
    .trim()
    .toUpperCase()
    .replace(/[^A-Z0-9.-]/g, "");
  const guru = String(url.searchParams.get("guru") || "")
    .trim()
    .replace(/[^a-zA-Z0-9_-]/g, "");
  const ai = String(url.searchParams.get("ai") || "").trim().toLowerCase();
  const capK = Number(url.searchParams.get("cap") || 0);
  const spendK = Number(url.searchParams.get("spend") || 0);

  const key = ["plan", "fire", "lifecycle"].includes(view)
    ? "plan"
    : ["pulse", "radar", "macro", "cta", "crisis"].includes(view)
      ? "pulse"
      : ["smart-money", "smart_money", "copycat", "13f", "gurus", "guru", "insights"].includes(view)
        ? "smart_money"
        : "wealth";

  const base = cards[key];
  let title = base.title;
  let description = base.description;
  let image = base.image;

  if (ai === "mcp" || ai === "playground") {
    title = isEn
      ? "ThesisForge Remote MCP · Live US Financials, 13F & Portfolio Tools"
      : "ThesisForge Remote MCP · 让 Claude / ChatGPT 直连实时美股与私人财富库";
    description = isEn
      ? "Connect Claude, ChatGPT or Cursor directly to 8 live US equity, 13F, CTA and FIRE risk tools plus private portfolio telemetry."
      : "免登录调用 8 大美股财报、13F、CTA 与退休压测实时工具；登录后生成 Personal MCP Key 可让 Claude 审计私人持仓与今年达标线。";
    image = cards.pulse.image;
  } else if (symbol) {
    title = isEn
      ? `${symbol} 10Y Dynamic Financials & 13F Institutional Flows · ThesisForge`
      : `${symbol} 10 年动态财报、股息通道与 13F 机构持仓 · ThesisForge`;
    description = isEn
      ? `Inspect ${symbol} multi-year financial statements, net buybacks ex-SBC, and latest quarterly SEC 13F shifts across 8,810 institutions.`
      : `查看 ${symbol} 多年度/季度三大财务报表动态图、真实净回购与 8,810 家机构/主动基金 13F 最新加减仓。`;
    image = cards.smart_money.image;
  } else if (guru) {
    title = isEn
      ? `${guru} Quarterly 13F Holdings & Shifts · ThesisForge`
      : `${guru} 季度 13F 重仓与调仓追踪 · ThesisForge`;
    description = isEn
      ? `Track ${guru}'s latest quarterly US equity holdings, concentration, and position changes.`
      : `查看 ${guru} 最新季度美股重仓、集中度与历史季度变动明细。`;
    image = cards.smart_money.image;
  } else if (key === "plan" && capK > 0 && spendK > 0) {
    const capStr = formatCapLabel(capK);
    const swr = ((spendK / capK) * 100).toFixed(1);
    title = isEn
      ? `45Y Stress Test · ${capStr} NAV / $${Math.round(spendK)}k Spend (${swr}% SWR) · ThesisForge`
      : `45 年退休压测 · 本金 ${capStr} / 年花 $${Math.round(spendK)}k（提取率 ${swr}%）· ThesisForge`;
    description = isEn
      ? `1976–2026 real-market 10,000-path crisis stress test comparing Balanced Shield (QQQ+CTA+TIPS) vs Dividend SCHD & 60/40.`
      : `1976–2026 真实指数 1 万次抗股灾压力测试：对比稳健抗危机组合（QQQ+CTA+TIPS）与高息红利 SCHD 45 年存活率。`;
    image = cards.plan.image;
  }

  const canonical =
    key === "wealth" && !symbol && !guru && !ai && !(capK > 0) && !isEn
      ? "https://www.thesisforge.tech/"
      : `https://www.thesisforge.tech/${url.search || ""}`;
  const twitterSite = isEn ? "@Thesisforger2" : "@thesisforger";

  const html = `<!DOCTYPE html>
<html lang="${isEn ? "en" : "zh-CN"}">
<head>
  <meta charset="UTF-8">
  <title>${escapeHtml(title)}</title>
  <meta name="description" content="${escapeHtml(description)}">
  <link rel="canonical" href="${escapeHtml(canonical)}">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="ThesisForge">
  <meta property="og:url" content="${escapeHtml(canonical)}">
  <meta property="og:title" content="${escapeHtml(title)}">
  <meta property="og:description" content="${escapeHtml(description)}">
  <meta property="og:image" content="${image}">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:site" content="${twitterSite}">
  <meta name="twitter:title" content="${escapeHtml(title)}">
  <meta name="twitter:description" content="${escapeHtml(description)}">
  <meta name="twitter:image" content="${image}">
</head>
<body style="background:#04070b;color:#edf2f7;font-family:system-ui,sans-serif;padding:32px;">
  <h1>${escapeHtml(title)}</h1>
  <p>${escapeHtml(description)}</p>
</body>
</html>`;

  response.statusCode = 200;
  response.setHeader("Content-Type", "text/html; charset=utf-8");
  response.setHeader("Cache-Control", "public, s-maxage=3600, stale-while-revalidate=86400");
  response.end(html);
}
