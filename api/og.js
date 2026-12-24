const OG_CARDS = {
  radar: {
    title: "ThesisForge · 免费开放美股全天候风控与宏观质量终端",
    description:
      "100% 免费免登录开放：危机观测 Plan D (638万 MIT OPRA)、CTA 资金流、DBMF × KMLM 每日期货持仓与 27 年 PIT 扣 SBC 净回购温度计。",
    image: "https://www.thesisforge.tech/og/og-home.png"
  },
  fire: {
    title: "ThesisForge · 45 年极端危机退休压测 × V5 生命周期入金器",
    description:
      "50 年全实盘指数 10,000 次保守蒙特卡洛压测热力矩阵（高息红利 SCHD vs S4 双频盾 + 弹性护栏）+ V5 3%/月 CTA 阀门实盘计算器。",
    image: "https://www.thesisforge.tech/og/og-fire.png"
  },
  copycat: {
    title: "ThesisForge · 大师作业 (80% QQQ + 20% Ex-QQQ) & 8,288 家 13F 共识",
    description:
      "16 位顶级投资大师 51 季 T+45 零前视实盘调仓、8,288 家机构 13F 流向热力与轻量个股财务快照。",
    image: "https://www.thesisforge.tech/og/og-copycat.png"
  },
  portfolio: {
    title: "ThesisForge · 家庭净资产驾驶舱（累积入金 × NAV × 入金柱 × 年度目标）",
    description:
      "30 秒极速开账生成 Cinema KV 净值曲线与年度目标金线，支持多账户 IBKR Flex 只读同步、美债 TIPS 债息账本与脱敏分享卡。",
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
  const view = String(url.searchParams.get("view") || url.searchParams.get("mode") || "radar")
    .trim()
    .toLowerCase();
  const key = ["fire", "lifecycle"].includes(view)
    ? "fire"
    : ["copycat", "13f", "gurus", "guru"].includes(view)
      ? "copycat"
      : ["portfolio", "book", "holdings", "income"].includes(view)
        ? "portfolio"
        : "radar";
  const card = OG_CARDS[key];
  const canonical =
    key === "radar"
      ? "https://www.thesisforge.tech/"
      : `https://www.thesisforge.tech/?view=${key}`;

  const html = `<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="UTF-8">
  <title>${escapeHtml(card.title)}</title>
  <meta name="description" content="${escapeHtml(card.description)}">
  <link rel="canonical" href="${canonical}">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="ThesisForge">
  <meta property="og:url" content="${canonical}">
  <meta property="og:title" content="${escapeHtml(card.title)}">
  <meta property="og:description" content="${escapeHtml(card.description)}">
  <meta property="og:image" content="${card.image}">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:site" content="@thesisforger">
  <meta name="twitter:title" content="${escapeHtml(card.title)}">
  <meta name="twitter:description" content="${escapeHtml(card.description)}">
  <meta name="twitter:image" content="${card.image}">
</head>
<body style="background:#06090e;color:#edf1f5;font-family:system-ui,sans-serif;padding:32px;">
  <h1>${escapeHtml(card.title)}</h1>
  <p>${escapeHtml(card.description)}</p>
</body>
</html>`;

  response.statusCode = 200;
  response.setHeader("Content-Type", "text/html; charset=utf-8");
  response.setHeader("Cache-Control", "public, s-maxage=3600, stale-while-revalidate=86400");
  response.end(html);
}
