const OG_CARDS = {
  pulse: {
    title: "ThesisForge · 美股市场脉搏、宏观质量与扣 SBC 净回购终端",
    description:
      "100% 免费免登录开放：27 年 PIT 美股盈利质量与扣 SBC 真实净回购、DBMF × KMLM 32 期货每日机构趋势与危机对冲风控。",
    image: "https://www.thesisforge.tech/og/og-home.png"
  },
  smart_money: {
    title: "ThesisForge · 30 位投资大师季度持仓 & 8,810 家 13F 机构洞察",
    description:
      "追踪 30 位顶级投资大师最新季度 13F 持仓变动，透视 8,810 家全机构与 2,223 家主动基金持股脉搏、动态三大财报与股息通道。",
    image: "https://www.thesisforge.tech/og/og-copycat.png"
  },
  plan: {
    title: "ThesisForge · 45 年抗危机退休测算与新入金配置规划器",
    description:
      "基于 50 年真实市场指数与 4 场历史大股灾回放，直观测算 45 年退休安全底线、少攒多少本金与每笔新入金配置比例。",
    image: "https://www.thesisforge.tech/og/og-fire.png"
  },
  wealth: {
    title: "ThesisForge · 家庭净资产驾驶舱（NAV × 累积入金 × 持仓 13F 体检）",
    description:
      "30 秒建立家庭净资产曲线、入金柱与年度目标金线，支持多账户 IBKR Flex 自动同步、美债 TIPS 债息与持仓 13F 联动预警。",
    image: "https://www.thesisforge.tech/og/og-portfolio.png"
  }
};

function escapeHtml(s) {
  return String(s || "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

export default function handler(request, response) {
  const url = new URL(request.url, "https://www.thesisforge.tech");
  const view = String(url.searchParams.get("view") || url.searchParams.get("mode") || "pulse")
    .trim()
    .toLowerCase();
  const symbol = String(url.searchParams.get("symbol") || url.searchParams.get("candidate") || "")
    .trim()
    .toUpperCase()
    .replace(/[^A-Z0-9.-]/g, "");
  const guru = String(url.searchParams.get("guru") || "")
    .trim()
    .replace(/[^a-zA-Z0-9_-]/g, "");

  const key = ["plan", "fire", "lifecycle"].includes(view)
    ? "plan"
    : ["smart-money", "smart_money", "copycat", "13f", "gurus", "guru", "insights"].includes(view)
      ? "smart_money"
      : ["wealth", "portfolio", "book", "holdings", "income"].includes(view)
        ? "wealth"
        : "pulse";

  const base = OG_CARDS[key];
  let title = base.title;
  let description = base.description;
  let image = base.image;
  if (symbol) {
    title = `${symbol} 动态财报、股息通道与 13F 机构持仓 · ThesisForge`;
    description = `免费查看 ${symbol} 多年度/季度三大财务报表动态图、真实净回购与 8,810 家机构/主动基金 13F 最新加减仓。`;
    image = OG_CARDS.smart_money.image;
  } else if (guru) {
    title = `${guru} 季度 13F 重仓与调仓追踪 · ThesisForge`;
    description = `查看 ${guru} 最新季度美股重仓、集中度与历史季度变动明细。`;
    image = OG_CARDS.smart_money.image;
  }

  const canonical =
    key === "pulse" && !symbol && !guru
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
