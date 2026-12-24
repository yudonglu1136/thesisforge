import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ARTIFACT_PATH = path.join(__dirname, "config", "us-market-quality-dashboard.json");

let cachedArtifact = null;

export function loadUsMarketQualityDashboard({ scope = null } = {}) {
  if (!cachedArtifact) {
    if (!fs.existsSync(ARTIFACT_PATH)) {
      return {
        ok: false,
        error: "us_market_quality_missing",
        message: "US market quality dashboard snapshot has not been built."
      };
    }
    cachedArtifact = JSON.parse(fs.readFileSync(ARTIFACT_PATH, "utf8"));
  }
  const cleanScope = String(scope || "").trim().toLowerCase();
  if (cleanScope && cachedArtifact.scopes?.[cleanScope]) {
    return {
      ok: true,
      version: cachedArtifact.version,
      generatedAt: cachedArtifact.generatedAt,
      latestQuarter: cachedArtifact.latestQuarter,
      dfii10: cachedArtifact.dfii10,
      thresholds: cachedArtifact.thresholds,
      selectedScope: cleanScope,
      scope: cachedArtifact.scopes[cleanScope],
      sectorContributions: cachedArtifact.sectorContributions,
      top10MegaCaps: cachedArtifact.top10MegaCaps
    };
  }
  return {
    ok: true,
    ...cachedArtifact
  };
}

export function resetUsMarketQualityCacheForTests() {
  cachedArtifact = null;
}
