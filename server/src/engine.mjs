import lighthouse from 'lighthouse';
import desktopConfig from 'lighthouse/core/config/desktop-config.js';
import * as chromeLauncher from 'chrome-launcher';

export const STRATEGIES = ['mobile', 'desktop'];
export const CATEGORIES = ['performance', 'accessibility', 'best-practices', 'seo', 'agentic-browsing'];

export function normalizeCategory(value) {
  return String(value).trim().toLowerCase().replace(/_/g, '-');
}

export function normalizeStrategy(value) {
  const strategy = String(value || 'mobile').trim().toLowerCase();
  return STRATEGIES.includes(strategy) ? strategy : null;
}

let queue = Promise.resolve();

export function runAudit(options) {
  const job = queue.then(() => execute(options));
  queue = job.catch(() => {});
  return job;
}

async function execute({ url, strategy = 'mobile', categories = [], locale = 'en-US', throttling = 'simulate', insecure = false, cpuSlowdown }) {
  const chromeFlags = ['--headless=new', '--no-first-run', '--disable-gpu', '--no-default-browser-check'];
  if (insecure) chromeFlags.push('--ignore-certificate-errors');
  const chrome = await chromeLauncher.launch({ chromeFlags });
  try {
    const flags = {
      port: chrome.port,
      output: 'json',
      logLevel: 'error',
      locale,
      throttlingMethod: throttling,
      ...(cpuSlowdown ? { throttling: { cpuSlowdownMultiplier: cpuSlowdown } } : {}),
      onlyCategories: categories.length ? categories : undefined,
    };
    const config = strategy === 'desktop' ? desktopConfig : undefined;
    const result = await lighthouse(url, flags, config);
    if (!result?.lhr) throw new Error('Lighthouse returned no result');
    return result.lhr;
  } finally {
    await chrome.kill();
  }
}
