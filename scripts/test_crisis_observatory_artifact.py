"""Pytest verification suite for Crisis Observatory v3.0 Double-Champion (Plan D) artifact."""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ARTIFACT_PATH = ROOT / "server" / "config" / "crisis-observatory-dashboard.json"


def test_v3_plan_d_artifact_benchmarks_and_strict_hygiene():
    assert ARTIFACT_PATH.exists(), "crisis-observatory-dashboard.json must exist"
    raw = ARTIFACT_PATH.read_text(encoding="utf-8")
    assert len(raw) < 3_000_000, f"Artifact exceeds 3 MB budget: {len(raw)} bytes"
    assert chr(126) not in raw, "ASCII tilde forbidden"
    for banned in (
        "FactOS",
        "FACT OS",
        "fact_os",
        "DuckDB",
        "Sharadar",
        "SQLite",
        "Wheel",
        "wheel",
        "Covered Call",
        "Short Put",
        "卖Call",
        "领口",
    ):
        assert banned not in raw, f"Forbidden legacy/internal term found: {banned}"

    doc = json.loads(raw)
    assert doc["version"] == "crisis-observatory-v3-plan-d"
    assert doc["strategy_code"] == "PlanD_TalebB020M125_DualCTA_CONT2M"
    assert doc["put_engine_code"] == "B020_M125"
    assert doc["ruleset"]["single_strategy_only"] is True
    assert doc["ruleset"]["core_overlay"]["daily_forced_delev_cap"] is False
    assert doc["ruleset"]["sleeve_b"]["tier_ladder"] == "M7G_single_1x125"
    assert doc["ruleset"]["sleeve_b"]["max_slots"] == 1
    assert doc["ruleset"]["sleeve_b"]["max_budget_pct_nav"] == 1.25
    assert doc["ruleset"]["sleeve_b"]["no_stacking"] is True
    assert doc["ruleset"]["sleeve_b"]["budget_per_slot_pct_nav"] == 1.25
    assert doc["ruleset"]["sleeve_b"]["uniform_otm_pct"] == -15
    assert doc["ruleset"]["cta_rotation"]["mode"] == "CONT_2M_5tranche_365d_LTCG"

    prov = doc["backtest"]["opra_provenance"]
    assert prov["quotes_count"] == 6382288
    assert prov["opra_end"] == "2025-12-15"
    assert prov["extended_end"] == "2026-11-25"
    assert prov["sim_extension_days"] == 238
    assert prov["bsm_calibration"]["fit_quotes_count"] == 1500755
    assert prov["bsm_calibration"]["oos_2026_real_n"] == 9937

    w11 = doc["backtest"]["windows"]["11y_opra"]
    assert w11["opra_cutoff_date"] == "2025-12-15"
    assert w11["end_date"] == "2026-11-25"
    assert w11["sim_extension_days"] == 238
    # Exact verified Route B (1x1.25% single-slot) + V2 Strict ITM 50/50 Split TP Real MIT OPRA segment (<=2025-12-15)
    assert doc["ruleset"]["take_profit"]["mode"] == "v2_strict_itm_vix_up_split50"
    assert doc["ruleset"]["take_profit"]["exec_timing"] == "t0_close_1555_1600_et"
    assert doc["ruleset"]["take_profit"]["reinvest_mode"] == "t0_close_lump_sum_100pct_qqq"
    assert doc["ruleset"]["take_profit"]["lockout_contango_days"] == 6
    assert doc["ruleset"]["take_profit"]["lockout_vr_max"] == 0.90
    assert w11["kpi_opra_verified_primary"]["end_nav"] == 822568.76
    assert w11["kpi_opra_verified_primary"]["cagr_pct"] == 21.22
    assert w11["kpi_opra_verified_primary"]["max_dd_pct"] == -22.44
    assert w11["kpi_opra_verified_primary"]["calmar"] == 0.945
    assert w11["kpi_opra_verified_primary"]["put_gross_turnover_pct_nav_yr"] == 4.95
    assert w11["kpi_opra_verified_primary"]["put_roll_salvage_pct"] == 70.5
    assert w11["kpi_opra_verified_primary"]["put_true_net_bleed_pct_nav_yr"] == 1.46
    # Full continuous window through 2026-11-25 (real spot + OPRA-residual-calibrated BSM extension)
    assert w11["kpi_primary"]["end_nav"] == 880870.07
    assert w11["kpi_primary"]["cagr_pct"] == 20.07
    assert w11["kpi_primary"]["max_dd_pct"] == -22.44
    assert w11["kpi_primary"]["calmar"] == 0.894
    assert w11["kpi_primary"]["peak_gross_leverage"] == 1.2577
    assert w11["kpi_primary"]["put_trades_m4"] == 3
    assert w11["kpi_primary"]["cta_rotation_count"] == 10
    assert len(w11["crisis_comparison"]) == 9
    assert len(w11["latch_episodes"]) == 1

    # Regression guard 1: Single-slot zero stacking + V2 Strict ITM 50/50 Split TP parity across historical OPRA curve!
    pl11 = w11["put_ledger"]
    if isinstance(pl11, dict) and "_cols" in pl11:
        pl11 = [dict(zip(pl11["_cols"], r)) for r in pl11["_rows"]]
    # Deduplicate by tranche_id (50/50 split creates 2 legs with the same tranche_id) and enforce max 1 concurrent crisis put!
    crisis_spans: dict[int, tuple[str, str]] = {}
    for p in pl11:
        if p["sleeve"] in ("crisis", "crisis_m4"):
            tid = int(p["tranche_id"])
            ed, xd = p["entry_date"], p["exit_date"]
            if tid not in crisis_spans:
                crisis_spans[tid] = (ed, xd)
            else:
                crisis_spans[tid] = (min(crisis_spans[tid][0], ed), max(crisis_spans[tid][1], xd))
    spans_sorted = sorted(crisis_spans.values())
    for idx_s, (ed, _) in enumerate(spans_sorted):
        overlaps = [q for q in spans_sorted[:idx_s] if q[0] < ed < q[1]]
        assert not overlaps, f"Multi-slot stacking regression on {ed}: {overlaps}"

    tp_0404 = [p for p in pl11 if p["exit_date"] == "2025-04-04" and "tp_" in p["exit_reason"]]
    assert len(tp_0404) == 2, f"Expected 2 Tranche-1 50% TP legs (1 crisis + 1 base) on 2025-04-04, got {len(tp_0404)}"
    assert all(p["exit_frac"] == 0.5 for p in tp_0404)
    # Regression guard 3: V2 Strict ITM blocks 2020-03-09 premature OTM exit; harvests 50% on 2020-03-12 + 50% Climax on 2020-03-16!
    tp_dates = sorted({p["exit_date"] for p in pl11 if "tp_" in p["exit_reason"]})
    assert "2020-03-09" not in tp_dates, "V1 premature OTM exit regression on 2020-03-09!"
    assert tp_dates == [
        "2018-12-21",
        "2020-03-12",
        "2020-03-16",
        "2022-05-18",
        "2022-10-11",
        "2025-04-04",
        "2026-11-20",
    ], f"Unexpected V2 T+0 TP dates: {tp_dates}"

    # Regression guard 2: Slow-Bear Latch 90D->30D invariant (ZERO 125D opens & ZERO 75D exits!)
    ds11 = w11["daily_series"]
    if isinstance(ds11, dict) and "_cols" in ds11:
        ds11 = [dict(zip(ds11["_cols"], r)) for r in ds11["_rows"]]
    dates_11 = [r["date"] for r in ds11]
    latch_by_d = {r["date"]: bool(r["latch"]) for r in ds11}
    prev_d_map = {dates_11[k]: dates_11[k - 1] for k in range(1, len(dates_11))}
    sb_puts = [p for p in pl11 if latch_by_d.get(prev_d_map.get(p["entry_date"], ""), False)]
    assert len(sb_puts) >= 6, f"Expected >=6 puts opened during 2022 Slow-Bear Latch, got {len(sb_puts)}"
    for p in sb_puts:
        assert p["target_dte"] == 90, f"Slow-Bear put opened non-90D target: {p}"
        assert p["roll_dte"] == 30, f"Slow-Bear put missing 30D roll_dte: {p}"
        assert p["entry_dte"] <= 120, f"Slow-Bear put opened 125D+ contract: {p}"
        if "tp_" not in p["exit_reason"]:
            assert p["exit_dte"] <= 35, f"Slow-Bear non-TP put exited early before 30DTE: {p}"
            assert p["exit_reason"] in ("roll_30d", "salvage_30d_slowbear"), f"Unexpected slow-bear exit reason: {p}"

    w5 = doc["backtest"]["windows"]["5y_live"]
    assert w5["zero_splice"] is True
    assert w5["end_date"] == "2026-11-25"
    # Exact verified 5Y Zero-Splice Real MIT OPRA segment (2020-12-03 -> 2025-12-15)
    assert w5["kpi_opra_verified_primary"]["end_nav"] == 253907.69
    assert w5["kpi_opra_verified_primary"]["cagr_pct"] == 20.34
    assert w5["kpi_opra_verified_primary"]["max_dd_pct"] == -21.82
    assert w5["kpi_opra_verified_primary"]["calmar"] == 0.932
    assert w5["kpi_primary"]["end_nav"] == 271903.94
    assert w5["kpi_primary"]["cagr_pct"] == 18.22
    assert w5["kpi_primary"]["max_dd_pct"] == -21.82
    assert w5["kpi_primary"]["calmar"] == 0.835
    assert w5["kpi_primary"]["peak_gross_leverage"] == 1.2426
