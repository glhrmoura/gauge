#!/usr/bin/env node
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { randomUUID } from 'node:crypto';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { z } from 'zod';
import { runAudit, CATEGORIES, PROFILES } from './engine.mjs';
import { buildResult, summarize } from './psi.mjs';

const REPORTS = process.env.GAUGE_REPORTS || join(homedir(), 'Library', 'Caches', 'Gauge', 'reports');
const ISSUE_LIMIT = 12;

function failingAudits(lhr, category) {
  return category.auditRefs
    .filter((ref) => ref.group !== 'metrics' && ref.group !== 'hidden')
    .map((ref) => lhr.audits[ref.id])
    .filter((audit) => {
      if (!audit || audit.score === null) return false;
      const mode = audit.scoreDisplayMode || 'binary';
      return audit.score < 0.9 && !['informative', 'notApplicable', 'manual'].includes(mode);
    })
    .sort((a, b) => a.score - b.score)
    .map((audit) => ({ id: audit.id, title: audit.title, score: audit.score, value: audit.displayValue || null }));
}

function digest(lhr, reportPath) {
  const summary = summarize(lhr);
  const issues = {};
  for (const category of Object.values(lhr.categories)) {
    const list = failingAudits(lhr, category);
    if (list.length) issues[category.id] = list.slice(0, ISSUE_LIMIT);
  }
  const observed = lhr.audits.metrics?.details?.items?.[0];
  const breakdown = lhr.audits['lcp-breakdown-insight']?.details?.items ?? [];
  const lcpNode = breakdown.find((item) => item.type === 'node');
  const lcpPhases = breakdown.find((item) => item.type === 'table')?.items ?? [];
  const lcp = lcpNode
    ? {
        selector: lcpNode.selector,
        label: lcpNode.nodeLabel?.slice(0, 100),
        phases: Object.fromEntries(lcpPhases.map((phase) => [phase.subpart, Math.round(phase.duration)])),
      }
    : undefined;
  return {
    url: summary.url,
    profile: lhr.gauge?.profile,
    strategy: summary.formFactor,
    throttling: lhr.configSettings.throttlingMethod,
    calibration: lhr.gauge,
    lighthouseVersion: lhr.lighthouseVersion,
    scores: summary.categories,
    metrics: Object.fromEntries(Object.entries(summary.metrics).map(([id, m]) => [id, { value: m.display, score: m.score }])),
    observed: observed
      ? { fcpMs: Math.round(observed.observedFirstContentfulPaint), lcpMs: Math.round(observed.observedLargestContentfulPaint) }
      : undefined,
    lcpElement: lcp,
    issues,
    runWarnings: lhr.runWarnings?.length ? lhr.runWarnings : undefined,
    reportPath,
  };
}

function text(value) {
  return { content: [{ type: 'text', text: typeof value === 'string' ? value : JSON.stringify(value, null, 2) }] };
}

function failure(message) {
  return { ...text(message), isError: true };
}

const server = new McpServer({ name: 'gauge', version: '1.0.0' });

server.registerTool(
  'run_pagespeed',
  {
    title: 'Run PageSpeed locally',
    description:
      'Runs Lighthouse 13.6.0 in headless Chrome on this Mac with the PageSpeed Insights (Lightrider) settings: mobile is a Moto G Power on simulated slow 4G with 1.2x CPU, desktop is dense 4G. The page is loaded with this Mac\'s CPU slowed down to the median PageSpeed Insights server (benchmark index ~520) and with datacenter-like network latency, so scores track what pagespeed.web.dev gives, which itself varies a few points between runs. With profile "lighthouse" it runs stock Lighthouse instead (default mobile config with 4x CPU, or the desktop preset), like Chrome DevTools. Works for localhost, staging and public URLs. Returns 0-100 scores per category, Core Web Vitals and the failing audits, plus the path of the full PageSpeed v5 JSON report. A run takes about 10-40 s per strategy and profile.',
    inputSchema: {
      url: z.string().describe('Page to test, e.g. http://localhost:3000/ or https://example.com'),
      strategy: z.enum(['mobile', 'desktop', 'both']).default('both').describe('Device to emulate'),
      profile: z
        .enum([...PROFILES, 'both'])
        .default('pagespeed')
        .describe('pagespeed reproduces pagespeed.web.dev (calibrated to its servers); lighthouse is stock Lighthouse with its default settings, like the Lighthouse panel in Chrome DevTools or the lighthouse CLI on this Mac; both runs each'),
      categories: z
        .array(z.enum(CATEGORIES))
        .optional()
        .describe('Categories to score; defaults to all: performance, accessibility, best-practices, seo, agentic-browsing'),
      throttling: z
        .enum(['simulate', 'devtools'])
        .default('simulate')
        .describe('simulate is what PageSpeed Insights uses; devtools applies real throttling, useful as a second opinion'),
      ignoreCertificateErrors: z
        .boolean()
        .default(false)
        .describe('Accept self-signed TLS, e.g. a local HTTP/2 proxy on https://localhost'),
      cpuSlowdown: z
        .number()
        .min(1)
        .max(20)
        .optional()
        .describe('Override the real CPU slowdown applied while loading the page; by default it is calibrated so this Mac matches PageSpeed Insights hardware (about 6x on Apple Silicon)'),
    },
    annotations: { readOnlyHint: true, openWorldHint: true },
  },
  async ({ url, strategy, profile, categories, throttling, ignoreCertificateErrors, cpuSlowdown }) => {
    let parsed;
    try {
      parsed = new URL(url.includes('://') ? url : `http://${url}`);
    } catch {
      return failure(`Invalid URL: ${url}`);
    }
    if (!['http:', 'https:'].includes(parsed.protocol)) return failure('Only http and https URLs are supported');
    const target = parsed.toString();
    const strategies = strategy === 'both' ? ['mobile', 'desktop'] : [strategy];
    const profiles = profile === 'both' ? PROFILES : [profile];
    const runId = randomUUID().slice(0, 8);
    await mkdir(REPORTS, { recursive: true });
    const results = [];
    for (const mode of profiles) for (const item of strategies) {
      try {
        const lhr = await runAudit({
          url: target,
          strategy: item,
          profile: mode,
          categories: categories?.length ? categories : CATEGORIES,
          throttling,
          insecure: ignoreCertificateErrors,
          cpuSlowdown,
        });
        if (lhr.runtimeError) {
          results.push({ profile: mode, strategy: item, error: `${lhr.runtimeError.code}: ${lhr.runtimeError.message}` });
          continue;
        }
        const reportPath = join(REPORTS, `${runId}-${mode}-${item}.json`);
        await writeFile(reportPath, JSON.stringify(buildResult(lhr, target)));
        results.push(digest(lhr, reportPath));
      } catch (error) {
        results.push({ profile: mode, strategy: item, error: error.message });
      }
    }
    const allFailed = results.every((r) => r.error);
    return allFailed ? failure(JSON.stringify(results, null, 2)) : text(results);
  },
);

server.registerTool(
  'get_audit',
  {
    title: 'Read one Lighthouse audit',
    description:
      'Returns the full detail of one audit from a report saved by run_pagespeed: its description, score, savings and the offending items (resources, elements, scripts). Use it to see exactly what to fix.',
    inputSchema: {
      reportPath: z.string().describe('reportPath returned by run_pagespeed'),
      auditId: z.string().describe('Audit id, e.g. render-blocking-insight, unused-javascript, color-contrast'),
      maxItems: z.number().int().min(1).max(100).default(20).describe('Most detail rows to return'),
    },
    annotations: { readOnlyHint: true },
  },
  async ({ reportPath, auditId, maxItems }) => {
    let report;
    try {
      report = JSON.parse(await readFile(reportPath, 'utf8'));
    } catch (error) {
      return failure(`Cannot read report: ${error.message}`);
    }
    const audit = report.lighthouseResult?.audits?.[auditId];
    if (!audit) {
      const ids = Object.keys(report.lighthouseResult?.audits || {});
      return failure(`No audit "${auditId}". Known ids include: ${ids.slice(0, 60).join(', ')}`);
    }
    const details = audit.details ? { ...audit.details } : undefined;
    if (details?.type === 'screenshot' || details?.type === 'filmstrip') {
      delete details.data;
      delete details.items;
    }
    if (Array.isArray(details?.items) && details.items.length > maxItems) {
      details.totalItems = details.items.length;
      details.items = details.items.slice(0, maxItems);
    }
    let body = JSON.stringify(
      {
        id: audit.id,
        title: audit.title,
        description: audit.description,
        score: audit.score,
        scoreDisplayMode: audit.scoreDisplayMode,
        displayValue: audit.displayValue,
        numericValue: audit.numericValue,
        metricSavings: audit.metricSavings,
        details,
      },
      null,
      2,
    );
    if (body.length > 40000) body = `${body.slice(0, 40000)}\n… truncated`;
    return text(body);
  },
);

await server.connect(new StdioServerTransport());
