#!/usr/bin/env node
import { writeFile } from 'node:fs/promises';
import { parseArgs } from 'node:util';
import { runAudit, normalizeCategory, CATEGORIES } from './engine.mjs';
import { buildResult, summarize } from './psi.mjs';

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    strategy: { type: 'string', default: 'both' },
    category: { type: 'string', multiple: true },
    json: { type: 'string' },
    min: { type: 'string' },
  },
});

const url = positionals[0];
if (!url) {
  console.error('usage: gauge <url> [--strategy mobile|desktop|both] [--category performance ...] [--json out.json] [--min 90]');
  process.exit(2);
}

const strategies = values.strategy === 'both' ? ['mobile', 'desktop'] : [values.strategy];
const categories = (values.category || CATEGORIES).map(normalizeCategory);
const min = values.min ? Number(values.min) : null;
const results = {};
let failed = false;

for (const strategy of strategies) {
  const lhr = await runAudit({ url, strategy, categories });
  results[strategy] = buildResult(lhr, url);
  const summary = summarize(lhr);
  console.log(`\n${strategy.toUpperCase()}  ${summary.url}`);
  for (const [id, score] of Object.entries(summary.categories)) {
    const flag = min !== null && score !== null && score < min ? '  <' : '';
    if (flag) failed = true;
    console.log(`  ${id.padEnd(18)} ${String(score ?? '-').padStart(3)}${flag}`);
  }
  for (const [id, metric] of Object.entries(summary.metrics)) {
    console.log(`  ${id.padEnd(26)} ${metric.display}`);
  }
}

if (values.json) await writeFile(values.json, JSON.stringify(results, null, 2));
process.exit(failed ? 1 : 0);
