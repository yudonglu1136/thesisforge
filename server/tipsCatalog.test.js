import test from 'node:test';
import assert from 'node:assert/strict';
import {
  cusipToUsIsin,
  enrichBondPosition,
  getTipsCatalogSnapshot,
  inferBondParValue,
  parseBondTextMetadata,
  solveSemiannualYtm,
} from './tipsCatalog.js';
import { reportAnalysisAccounts } from './portfolioReport.js';
import { analysePortfolio } from './investmentPortfolio.js';
import { portfolioPassiveIncome } from './portfolioIncome.js';
import { normalizeIbkrFlexPortfolio } from './portfolioClient.js';

test('bundled US Treasury TIPS catalog loads active official securities with valid ISINs', () => {
  const snap = getTipsCatalogSnapshot();
  assert.ok(snap.count >= 45, `expected >=45 active TIPS, got ${snap.count}`);
  assert.equal(snap.version, 'us-tips-catalog-v1');
  const tips2055 = snap.securities.find(s => s.cusip === '912810UH9');
  assert.ok(tips2055, 'expected 30Y TIPS 912810UH9 (Feb 2055)');
  assert.equal(tips2055.isin, 'US912810UH94');
  assert.equal(cusipToUsIsin('912810UH9'), 'US912810UH94');
  assert.equal(tips2055.maturityDate, '2055-02-15');
  assert.ok(Math.abs(tips2055.interestRate - 0.02375) < 1e-8);
  assert.ok(tips2055.indexRatio > 1.0);
});

test('parseBondTextMetadata parses IBKR fractional TII/T and decimal TIPS descriptions', () => {
  const tii = parseBondTextMetadata('TII 2 3/8 02/15/55');
  assert.equal(tii.looksLikeTips, true);
  assert.equal(tii.maturityDate, '2055-02-15');
  assert.ok(Math.abs(tii.couponRate - 0.02375) < 1e-8);

  const ust = parseBondTextMetadata('T 2 1/4 08/15/46');
  assert.equal(ust.looksLikeTips, false);
  assert.equal(ust.looksLikeTreasury, true);
  assert.equal(ust.maturityDate, '2046-08-15');
  assert.ok(Math.abs(ust.couponRate - 0.0225) < 1e-8);

  const desc = parseBondTextMetadata('US TREASURY INFL INDEX 0.125% 15-JAN-2030');
  assert.equal(desc.looksLikeTips, true);
  assert.equal(desc.maturityDate, '2030-01-15');
  assert.ok(Math.abs(desc.couponRate - 0.00125) < 1e-8);
});

test('inferBondParValue and solveSemiannualYtm handle both IBKR quantity conventions accurately', () => {
  // Convention A: quantity = face value (50000), multiplier = 1
  assert.equal(
    inferBondParValue({ quantity: 50000, multiplier: 1, price: 98.5, localValue: 53412, indexRatio: 1.0845 }),
    50000
  );
  // Convention B: quantity = bond count (50), multiplier = 1000
  assert.equal(
    inferBondParValue({ quantity: 50, multiplier: 1000, price: 98.5, localValue: 53412, indexRatio: 1.0845 }),
    50000
  );
  // Par clean price (100) -> YTM equals coupon rate
  const ytmAtPar = solveSemiannualYtm({ cleanPrice: 100, couponRate: 0.02375, yearsToMaturity: 10 });
  assert.ok(Math.abs(ytmAtPar - 0.02375) < 1e-4);
  // Discount price -> YTM above coupon rate
  const ytmDiscount = solveSemiannualYtm({ cleanPrice: 90, couponRate: 0.02, yearsToMaturity: 10 });
  assert.ok(ytmDiscount > 0.03 && ytmDiscount < 0.035);
});

test('analysePortfolio classifies TIPS and nominal Treasuries as kind=bond, aggregates across accounts, and builds bondSchedule passive income', () => {
  const xml = {
    FlexStatement: [
      {
        accountId: 'ACCT-1',
        fromDate: '20260101',
        toDate: '20261130',
        currency: 'USD',
        AccountInformation: { currency: 'USD' },
        EquitySummaryByReportDateInBase: { reportDate: '20261130', total: 160000, cash: 5000 },
        OpenPositions: {
          OpenPosition: [
            {
              symbol: 'QQQ',
              description: 'INVESCO QQQ TRUST',
              assetCategory: 'STK',
              currency: 'USD',
              quantity: 100,
              markPrice: 600,
              positionValue: 60000,
              costBasisMoney: 50000,
              fxRateToBase: 1,
            },
            {
              symbol: 'TII 2 3/8 02/15/55',
              description: 'TII 2 3/8 02/15/55',
              assetCategory: 'BOND',
              subCategory: 'US-T',
              currency: 'USD',
              quantity: 50000,
              markPrice: 101.25,
              positionValue: 54046.24,
              costBasisMoney: 51000,
              principalAdjustFactor: 1.06758,
              maturity: '20550215',
              fxRateToBase: 1,
            },
            {
              symbol: '91282CRE3',
              description: 'US TREASURY INFL INDEX 2.375% 15-JUL-2036',
              assetCategory: 'BOND',
              cusip: '91282CRE3',
              currency: 'USD',
              quantity: 40000,
              markPrice: 101.5,
              positionValue: 40953.22,
              costBasisMoney: 40100,
              fxRateToBase: 1,
            },
          ],
        },
        CashTransactions: {
          CashTransaction: [
            {
              transactionID: 'B1',
              type: 'Bond Interest Received',
              assetCategory: 'BOND',
              symbol: '',
              cusip: '912810UH9',
              description: 'TII 2 3/8 02/15/55 COUPON',
              currency: 'USD',
              amount: 633.88,
              dateTime: '20260815;120000',
            },
            {
              transactionID: 'B2',
              type: 'Bond Interest Paid',
              assetCategory: 'BOND',
              symbol: '91282CRE3',
              cusip: '91282CRE3',
              description: 'ACCRUED INTEREST PAID',
              currency: 'USD',
              amount: -120.0,
              dateTime: '20260901;120000',
            },
          ],
        },
        Trades: { Trade: [] },
      },
      {
        accountId: 'ACCT-2',
        fromDate: '20260101',
        toDate: '20261130',
        currency: 'USD',
        AccountInformation: { currency: 'USD' },
        EquitySummaryByReportDateInBase: { reportDate: '20261130', total: 27023.12, cash: 0 },
        OpenPositions: {
          OpenPosition: [
            {
              symbol: 'TII 2 3/8 02/15/55',
              description: 'TII 2 3/8 02/15/55',
              assetCategory: 'BOND',
              currency: 'USD',
              quantity: 25000,
              markPrice: 101.25,
              positionValue: 27023.12,
              costBasisMoney: 25500,
              principalAdjustFactor: 1.06758,
              maturity: '20550215',
              fxRateToBase: 1,
            },
          ],
        },
        CashTransactions: { CashTransaction: [] },
        Trades: { Trade: [] },
      },
    ],
  };

  const accounts = reportAnalysisAccounts(xml);
  const analysis = analysePortfolio(
    { source: { mode: 'live', userScoped: true }, connection: { status: 'linked' }, analysisAccounts: accounts },
    { asOf: '2026-12-01' }
  );
  const g = analysis.groups[0];
  assert.equal(g.currency, 'USD');

  const bonds = g.positions.filter(p => p.kind === 'bond');
  assert.equal(bonds.length, 2, 'identical TIPS across 2 accounts should aggregate into 1 row');

  const tips55 = bonds.find(p => p.cusip === '912810UH9');
  assert.ok(tips55);
  assert.equal(tips55.accountCount, 2);
  assert.equal(tips55.ticker, 'TIPS 2.375% 2055-02');
  assert.equal(tips55.isTips, true);
  assert.equal(tips55.sector, 'US TIPS');
  assert.equal(tips55.bond.parValue, 75000);
  assert.ok(Math.abs(tips55.bond.adjustedPrincipal - 75000 * 1.06758) < 1);
  assert.ok(Math.abs(tips55.unrealizedPnl - (54046.24 + 27023.12 - 51000 - 25500)) < 0.05);
  assert.equal(tips55.bond.nextCouponDate, '2027-02-15');
  assert.ok(tips55.bond.annualEstimatedCoupon > 1800 && tips55.bond.annualEstimatedCoupon < 2000);

  // Equity stress (-20%) affects ONLY equityValue (60000), leaving TIPS untouched
  assert.equal(g.equityValue, 60000);
  assert.ok(Math.abs(g.bondValue - (54046.24 + 27023.12 + 40953.22)) < 0.05);
  assert.ok(Math.abs(g.tipsValue - g.bondValue) < 0.05);
  assert.equal(g.stress[0].pnl, -12000);

  // Passive income includes confirmed net bond coupons (even with empty symbol fallback!) AND forward bondSchedule
  const passive = g.home.passiveIncome;
  assert.equal(passive.status, 'ready');
  assert.ok(Math.abs(passive.bondInterest.amount - 513.88) < 1e-6);
  assert.ok(Math.abs(passive.bondInterest.tipsAmount - 513.88) < 1e-6);
  assert.equal(passive.recentEvents[0].kind, 'bond_interest_paid');
  assert.equal(passive.recentEvents[1].kind, 'tips_coupon');
  assert.equal(passive.recentEvents[1].displayLabel, 'TIPS 2.375% 2055-02');

  const sched = passive.bondSchedule;
  assert.equal(sched.confirmed, false);
  assert.equal(sched.count, 2);
  assert.equal(sched.tipsCount, 2);
  assert.equal(sched.totalParValue, 115000);
  assert.ok(sched.totalInflationAccretion > 5000);
  assert.ok(sched.annualEstimatedCoupon > 2800);
  assert.equal(sched.nextPayout.date, '2027-01-15');
});

test('normalizeIbkrFlexPortfolio preserves bond par quantity instead of dividing by percent-of-par quote', () => {
  const parsed = {
    FlexQueryResponse: {
      FlexStatements: {
        FlexStatement: {
          accountId: 'U123456',
          currency: 'USD',
          fromDate: '20261130',
          toDate: '20261130',
          AccountInformation: { currency: 'USD', accountId: 'U123456' },
          EquitySummaryByReportDateInBase: { reportDate: '20261130', total: 54046.24, cash: 0 },
          OpenPositions: {
            OpenPosition: {
              symbol: 'TII 2 3/8 02/15/55',
              description: 'TII 2 3/8 02/15/55',
              assetCategory: 'BOND',
              currency: 'USD',
              quantity: 50000,
              markPrice: 101.25,
              positionValue: 54046.24,
              costBasisMoney: 51000,
              fxRateToBase: 1,
            },
          },
        },
      },
    },
  };
  const payload = normalizeIbkrFlexPortfolio(parsed, { captureNav: false });
  assert.equal(payload.holdings[0].quantity, 50000);
  assert.equal(payload.holdings[0].ticker, 'TII 2 3/8 02/15/55');

  // Standalone portfolioPassiveIncome also synthesizes bondSchedule when no CashTransactions exist
  const standalone = portfolioPassiveIncome(payload.analysisAccounts, 'USD', { asOf: '2026-12-01' });
  assert.equal(standalone.bondSchedule.count, 1);
  assert.equal(standalone.bondSchedule.tipsCount, 1);
  assert.equal(standalone.bondSchedule.rows[0].cusip, '912810UH9');
});

test('enrichBondPosition handles adjusted markPrice gracefully when computing Real YTM', () => {
  const b = enrichBondPosition(
    {
      ticker: '912810UH9',
      cusip: '912810UH9',
      assetCategory: 'BOND',
      currency: 'USD',
      quantity: 50000,
      price: 108.09, // already multiplied by 1.06758 index ratio (approx 101.25 clean)
      localValue: 54045,
    },
    { asOf: '2026-12-01', fxRateToBase: 1, value: 54045 }
  );
  assert.ok(b.cleanPrice > 100 && b.cleanPrice < 103);
  assert.ok(b.realYieldToMaturity > 0.02 && b.realYieldToMaturity < 0.026);
});
