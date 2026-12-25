const OG_CARDS = {
  wealth: {
    title: "ThesisForge · 我的财富主页（今年 NAV 达标线 × 入金进度 × AI MCP）",
    description:
      "家庭资产第一主页：实时追踪今年 NAV 达标金线、入金达标完成度、I/W 状态与加/去杠杆及上盾指令；支持 Claude / ChatGPT Remote MCP 直连。",
    image: "https://www.thesisforge.tech/og/og-portfolio.png"
  },
  plan: {
    title: "ThesisForge · 45 年抗危机退休压测与今年 NAV 达标线规划器",
    description:
      "基于 50 年真实市场指数与 4 场历史大股灾回放，直观测算 45 年退休安全底线、比纯吃红利少攒多少本金与今年年底 NAV 达标线。",
    image: "https://www.thesisforge.tech/og/og-fire.png"
  },
  pulse: {
    title: "ThesisForge · 美股市场脉搏、宏观质量、扣 SBC 净回购与期权尾盾",
    description:
      "100% 免费免登录开放：27 年 PIT 美股盈利质量与扣 SBC 真实净回购、DBMF × KMLM 32 期货每日机构趋势、CTA 资金雷达与 Plan D 尾盾提示。",
    image: "https://www.thesisforge.tech/og/og-home.png"
  },
  smart_money: {
    title: "ThesisForge · 30 位投资大师季度持仓 & 8,810 家 13F 机构洞察",
    description:
      "追踪 30 位顶级投资大师最新季度 13F 持仓变动，透视 8,810 家全机构与 2,223 家主动基金持股脉搏、8,185 家美股动态三大财报与股息通道。",
    image: "https://www.thesisforge.tech/og/og-copycat.png"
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

  const base = OG_CARDS[key];
  let title = base.title;
  let description = base.description;
  let image = base.image;

  if (ai === "mcp" || ai === "playground") {
    title = "ThesisForge Remote MCP · 让 Claude / ChatGPT / Cursor 直连实时美股与私人财富库";
    description =
      "零登录免费调用 8 大美股财报/13F/CTA/FIRE 实时工具（45次/分）；登录后生成专属 Personal MCP Key 还可让 Claude 审计你的私人持仓与今年 NAV 达标进度。";
    image = OG_CARDS.pulse.image;
  } else if (symbol) {
    title = `${symbol} 10 年动态财报、股息通道与 13F 机构持仓 · ThesisForge`;
    description = `免费查看 ${symbol} 多年度/季度三大财务报表动态图、真实净回购与 8,810 家机构/主动基金 13F 最新加减仓。`;
    image = OG_CARDS.smart_money.image;
  } else if (guru) {
    title = `${guru} 季度 13F 重仓与调仓追踪 · ThesisForge`;
    description = `查看 ${guru} 最新季度美股重仓、集中度与历史季度变动明细。`;
    image = OG_CARDS.smart_money.image;
  } else if (key === "plan" && capK > 0 && spendK > 0) {
    const capStr = formatCapLabel(capK);
    const swr = ((spendK / capK) * 100).toFixed(1);
    title = `45 年退休压测 · 本金 ${capStr} / 年花 $${Math.round(spendK)}k（提取率 ${swr}%）· ThesisForge`;
    description = `1976–2026 真实指数 1 万次抗股灾压力测试：对比稳健抗危机组合（QQQ+CTA+TIPS）与高息红利 SCHD 45 年存活率，自动算出今年 NAV 达标线。`;
    image = OG_CARDS.plan.image;
  }

  const canonical =
    key === "wealth" && !symbol && !guru && !ai && !(capK > 0)
      ? "https://www.thesisforge.tech/"
      : `https://www.thesisforge.tech/${url.search || ""}`;

  const html = `<!DOCTYPE html>
<html lang="zh-CN">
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
  <meta name="twitter:site" content="@thesisforger">
  <meta name="twitter:title" content="${escapeHtml(title)}">
  <meta name="twitter:description" content="${escapeHtml(description)}">
  <meta name="twitter:image" content="${image}">
</head>
<body style="background:#06090e;color:#edf2f7;font-family:system-ui,sans-serif;padding:32px;">
  <h1>${escapeHtml(title)}</h1>
  <p>${escapeHtml(description)}</p>
</body>
</html>`;

  response.statusCode = 200;
  response.setHeader("Content-Type", "text/html; charset=utf-8");
  response.setHeader("Cache-Control", "public, s-maxage=3600, stale-while-revalidate=86400");
  response.end(html);
}
