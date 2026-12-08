import * as chromeLauncher from 'chrome-launcher';
import puppeteer from 'puppeteer-core';
import lighthouse from 'lighthouse';
import lighthouseDesktopConfig from 'lighthouse/core/config/desktop-config.js';
import mobileConfig from 'lighthouse/core/config/lr-mobile-config.js';
import desktopConfig from 'lighthouse/core/config/lr-desktop-config.js';
import { throttling as presets } from 'lighthouse/core/config/constants.js';
import { navigationGather } from 'lighthouse/core/gather/navigation-runner.js';
import { Runner } from 'lighthouse/core/runner.js';
import { NetworkAnalysis } from 'lighthouse/core/computed/network-analysis.js';
import { pageFunctions } from 'lighthouse/core/lib/page-functions.js';

export const STRATEGIES = ['mobile', 'desktop'];
export const PROFILES = ['pagespeed', 'lighthouse'];
export const CATEGORIES = ['performance', 'accessibility', 'best-practices', 'seo', 'agentic-browsing'];

export const PSI_BENCHMARK_INDEX = 520;
export const PSI_SKIPPED_AUDITS = ['modern-http-insight', 'bf-cache'];
const PSI_THROTTLING = {
  mobile: { ...presets.mobileSlow4G, cpuSlowdownMultiplier: 1.2 },
  desktop: { ...presets.desktopDense4G },
};
const PSI_SERVER_RESPONSE_MS = 1;
const LOCAL_ORIGIN = /^https?:\/\/(localhost|127\.0\.0\.1|\[::1\]|[^/]+\.localhost|[^/]+\.test)(:\d+)?$/;

export function normalizeCategory(value) {
  return String(value).trim().toLowerCase().replace(/_/g, '-');
}

export function normalizeProfile(value) {
  const profile = String(value || 'pagespeed').trim().toLowerCase();
  return PROFILES.includes(profile) ? profile : null;
}

export function normalizeStrategy(value) {
  const strategy = String(value || 'mobile').trim().toLowerCase();
  return STRATEGIES.includes(strategy) ? strategy : null;
}

let queue = Promise.resolve();

export function runAudit(options) {
  const job = queue.then(() => {
    if (options.signal?.aborted) throw stopped();
    return execute(options);
  });
  queue = job.catch(() => {});
  return job;
}

function median(values) {
  const sorted = [...values].sort((a, b) => a - b);
  const middle = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
}

async function measureBenchmark(port) {
  const browser = await puppeteer.connect({ browserURL: `http://127.0.0.1:${port}`, defaultViewport: null });
  try {
    const page = await browser.newPage();
    const values = [];
    for (let i = 0; i < 3; i++) values.push(await page.evaluate(pageFunctions.computeBenchmarkIndex));
    await page.close();
    return median(values.filter((n) => n > 0));
  } catch {
    return null;
  } finally {
    await browser.disconnect();
  }
}

export function hardwareSlowdown(benchmarkIndex) {
  if (!benchmarkIndex) return 1;
  return Math.max(1, Math.round((benchmarkIndex / PSI_BENCHMARK_INDEX) * 100) / 100);
}

function baseConfig(strategy, categories) {
  const base = strategy === 'desktop' ? desktopConfig : mobileConfig;
  return {
    ...base,
    settings: {
      ...base.settings,
      skipAudits: PSI_SKIPPED_AUDITS,
      onlyCategories: categories.length ? categories : undefined,
    },
  };
}

async function psiLanternData(devtoolsLog) {
  const analysis = await NetworkAnalysis.request(devtoolsLog, { computedCache: new Map() });
  const data = { additionalRttByOrigin: {}, serverResponseTimeByOrigin: {} };
  const origins = new Set([...analysis.additionalRttByOrigin.keys(), ...analysis.serverResponseTimeByOrigin.keys()]);
  for (const origin of origins) {
    if (!origin.startsWith('http')) continue;
    const observed = analysis.serverResponseTimeByOrigin.get(origin);
    data.additionalRttByOrigin[origin] = 0;
    data.serverResponseTimeByOrigin[origin] = LOCAL_ORIGIN.test(origin) && observed !== undefined ? observed : PSI_SERVER_RESPONSE_MS;
  }
  return data;
}

function chromeFlagsFor(locale, insecure) {
  const flags = ['--headless=new', '--no-first-run', '--disable-gpu', '--no-default-browser-check', `--lang=${locale}`, `--accept-lang=${locale},${locale.split('-')[0]}`];
  if (insecure) flags.push('--ignore-certificate-errors');
  return flags;
}

function stopped() {
  const error = new Error('Stopped');
  error.code = 'STOPPED';
  return error;
}

async function killChrome(chrome) {
  try {
    await chrome.kill();
  } catch {}
}

function watchAbort(signal, chrome) {
  if (!signal) return () => {};
  const kill = () => killChrome(chrome);
  signal.addEventListener('abort', kill, { once: true });
  return () => signal.removeEventListener('abort', kill);
}

function execute(options) {
  return options.profile === 'lighthouse' ? executeLighthouse(options) : executePageSpeed(options);
}

async function executeLighthouse({ url, strategy = 'mobile', categories = [], locale = 'en-US', throttling = 'simulate', insecure = false, cpuSlowdown, signal }) {
  const chrome = await chromeLauncher.launch({ chromeFlags: chromeFlagsFor(locale, insecure) });
  const unwatch = watchAbort(signal, chrome);
  try {
    const flags = {
      port: chrome.port,
      output: 'json',
      logLevel: 'error',
      locale,
      throttlingMethod: throttling,
      onlyCategories: categories.length ? categories : undefined,
      ...(cpuSlowdown ? { throttling: { cpuSlowdownMultiplier: cpuSlowdown } } : {}),
    };
    const result = await lighthouse(url, flags, strategy === 'desktop' ? lighthouseDesktopConfig : undefined).catch((error) => {
      throw signal?.aborted ? stopped() : error;
    });
    if (signal?.aborted) throw stopped();
    if (!result?.lhr) throw new Error('Lighthouse returned no result');
    result.lhr.gauge = { profile: 'lighthouse' };
    return result.lhr;
  } finally {
    unwatch();
    await killChrome(chrome);
  }
}

async function executePageSpeed({ url, strategy = 'mobile', categories = [], locale = 'en-US', throttling = 'simulate', insecure = false, cpuSlowdown, signal }) {
  const chromeFlags = chromeFlagsFor(locale, insecure);
  const target = PSI_THROTTLING[strategy];
  const config = baseConfig(strategy, categories);

  const chrome = await chromeLauncher.launch({ chromeFlags });
  const unwatch = watchAbort(signal, chrome);
  let gathered;
  let benchmark;
  let hardware;
  try {
    benchmark = await measureBenchmark(chrome.port);
    hardware = cpuSlowdown ?? hardwareSlowdown(benchmark);
    const gatherThrottling =
      throttling === 'devtools'
        ? { ...target, cpuSlowdownMultiplier: Math.round(hardware * target.cpuSlowdownMultiplier * 100) / 100 }
        : { ...target, requestLatencyMs: 0, downloadThroughputKbps: 0, uploadThroughputKbps: 0, cpuSlowdownMultiplier: hardware };
    config.settings = { ...config.settings, throttlingMethod: 'devtools', throttling: gatherThrottling };
    gathered = await navigationGather(undefined, url, {
      config,
      flags: { port: chrome.port, output: 'json', logLevel: 'error', locale },
    });
  } catch (error) {
    throw signal?.aborted ? stopped() : error;
  } finally {
    unwatch();
    await killChrome(chrome);
  }
  if (signal?.aborted) throw stopped();

  const { artifacts, runnerOptions } = gathered;
  if (throttling !== 'devtools') {
    const settings = {
      ...runnerOptions.resolvedConfig.settings,
      throttlingMethod: 'simulate',
      throttling: { ...target },
      precomputedLanternData: artifacts.DevtoolsLog ? await psiLanternData(artifacts.DevtoolsLog) : undefined,
    };
    runnerOptions.resolvedConfig.settings = settings;
    artifacts.settings = settings;
    runnerOptions.computedCache = new Map();
  }

  const result = await Runner.audit(artifacts, runnerOptions);
  if (!result?.lhr) throw new Error('Lighthouse returned no result');
  const lhr = result.lhr;
  delete lhr.configSettings.precomputedLanternData;
  lhr.environment.benchmarkIndex = Math.round((artifacts.BenchmarkIndex / hardware) * 2) / 2;
  lhr.gauge = {
    profile: 'pagespeed',
    localBenchmarkIndex: benchmark,
    psiBenchmarkIndex: PSI_BENCHMARK_INDEX,
    hardwareSlowdown: hardware,
    gatherThrottling: config.settings.throttling,
  };
  return lhr;
}
