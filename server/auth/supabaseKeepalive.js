const DEFAULT_WARMUP_TIMEOUT_MS = 4_500;
const DEFAULT_WARMUP_MAX_ATTEMPTS = 3;
const DEFAULT_WARMUP_RETRY_DELAY_MS = 850;
const DEFAULT_KEEPALIVE_INTERVAL_MS = 4 * 60 * 60 * 1000;
const DEFAULT_KEEPALIVE_INITIAL_DELAY_MS = 15_000;

function boundedInteger(value, fallback, minimum, maximum) {
  const parsed = Number.parseInt(String(value ?? ""), 10);
  if (!Number.isFinite(parsed)) return fallback;
  return Math.min(maximum, Math.max(minimum, parsed));
}

function defaultSleep(ms) {
  return new Promise((resolve) => {
    const timer = setTimeout(resolve, ms);
    timer.unref?.();
  });
}

export function isTransientSupabaseStatus(status) {
  const code = Number(status);
  if (!Number.isFinite(code)) return false;
  return code === 408 || (code >= 500 && code <= 599);
}

export function isHtmlLikeBody(contentType = "", bodyText = "") {
  const type = String(contentType || "").toLowerCase();
  if (type.includes("text/html") || type.includes("application/xhtml")) {
    return true;
  }
  const sample = String(bodyText || "").slice(0, 512).trim().toLowerCase();
  return (
    sample.startsWith("<!doctype html") ||
    sample.startsWith("<html") ||
    sample.includes("<title>") ||
    sample.includes("cf-error-details") ||
    sample.includes("invalid ssl certificate") ||
    sample.includes("hibernation-pool")
  );
}

function resolveSupabaseConfig(overrides = {}) {
  const supabaseUrl = String(overrides.supabaseUrl ?? process.env.SUPABASE_URL ?? "")
    .trim()
    .replace(/\/$/, "");
  const anonKey = String(overrides.anonKey ?? process.env.SUPABASE_ANON_KEY ?? "").trim();
  return { supabaseUrl, anonKey };
}

async function fetchWithTimeout(fetchImpl, url, init, timeoutMs) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  timer.unref?.();
  try {
    return await fetchImpl(url, {
      ...init,
      redirect: "error",
      signal: controller.signal
    });
  } finally {
    clearTimeout(timer);
  }
}

export async function warmSupabaseAuthGateway({
  supabaseUrl: overrideUrl,
  anonKey: overrideAnonKey,
  fetchImpl = globalThis.fetch,
  timeoutMs = boundedInteger(
    process.env.SUPABASE_AUTH_WARMUP_TIMEOUT_MS,
    DEFAULT_WARMUP_TIMEOUT_MS,
    250,
    15_000
  ),
  maxAttempts = boundedInteger(
    process.env.SUPABASE_AUTH_WARMUP_ATTEMPTS,
    DEFAULT_WARMUP_MAX_ATTEMPTS,
    1,
    5
  ),
  retryDelayMs = boundedInteger(
    process.env.SUPABASE_AUTH_WARMUP_RETRY_DELAY_MS,
    DEFAULT_WARMUP_RETRY_DELAY_MS,
    0,
    5_000
  ),
  sleep = defaultSleep,
  pingSettings = false
} = {}) {
  const { supabaseUrl, anonKey } = resolveSupabaseConfig({
    supabaseUrl: overrideUrl,
    anonKey: overrideAnonKey
  });
  const checkedAt = new Date().toISOString();
  if (!supabaseUrl || !anonKey) {
    return {
      ok: false,
      status: "not_configured",
      error: "auth_not_configured",
      upstreamStatus: null,
      attempts: 0,
      checkedAt
    };
  }

  let lastStatus = null;
  let lastError = "supabase_unreachable";

  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    try {
      const response = await fetchWithTimeout(
        fetchImpl,
        `${supabaseUrl}/auth/v1/health`,
        {
          method: "GET",
          headers: {
            accept: "application/json",
            apikey: anonKey
          }
        },
        timeoutMs
      );
      const contentType = response.headers?.get?.("content-type") || "";
      const bodyText = await response.text().catch(() => "");
      const htmlBody = isHtmlLikeBody(contentType, bodyText);

      if (response.ok && !htmlBody) {
        if (pingSettings) {
          try {
            const settingsResp = await fetchWithTimeout(
              fetchImpl,
              `${supabaseUrl}/auth/v1/settings`,
              {
                method: "GET",
                headers: {
                  accept: "application/json",
                  apikey: anonKey
                }
              },
              timeoutMs
            );
            await settingsResp.text().catch(() => "");
          } catch {
            // Secondary settings warm-up is best-effort once /health is ready.
          }
        }
        return {
          ok: true,
          status: "ready",
          httpStatus: response.status,
          attempts: attempt,
          checkedAt: new Date().toISOString()
        };
      }

      lastStatus = response.status;
      if (response.status === 526 || bodyText.toLowerCase().includes("invalid ssl certificate")) {
        lastError = "supabase_ssl_526";
      } else if (isTransientSupabaseStatus(response.status) || htmlBody) {
        lastError = "supabase_gateway_error";
      } else {
        // Non-transient 4xx (e.g. invalid API key); no point retrying.
        return {
          ok: false,
          status: "unavailable",
          error: "supabase_gateway_error",
          upstreamStatus: response.status,
          attempts: attempt,
          checkedAt: new Date().toISOString()
        };
      }
    } catch (error) {
      lastStatus = null;
      lastError = error?.name === "AbortError" ? "supabase_timeout" : "supabase_unreachable";
    }

    if (attempt < maxAttempts && retryDelayMs > 0) {
      await sleep(retryDelayMs * attempt);
    }
  }

  return {
    ok: false,
    status: "unavailable",
    error: lastError,
    upstreamStatus: lastStatus,
    attempts: maxAttempts,
    checkedAt: new Date().toISOString()
  };
}

export function startSupabaseKeepalive({
  fetchImpl = globalThis.fetch,
  intervalMs = boundedInteger(
    process.env.SUPABASE_KEEPALIVE_INTERVAL_MS,
    DEFAULT_KEEPALIVE_INTERVAL_MS,
    60_000,
    24 * 60 * 60 * 1000
  ),
  initialDelayMs = boundedInteger(
    process.env.SUPABASE_KEEPALIVE_INITIAL_DELAY_MS,
    DEFAULT_KEEPALIVE_INITIAL_DELAY_MS,
    0,
    5 * 60 * 1000
  ),
  sleep = defaultSleep,
  logger = console
} = {}) {
  const enabled = process.env.SUPABASE_KEEPALIVE_ENABLED !== "false";
  const { supabaseUrl, anonKey } = resolveSupabaseConfig();
  if (!enabled || !supabaseUrl || !anonKey) {
    return {
      enabled: false,
      stop() {},
      async runOnce() {
        return { ok: false, status: "disabled", attempts: 0 };
      },
      getLastResult() {
        return null;
      }
    };
  }

  let stopped = false;
  let running = false;
  let lastResult = null;
  let initialTimer = null;
  let intervalTimer = null;

  async function runOnce() {
    if (stopped || running) return lastResult;
    running = true;
    try {
      const result = await warmSupabaseAuthGateway({
        fetchImpl,
        sleep,
        pingSettings: true
      });
      lastResult = result;
      if (!result.ok) {
        logger?.warn?.(
          `[supabase-keepalive] auth gateway check failed (${result.error}, status=${result.upstreamStatus ?? "network"}, attempts=${result.attempts})`
        );
      } else if (result.attempts > 1) {
        logger?.info?.(
          `[supabase-keepalive] auth gateway woke up after ${result.attempts} attempts`
        );
      }
      return result;
    } catch (error) {
      logger?.warn?.(`[supabase-keepalive] unexpected error: ${error?.message || error}`);
      return null;
    } finally {
      running = false;
    }
  }

  initialTimer = setTimeout(() => {
    void runOnce();
  }, initialDelayMs);
  initialTimer.unref?.();

  intervalTimer = setInterval(() => {
    void runOnce();
  }, intervalMs);
  intervalTimer.unref?.();

  return {
    enabled: true,
    stop() {
      stopped = true;
      if (initialTimer) clearTimeout(initialTimer);
      if (intervalTimer) clearInterval(intervalTimer);
      initialTimer = null;
      intervalTimer = null;
    },
    runOnce,
    getLastResult() {
      return lastResult;
    }
  };
}
