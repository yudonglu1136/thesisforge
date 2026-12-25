import crypto from "node:crypto";
import {
  findUserHashByEmail,
  listAdminPortfolioUsers,
  readUserPreferenceRecord,
  readUserPreferenceRecordByHash,
  writeUserPreferenceRecord,
  writeUserPreferenceRecordByHash
} from "../userPortfolioStore.js";

export const FOUNDING_MEMBER_SEAT_CAP = 500;

export const VALID_PLAN_TIERS = new Set([
  "free",
  "founding_member",
  "pro",
  "team"
]);

export const VALID_PLAN_STATUSES = new Set([
  "active",
  "trialing",
  "past_due",
  "canceled"
]);

export const VALID_BILLING_PROVIDERS = new Set([
  "stripe",
  "lemonsqueezy",
  "creem",
  "dodo"
]);

export const FEATURE_ENTITLEMENT_MATRIX = Object.freeze({
  "radar.public_dashboard": {
    tier: "free_forever",
    description: "Tab 1 Crisis Observatory, CTA Flow Radar, DBMF x KMLM, and US Macro Quality"
  },
  "fire.public_simulator": {
    tier: "free_forever",
    description: "Tab 2 45-year FIRE survival heatmap and V5 Lifecycle deposit calculator"
  },
  "copycat.public_13f": {
    tier: "free_forever",
    description: "Tab 3 Copycat Playbook, 13F Insights, and lightweight ticker snapshot"
  },
  "portfolio.single_account_manual": {
    tier: "free_forever",
    description: "Tab 4 single-account manual deposits, NAV curve, and annual targets"
  },
  "alerts.realtime_push": {
    tier: "pro_ready",
    requiredTiers: ["founding_member", "pro", "team"],
    description: "Real-time crisis / CTA / V5 inflection alerts via Email, Telegram, or Webhook"
  },
  "portfolio.multi_account_limit": {
    tier: "pro_ready",
    requiredTiers: ["founding_member", "pro", "team"],
    description: "Multi-broker IBKR Flex auto-sync, consolidated off-broker debt sheet, and V5 deposit orders"
  },
  "portfolio.annual_audit_export": {
    tier: "pro_ready",
    requiredTiers: ["founding_member", "pro", "team"],
    description: "Annual portfolio/tax audit PDF/CSV export and 51-quarter 13F replay export"
  },
  "fire.multi_scenario_cloud_save": {
    tier: "pro_ready",
    requiredTiers: ["founding_member", "pro", "team"],
    description: "Multi-scenario cloud-saved household retirement comparisons"
  }
});

export function getBillingEnforcementMode() {
  const raw = String(process.env.BILLING_ENFORCEMENT_MODE || "free_open")
    .trim()
    .toLowerCase();
  if (raw === "soft_limit" || raw === "enforced") return raw;
  return "free_open";
}

function normalizeEntitlementRecord(raw = {}, updatedAt = "") {
  const tier = VALID_PLAN_TIERS.has(raw?.planTier) ? raw.planTier : "free";
  const status = VALID_PLAN_STATUSES.has(raw?.planStatus) ? raw.planStatus : "active";
  const foundingSeatNumber = Number.isInteger(raw?.foundingSeatNumber) && raw.foundingSeatNumber > 0
    ? raw.foundingSeatNumber
    : null;
  return {
    planTier: tier,
    planStatus: status,
    planExpiresAt: raw?.planExpiresAt ? String(raw.planExpiresAt) : null,
    billingProvider: VALID_BILLING_PROVIDERS.has(raw?.billingProvider)
      ? raw.billingProvider
      : "none",
    externalCustomerId: raw?.externalCustomerId ? String(raw.externalCustomerId) : null,
    earlyAdopterSince: raw?.earlyAdopterSince ? String(raw.earlyAdopterSince) : null,
    foundingSeatNumber,
    grantReason: raw?.grantReason ? String(raw.grantReason) : null,
    updatedAt: String(raw?.updatedAt || updatedAt || "")
  };
}

export function getUserEntitlements(user) {
  if (!user?.id && !user?.adminPortfolioHash) {
    return normalizeEntitlementRecord({});
  }
  const rec = readUserPreferenceRecord(user, "entitlements");
  return normalizeEntitlementRecord(rec?.value || {}, rec?.updatedAt || "");
}

export function countFoundingMembers() {
  try {
    const listed = listAdminPortfolioUsers();
    const users = Array.isArray(listed) ? listed : Array.isArray(listed?.users) ? listed.users : [];
    let count = 0;
    for (const item of users) {
      const rec = readUserPreferenceRecordByHash(item.userHash, "entitlements");
      if (rec?.value?.planTier === "founding_member") {
        count += 1;
      }
    }
    return count;
  } catch {
    return 0;
  }
}

export function maybeGrantFoundingMember(user, reason = "portfolio_builder") {
  if (!user?.id && !user?.adminPortfolioHash) return null;
  const current = getUserEntitlements(user);
  if (current.planTier !== "free") {
    return current;
  }
  const claimed = countFoundingMembers();
  if (claimed >= FOUNDING_MEMBER_SEAT_CAP) {
    return current;
  }
  const now = new Date().toISOString();
  const next = {
    ...current,
    planTier: "founding_member",
    planStatus: "active",
    earlyAdopterSince: current.earlyAdopterSince || now,
    foundingSeatNumber: claimed + 1,
    grantReason: reason,
    updatedAt: now
  };
  writeUserPreferenceRecord(user, "entitlements", next);
  return normalizeEntitlementRecord(next, now);
}

export function setUserEntitlementsByHash(userHash, patch = {}) {
  const existingRec = readUserPreferenceRecordByHash(userHash, "entitlements");
  const current = normalizeEntitlementRecord(existingRec?.value || {}, existingRec?.updatedAt || "");
  const nextTier = patch.planTier !== undefined ? String(patch.planTier).trim() : current.planTier;
  if (!VALID_PLAN_TIERS.has(nextTier)) {
    throw new Error(`Unsupported planTier '${nextTier}'.`);
  }
  const nextStatus = patch.planStatus !== undefined
    ? String(patch.planStatus).trim()
    : current.planStatus;
  if (!VALID_PLAN_STATUSES.has(nextStatus)) {
    throw new Error(`Unsupported planStatus '${nextStatus}'.`);
  }
  const now = new Date().toISOString();
  let foundingSeatNumber = current.foundingSeatNumber;
  if (nextTier === "founding_member" && !foundingSeatNumber) {
    foundingSeatNumber = countFoundingMembers() + 1;
  }
  const next = {
    ...current,
    planTier: nextTier,
    planStatus: nextStatus,
    planExpiresAt: patch.planExpiresAt !== undefined
      ? (patch.planExpiresAt ? String(patch.planExpiresAt) : null)
      : current.planExpiresAt,
    billingProvider: patch.billingProvider !== undefined
      ? (VALID_BILLING_PROVIDERS.has(patch.billingProvider) ? patch.billingProvider : "none")
      : current.billingProvider,
    externalCustomerId: patch.externalCustomerId !== undefined
      ? (patch.externalCustomerId ? String(patch.externalCustomerId) : null)
      : current.externalCustomerId,
    earlyAdopterSince: current.earlyAdopterSince || (nextTier === "founding_member" ? now : null),
    foundingSeatNumber,
    grantReason: patch.grantReason !== undefined ? String(patch.grantReason || "") : current.grantReason,
    updatedAt: now
  };
  writeUserPreferenceRecordByHash(userHash, "entitlements", next);
  return normalizeEntitlementRecord(next, now);
}

export function evaluateFeatureAccess(entitlements, featureKey, mode = getBillingEnforcementMode()) {
  const spec = FEATURE_ENTITLEMENT_MATRIX[featureKey];
  if (!spec || spec.tier === "free_forever") {
    return {
      allowed: true,
      enforced: false,
      mode,
      featureKey,
      requiredTier: "free",
      currentTier: entitlements?.planTier || "free",
      reason: "free_forever"
    };
  }
  const required = spec.requiredTiers || ["founding_member", "pro", "team"];
  const currentTier = entitlements?.planTier || "free";
  const status = entitlements?.planStatus || "active";
  const expired = Boolean(
    entitlements?.planExpiresAt &&
    Date.parse(entitlements.planExpiresAt) < Date.now()
  );
  const hasTier = required.includes(currentTier) && (status === "active" || status === "trialing") && !expired;

  if (mode === "free_open") {
    return {
      allowed: true,
      enforced: false,
      mode,
      featureKey,
      requiredTier: "pro",
      currentTier,
      reason: hasTier ? "entitled" : "free_open_override"
    };
  }
  if (mode === "soft_limit") {
    return {
      allowed: true,
      enforced: false,
      softPrompt: !hasTier,
      mode,
      featureKey,
      requiredTier: "pro",
      currentTier,
      reason: hasTier ? "entitled" : "soft_limit_preview"
    };
  }
  return {
    allowed: hasTier,
    enforced: true,
    mode,
    featureKey,
    requiredTier: "pro",
    currentTier,
    reason: hasTier ? "entitled" : "upgrade_required"
  };
}

export function requireEntitlement(featureKey) {
  return (request, response, next) => {
    const entitlements = getUserEntitlements(request.user);
    const verdict = evaluateFeatureAccess(entitlements, featureKey);
    request.entitlementVerdict = verdict;
    if (!verdict.allowed) {
      response.setHeader("Cache-Control", "no-store");
      response.status(402).json({
        ok: false,
        error: "entitlement_required",
        featureKey,
        requiredTier: verdict.requiredTier,
        currentTier: verdict.currentTier,
        message: "This feature requires Founding Member or Pro access."
      });
      return;
    }
    next();
  };
}

function timingSafeHexMatch(left, right) {
  const a = Buffer.from(String(left || ""), "utf8");
  const b = Buffer.from(String(right || ""), "utf8");
  if (!a.length || a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

export function verifyBillingWebhookSignature(request, rawBodyText) {
  const creemSecret = String(process.env.CREEM_WEBHOOK_SECRET || "").trim();
  const stripeSecret = String(process.env.STRIPE_WEBHOOK_SECRET || "").trim();
  const lemonSecret = String(process.env.LEMONSQUEEZY_WEBHOOK_SECRET || "").trim();
  if (!creemSecret && !stripeSecret && !lemonSecret) {
    return { configured: false, valid: false, provider: null };
  }
  const creemSig = String(request.headers?.["creem-signature"] || "").trim().toLowerCase();
  if (creemSecret && creemSig) {
    const digest = crypto
      .createHmac("sha256", creemSecret)
      .update(rawBodyText)
      .digest("hex")
      .toLowerCase();
    return {
      configured: true,
      valid: timingSafeHexMatch(digest, creemSig),
      provider: "creem"
    };
  }
  const lemonSig = String(request.headers?.["x-signature"] || "").trim().toLowerCase();
  if (lemonSecret && lemonSig) {
    const digest = crypto
      .createHmac("sha256", lemonSecret)
      .update(rawBodyText)
      .digest("hex")
      .toLowerCase();
    return {
      configured: true,
      valid: timingSafeHexMatch(digest, lemonSig),
      provider: "lemonsqueezy"
    };
  }
  const stripeSig = String(request.headers?.["stripe-signature"] || "").trim();
  if (stripeSecret && stripeSig) {
    const parts = Object.fromEntries(
      stripeSig.split(",").map((kv) => kv.split("=").map((s) => s.trim()))
    );
    if (!parts.t || !parts.v1) {
      return { configured: true, valid: false, provider: "stripe" };
    }
    const signedPayload = `${parts.t}.${rawBodyText}`;
    const digest = crypto
      .createHmac("sha256", stripeSecret)
      .update(signedPayload)
      .digest("hex");
    return {
      configured: true,
      valid: timingSafeHexMatch(digest, parts.v1),
      provider: "stripe"
    };
  }
  return { configured: true, valid: false, provider: null };
}

function firstNonEmptyEnv(...keys) {
  for (const key of keys) {
    const value = String(process.env[key] || "").trim();
    if (value) return value;
  }
  return null;
}

const DEFAULT_CREEM_CHECKOUT_URLS = Object.freeze({
  earlyBirdAnnual: "https://www.creem.io/product/prod_qN0WSz4W6nUKJhc1b46zY",
  proMonthly: "https://www.creem.io/product/prod_3dcwH5KpZkpyEiIX9G6i2T",
  proAnnual: "https://www.creem.io/product/prod_5cjMXHWvt5VQBQaJH1JW4t",
  apiMonthly: "https://www.creem.io/product/prod_5MlnMGOYdATxkN0bJcf43I",
  starterKitOneTime: "https://www.creem.io/product/prod_1K0WoUzfcUh8HgI8ItuOy3"
});

export function getPublicBillingPlans() {
  const mode = getBillingEnforcementMode();
  const claimed = countFoundingMembers();
  const creemConfigured = Boolean(
    firstNonEmptyEnv(
      "CREEM_WEBHOOK_SECRET",
      "CREEM_EARLYBIRD_URL",
      "CREEM_PRO_MONTHLY_URL",
      "CREEM_PRO_ANNUAL_URL",
      "CREEM_API_URL",
      "CREEM_STARTER_KIT_URL"
    )
  );
  const checkoutUrls = {
    earlyBirdAnnual: firstNonEmptyEnv("CREEM_EARLYBIRD_URL", "LEMONSQUEEZY_EARLYBIRD_URL")
      || (creemConfigured ? DEFAULT_CREEM_CHECKOUT_URLS.earlyBirdAnnual : null),
    proMonthly: firstNonEmptyEnv("CREEM_PRO_MONTHLY_URL", "LEMONSQUEEZY_PRO_MONTHLY_URL")
      || (creemConfigured ? DEFAULT_CREEM_CHECKOUT_URLS.proMonthly : null),
    proAnnual: firstNonEmptyEnv("CREEM_PRO_ANNUAL_URL", "LEMONSQUEEZY_PRO_ANNUAL_URL")
      || (creemConfigured ? DEFAULT_CREEM_CHECKOUT_URLS.proAnnual : null),
    apiMonthly: firstNonEmptyEnv("CREEM_API_URL", "LEMONSQUEEZY_API_URL")
      || (creemConfigured ? DEFAULT_CREEM_CHECKOUT_URLS.apiMonthly : null),
    starterKitOneTime: firstNonEmptyEnv("CREEM_STARTER_KIT_URL", "LEMONSQUEEZY_STARTER_KIT_URL")
      || (creemConfigured ? DEFAULT_CREEM_CHECKOUT_URLS.starterKitOneTime : null)
  };
  const activeProvider = creemConfigured
    ? "creem"
    : firstNonEmptyEnv(
        "LEMONSQUEEZY_WEBHOOK_SECRET",
        "LEMONSQUEEZY_EARLYBIRD_URL",
        "LEMONSQUEEZY_PRO_MONTHLY_URL"
      )
      ? "lemonsqueezy"
      : firstNonEmptyEnv("STRIPE_WEBHOOK_SECRET")
        ? "stripe"
        : "none";
  return {
    ok: true,
    billingEnforcementMode: mode,
    billingProvider: activeProvider,
    checkoutEnabled: Object.values(checkoutUrls).some(Boolean),
    foundingSeats: {
      cap: FOUNDING_MEMBER_SEAT_CAP,
      claimed,
      remaining: Math.max(0, FOUNDING_MEMBER_SEAT_CAP - claimed)
    },
    tiers: [
      {
        id: "free",
        nameZh: "免费开放终端",
        nameEn: "Free Open Terminal",
        priceUsd: 0,
        interval: "forever",
        highlights: [
          "All 4 tabs & 8 public Remote MCP tools (45 req/min)",
          "8,185 US stocks PIT 10Y financials, 8,810 13F & 30 superinvestors",
          "Personal manual Wealth Home ledger & 45-year FIRE simulator"
        ],
        checkoutUrl: null
      },
      {
        id: "pro_earlybird",
        nameZh: "早鸟专业版（首批 500 席）",
        nameEn: "Early Bird Pro (First 500 Seats)",
        priceUsd: 99,
        interval: "year",
        highlights: [
          "Multi-account IBKR Flex auto-sync + off-broker debt & TIPS tracking",
          "Personal Wealth MCP Key (240 req/min + private portfolio audit tools)",
          "Real-time Plan D Options Shield & CTA Flip alerts + Friday personalized brief"
        ],
        checkoutUrl: checkoutUrls.earlyBirdAnnual || checkoutUrls.proAnnual
      },
      {
        id: "pro",
        nameZh: "Pro 专业版",
        nameEn: "Pro Investor",
        priceUsdMonthly: 19,
        priceUsdAnnual: 149,
        interval: "month_or_year",
        checkoutUrlMonthly: checkoutUrls.proMonthly,
        checkoutUrlAnnual: checkoutUrls.proAnnual
      },
      {
        id: "team_api",
        nameZh: "AI Quant / 高频 MCP API",
        nameEn: "AI Quant / High-Quota MCP API",
        priceUsd: 49,
        interval: "month",
        highlights: [
          "High-throughput Remote MCP & OpenAPI access for autonomous agents & bots",
          "Dedicated Personal Wealth + 13F batch screening endpoints"
        ],
        checkoutUrl: checkoutUrls.apiMonthly
      },
      {
        id: "starter_kit",
        nameZh: "45 年抗危机与期权尾盾买断包",
        nameEn: "FIRE & Options Tail-Shield Buyout Kit",
        priceUsd: 59,
        interval: "one_time",
        highlights: [
          "Complete Python/Excel 50Y real-index simulator + Claude MCP prompt pack",
          "Plan D Always-On QQQ/SPY 1 Ct/100 Shares sizing workbook"
        ],
        checkoutUrl: checkoutUrls.starterKitOneTime
      }
    ]
  };
}

export function mountPublicBillingPlansRoute(app) {
  app.get("/api/public/billing/plans", (_request, response) => {
    response.setHeader("Cache-Control", "public, s-maxage=120, stale-while-revalidate=600");
    response.json(getPublicBillingPlans());
  });
}

export function processLemonSqueezyWebhookEvent(payload = {}) {
  const eventName = String(payload?.meta?.event_name || "").trim().toLowerCase();
  const customData = payload?.meta?.custom_data || {};
  const attrs = payload?.data?.attributes || {};
  const rawHash = String(customData.user_hash || customData.userHash || "").trim().toLowerCase();
  const email = String(attrs.user_email || customData.email || "").trim().toLowerCase();

  let targetHash = /^[a-f0-9]{40}$/.test(rawHash) ? rawHash : "";
  if (!targetHash && email) {
    const found = findUserHashByEmail(email);
    if (found?.userHash) targetHash = found.userHash;
  }
  if (!targetHash) {
    return { applied: false, reason: "user_not_found", eventName, email: email || null };
  }

  const labelText = `${attrs.product_name || ""} ${attrs.variant_name || ""}`.toLowerCase();
  const customerId = attrs.customer_id != null ? String(attrs.customer_id) : null;
  const expiresAt = attrs.ends_at || attrs.renews_at || null;

  if (
    eventName === "subscription_created" ||
    eventName === "subscription_updated" ||
    eventName === "subscription_resumed" ||
    eventName === "subscription_payment_success"
  ) {
    const statusRaw = String(attrs.status || "active").toLowerCase();
    const isActiveLike = ["active", "on_trial", "paid"].includes(statusRaw);
    const tier = /\b(api|team|quant)\b/.test(labelText)
      ? "team"
      : /\b(founding|early)\b/.test(labelText)
        ? "founding_member"
        : "pro";
    const updated = setUserEntitlementsByHash(targetHash, {
      planTier: isActiveLike ? tier : "free",
      planStatus: statusRaw === "on_trial" ? "trialing" : statusRaw === "past_due" ? "past_due" : isActiveLike ? "active" : "canceled",
      planExpiresAt: expiresAt,
      billingProvider: "lemonsqueezy",
      externalCustomerId: customerId,
      grantReason: `lemonsqueezy:${eventName}`
    });
    return { applied: true, eventName, userHash: targetHash, entitlements: updated };
  }

  if (eventName === "subscription_cancelled") {
    const updated = setUserEntitlementsByHash(targetHash, {
      planStatus: "canceled",
      planExpiresAt: expiresAt,
      billingProvider: "lemonsqueezy",
      externalCustomerId: customerId,
      grantReason: "lemonsqueezy:subscription_cancelled"
    });
    return { applied: true, eventName, userHash: targetHash, entitlements: updated };
  }

  if (eventName === "subscription_expired") {
    const updated = setUserEntitlementsByHash(targetHash, {
      planTier: "free",
      planStatus: "canceled",
      planExpiresAt: expiresAt,
      billingProvider: "lemonsqueezy",
      externalCustomerId: customerId,
      grantReason: "lemonsqueezy:subscription_expired"
    });
    return { applied: true, eventName, userHash: targetHash, entitlements: updated };
  }

  if (eventName === "order_created") {
    const isOneTimeKit = /\b(kit|starter|buyout|pack|workbook)\b/.test(labelText);
    const isProGrant = /\b(pro|founding|early|lifetime|annual)\b/.test(labelText);
    if (isProGrant || isOneTimeKit) {
      const updated = setUserEntitlementsByHash(targetHash, {
        ...(isProGrant ? { planTier: /\b(founding|early)\b/.test(labelText) ? "founding_member" : "pro", planStatus: "active" } : {}),
        billingProvider: "lemonsqueezy",
        externalCustomerId: customerId,
        grantReason: isOneTimeKit ? "lemonsqueezy:starter_kit_buyout" : "lemonsqueezy:order_created"
      });
      return { applied: true, eventName, userHash: targetHash, entitlements: updated };
    }
  }

  return { applied: false, reason: "event_ignored", eventName, userHash: targetHash };
}

export function processCreemWebhookEvent(payload = {}) {
  const eventType = String(payload?.eventType || payload?.event_type || "").trim().toLowerCase();
  const obj = payload?.object || payload?.data || {};
  const metadata = obj?.metadata || obj?.order?.metadata || obj?.subscription?.metadata || payload?.metadata || {};
  const rawHash = String(metadata?.user_hash || metadata?.userHash || "").trim().toLowerCase();
  const email = String(
    obj?.customer?.email ||
    obj?.customer_email ||
    obj?.subscription?.customer?.email ||
    metadata?.email ||
    ""
  ).trim().toLowerCase();

  let targetHash = /^[a-f0-9]{40}$/.test(rawHash) ? rawHash : "";
  if (!targetHash && email) {
    const found = findUserHashByEmail(email);
    if (found?.userHash) targetHash = found.userHash;
  }
  if (!targetHash) {
    return { applied: false, reason: "user_not_found", eventType, email: email || null };
  }

  const productObj = obj?.product || obj?.subscription?.product || {};
  const labelText = `${productObj?.name || ""} ${productObj?.description || ""} ${metadata?.tier || ""} ${metadata?.sku || ""}`.toLowerCase();
  const customerId = obj?.customer?.id != null
    ? String(obj.customer.id)
    : obj?.customer_id != null
      ? String(obj.customer_id)
      : null;
  const expiresAt =
    obj?.current_period_end_date ||
    obj?.subscription?.current_period_end_date ||
    obj?.ends_at ||
    null;

  if (
    eventType === "subscription.active" ||
    eventType === "subscription.paid" ||
    eventType === "subscription.trialing" ||
    eventType === "subscription.update" ||
    eventType === "subscription.updated"
  ) {
    const statusRaw = String(obj?.status || obj?.subscription?.status || "active").toLowerCase();
    const isActiveLike = ["active", "trialing", "paid", "completed"].includes(statusRaw);
    const tier = /\b(api|team|quant|mcp)\b/.test(labelText)
      ? "team"
      : /\b(founding|early)\b/.test(labelText)
        ? "founding_member"
        : "pro";
    const updated = setUserEntitlementsByHash(targetHash, {
      planTier: isActiveLike ? tier : "free",
      planStatus: statusRaw === "trialing" ? "trialing" : statusRaw === "past_due" || statusRaw === "unpaid" ? "past_due" : isActiveLike ? "active" : "canceled",
      planExpiresAt: expiresAt,
      billingProvider: "creem",
      externalCustomerId: customerId,
      grantReason: `creem:${eventType}`
    });
    return { applied: true, eventType, userHash: targetHash, entitlements: updated };
  }

  if (eventType === "subscription.canceled" || eventType === "subscription.scheduled_cancel") {
    const updated = setUserEntitlementsByHash(targetHash, {
      planStatus: "canceled",
      planExpiresAt: expiresAt,
      billingProvider: "creem",
      externalCustomerId: customerId,
      grantReason: `creem:${eventType}`
    });
    return { applied: true, eventType, userHash: targetHash, entitlements: updated };
  }

  if (eventType === "subscription.expired" || eventType === "refund.created") {
    const updated = setUserEntitlementsByHash(targetHash, {
      planTier: "free",
      planStatus: "canceled",
      planExpiresAt: expiresAt,
      billingProvider: "creem",
      externalCustomerId: customerId,
      grantReason: `creem:${eventType}`
    });
    return { applied: true, eventType, userHash: targetHash, entitlements: updated };
  }

  if (eventType === "checkout.completed") {
    const isOneTimeKit = /\b(kit|starter|buyout|pack|workbook|toolkit)\b/.test(labelText);
    const isTeamApi = /\b(api|team|quant|mcp)\b/.test(labelText);
    const isProGrant = isTeamApi || /\b(pro|founding|early|lifetime|annual|monthly)\b/.test(labelText);
    if (isProGrant || isOneTimeKit) {
      const updated = setUserEntitlementsByHash(targetHash, {
        ...(isProGrant
          ? {
              planTier: isTeamApi ? "team" : /\b(founding|early)\b/.test(labelText) ? "founding_member" : "pro",
              planStatus: "active"
            }
          : {}),
        planExpiresAt: expiresAt,
        billingProvider: "creem",
        externalCustomerId: customerId,
        grantReason: isOneTimeKit ? "creem:starter_kit_buyout" : "creem:checkout_completed"
      });
      return { applied: true, eventType, userHash: targetHash, entitlements: updated };
    }
  }

  return { applied: false, reason: "event_ignored", eventType, userHash: targetHash };
}

export function mountBillingWebhookRoute(app) {
  app.post("/api/billing/webhook", (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    const rawBody = typeof request.rawBody === "string" && request.rawBody.length > 0
      ? request.rawBody
      : typeof request.body === "string"
        ? request.body
        : JSON.stringify(request.body || {});
    const verification = verifyBillingWebhookSignature(request, rawBody);
    if (!verification.configured) {
      response.status(501).json({
        ok: false,
        error: "billing_provider_not_configured",
        mode: getBillingEnforcementMode(),
        message: "Billing webhook provider secrets are not configured while operating in free-open mode."
      });
      return;
    }
    if (!verification.valid) {
      response.status(400).json({
        ok: false,
        error: "invalid_webhook_signature",
        message: "Webhook signature verification failed."
      });
      return;
    }
    let outcome = { applied: false, reason: "noop" };
    if (verification.provider === "creem" || verification.provider === "lemonsqueezy") {
      try {
        const parsed = typeof request.body === "object" && request.body !== null
          ? request.body
          : JSON.parse(rawBody || "{}");
        outcome = verification.provider === "creem"
          ? processCreemWebhookEvent(parsed)
          : processLemonSqueezyWebhookEvent(parsed);
      } catch (err) {
        response.status(400).json({
          ok: false,
          error: "invalid_webhook_payload",
          message: err?.message || "Malformed JSON payload."
        });
        return;
      }
    }
    response.status(200).json({
      ok: true,
      received: true,
      provider: verification.provider,
      ...outcome
    });
  });
}

export function mountUserEntitlementRoutes(app) {
  app.get("/api/user/me", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const entitlements = getUserEntitlements(request.user);
    const mode = getBillingEnforcementMode();
    const claimed = countFoundingMembers();
    const features = {};
    for (const key of Object.keys(FEATURE_ENTITLEMENT_MATRIX)) {
      features[key] = evaluateFeatureAccess(entitlements, key, mode);
    }
    response.json({
      ok: true,
      user: {
        id: request.user?.id || null,
        email: request.user?.email || null,
        name: request.user?.name || null,
        provider: request.user?.provider || null
      },
      entitlements,
      billingEnforcementMode: mode,
      foundingMemberCap: FOUNDING_MEMBER_SEAT_CAP,
      foundingSeatsClaimed: claimed,
      foundingSeatsRemaining: Math.max(0, FOUNDING_MEMBER_SEAT_CAP - claimed),
      features
    });
  });
}

export function mountAdminEntitlementRoutes(app) {
  app.get("/api/admin/entitlements", (_request, response) => {
    response.setHeader("Cache-Control", "no-store");
    const listed = listAdminPortfolioUsers();
    const users = Array.isArray(listed) ? listed : Array.isArray(listed?.users) ? listed.users : [];
    const tierCounts = { free: 0, founding_member: 0, pro: 0, team: 0 };
    const rows = users.map((item) => {
      const rec = readUserPreferenceRecordByHash(item.userHash, "entitlements");
      const ent = normalizeEntitlementRecord(rec?.value || {}, rec?.updatedAt || "");
      tierCounts[ent.planTier] = (tierCounts[ent.planTier] || 0) + 1;
      return {
        userHash: item.userHash,
        email: item.email,
        name: item.name,
        lastSeenAt: item.lastSeenAt,
        entitlements: ent
      };
    });
    response.json({
      ok: true,
      billingEnforcementMode: getBillingEnforcementMode(),
      foundingMemberCap: FOUNDING_MEMBER_SEAT_CAP,
      tierCounts,
      totalUsers: rows.length,
      users: rows
    });
  });

  app.post("/api/admin/entitlements", (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    try {
      const userHash = String(request.body?.userHash || "").trim().toLowerCase();
      if (!/^[a-f0-9]{40}$/.test(userHash)) {
        response.status(400).json({ ok: false, error: "invalid_user_hash" });
        return;
      }
      const updated = setUserEntitlementsByHash(userHash, {
        planTier: request.body?.planTier,
        planStatus: request.body?.planStatus,
        planExpiresAt: request.body?.planExpiresAt,
        grantReason: request.body?.grantReason || "admin_grant"
      });
      response.json({ ok: true, userHash, entitlements: updated });
    } catch (error) {
      response.status(400).json({ ok: false, error: "invalid_entitlement_update", message: error.message });
    }
  });
}
