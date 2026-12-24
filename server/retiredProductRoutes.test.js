import assert from 'node:assert/strict';
import test from 'node:test';
import { isRetiredApiPath, registerRetiredProductRoutes } from './retiredProductRoutes.js';

test('retired modules and aliases cannot reach old snapshot APIs', () => {
  for (const route of [
    '/api/ontology/health',
    '/api/ontology/overview',
    '/api/strategies',
    '/api/strategies/legacy/snapshot',
    '/api/decision/company/PLTR',
    '/api/market/companies/PLTR',
    '/api/overview',
    '/api/graph',
    '/api/methodology',
    '/api/timeline',
    '/api/rankings',
    '/api/company/PLTR',
    '/api/snapshot',
    '/api/investment/value-flow',
    '/api/dbmf?refresh=1',
    '/API/ONTOLOGY/',
    '/api/%6fntology/overview',
    '/api/investment/breakout-pullback',
    '/api/investment/breakout-pullback/analysis',
    '/api/investment/qqq-schd-rotation',
    '/api/investment/qqq-schd-rotation/analysis',
    '/api/investment/ai-insights',
    '/api/investment/ai-insights/rankings',
    '/api/investment/investor-styles',
    '/api/investment/investor-styles/analysis',
    '/api/investment/strategy-rules',
    '/api/investment/strategy-lab',
    '/api/investment/strategy-backtests',
    '/api/investment/hedge',
    '/api/investment/fundamentals',
    '/api/investment/fundamentals/AAPL',
    '/api/investment/fundamental-observations'
  ]) assert.equal(isRetiredApiPath(route), true, route);
});

test('current public open-terminal, Guru, portfolio, and admin routes remain available', () => {
  for (const route of [
    '/api/gurus',
    '/api/gurus/bill-ackman',
    '/api/valuation',
    '/api/valuation/PLTR',
    '/api/portfolio',
    '/api/portfolio/goals',
    '/api/user/me',
    '/api/health',
    '/api/admin/system-health',
    '/api/admin/entitlements',
    '/api/admin/retention-summary',
    '/api/public/crisis-observatory',
    '/api/public/tail-surface',
    '/api/public/cta-flow-radar',
    '/api/public/dbmf-kmlm-daily',
    '/api/public/us-market-quality',
    '/api/public/fire-matrix',
    '/api/public/lifecycle-evaluate',
    '/api/public/guru-copycat-playbook',
    '/api/public/13f-insights',
    '/api/public/ticker-snapshot/NVDA',
    '/api/investment/discover',
    '/api/investment/crisis-observatory',
    '/api/investment/cta-flow-radar',
    '/api/investment/guru-copycat-playbook',
    '/api/marketplace',
    '/api/strategies-extra',
    '/api/ontology-extra',
    '/api/graphing'
  ]) assert.equal(isRetiredApiPath(route), false, route);
});

test('retired requests return a data-free no-store 410 before authentication or network access', () => {
  let middleware;
  registerRetiredProductRoutes({use:fn=>{middleware=fn;}});
  for(const method of ['GET','POST','DELETE','HEAD']) {
    const output={headers:{}};
    const response={setHeader:(k,v)=>{output.headers[k]=v;},status:s=>{output.status=s;return response;},json:b=>{output.body=b;}};
    middleware({method,path:'/api/ontology/overview'},response,()=>assert.fail('Retired request continued'));
    assert.deepEqual(output,{headers:{'Cache-Control':'no-store'},status:410,body:{error:'module_retired'}});
  }
  let continued=false;
  middleware({path:'/api/public/crisis-observatory'},{},()=>{continued=true;});
  assert.equal(continued,true);
});
