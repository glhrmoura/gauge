import { randomUUID } from 'node:crypto';

function withoutCalibration(lhr) {
  const { gauge, ...rest } = lhr;
  return rest;
}

export function buildResult(lhr, requestedUrl) {
  return {
    captchaResult: 'CAPTCHA_NOT_NEEDED',
    kind: 'pagespeedonline#result',
    id: lhr.finalDisplayedUrl || requestedUrl,
    loadingExperience: null,
    originLoadingExperience: null,
    lighthouseResult: withoutCalibration(lhr),
    analysisUTCTimestamp: new Date().toISOString(),
    version: { major: 1, minor: 0 },
    gauge: { runId: randomUUID(), engine: 'local-lighthouse', calibration: lhr.gauge },
  };
}

export function buildError(code, message, reason = 'badRequest') {
  return {
    error: {
      code,
      message,
      errors: [{ message, domain: 'global', reason }],
      status: code === 400 ? 'INVALID_ARGUMENT' : code === 404 ? 'NOT_FOUND' : 'INTERNAL',
    },
  };
}

export function summarize(lhr) {
  const categories = Object.fromEntries(
    Object.values(lhr.categories).map((c) => [c.id, c.score === null ? null : Math.round(c.score * 100)]),
  );
  const metricIds = [
    'first-contentful-paint',
    'largest-contentful-paint',
    'total-blocking-time',
    'cumulative-layout-shift',
    'speed-index',
  ];
  const metrics = Object.fromEntries(
    metricIds
      .filter((id) => lhr.audits[id])
      .map((id) => [id, { value: lhr.audits[id].numericValue, display: lhr.audits[id].displayValue, score: lhr.audits[id].score }]),
  );
  return { url: lhr.finalDisplayedUrl, formFactor: lhr.configSettings.formFactor, categories, metrics };
}
