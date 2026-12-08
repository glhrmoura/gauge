import http from 'node:http';
import { runAudit, normalizeCategory, normalizeProfile, normalizeStrategy, CATEGORIES } from './engine.mjs';
import { buildResult, buildError, summarize } from './psi.mjs';

const HOST = '127.0.0.1';
const PORT = Number(process.env.PORT || 9417);
const GOOGLE_ENDPOINT = 'https://pagespeedonline.googleapis.com/pagespeedonline/v5/runPagespeed';

function send(res, status, body) {
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'access-control-allow-origin': '*',
  });
  res.end(JSON.stringify(body));
}

function parseRequest(searchParams) {
  const url = searchParams.get('url');
  if (!url) return { error: buildError(400, 'Missing required parameter: url') };
  let parsed;
  try {
    parsed = new URL(url);
  } catch {
    return { error: buildError(400, `Invalid value for url: ${url}`) };
  }
  if (!['http:', 'https:'].includes(parsed.protocol)) {
    return { error: buildError(400, 'Only http and https URLs are supported') };
  }
  const strategy = normalizeStrategy(searchParams.get('strategy'));
  if (!strategy) return { error: buildError(400, 'strategy must be MOBILE or DESKTOP') };
  const requested = searchParams.getAll('category').map(normalizeCategory);
  const categories = requested.length ? requested : ['performance'];
  const unknown = categories.find((c) => !CATEGORIES.includes(c));
  if (unknown) return { error: buildError(400, `Unknown category: ${unknown}`) };
  const profile = normalizeProfile(searchParams.get('profile'));
  if (!profile) return { error: buildError(400, 'profile must be pagespeed or lighthouse') };
  return { url: parsed.toString(), strategy, categories, profile, locale: searchParams.get('locale') || 'en-US' };
}

async function runGoogle(searchParams, res) {
  const target = new URL(GOOGLE_ENDPOINT);
  for (const [key, value] of searchParams) if (key !== 'source') target.searchParams.append(key, value);
  if (process.env.PSI_API_KEY && !target.searchParams.has('key')) target.searchParams.set('key', process.env.PSI_API_KEY);
  const upstream = await fetch(target, { method: 'GET' });
  res.writeHead(upstream.status, { 'content-type': 'application/json; charset=utf-8', 'access-control-allow-origin': '*' });
  res.end(await upstream.text());
}

async function handle(req, res) {
  const { pathname, searchParams } = new URL(req.url, `http://${HOST}:${PORT}`);
  if (req.method === 'OPTIONS') return send(res, 204, {});
  if (req.method !== 'GET') return send(res, 405, buildError(405, 'Only GET is supported'));
  if (pathname === '/health') return send(res, 200, { ok: true });
  if (pathname !== '/pagespeedonline/v5/runPagespeed' && pathname !== '/runPagespeed') {
    return send(res, 404, buildError(404, `Not found: ${pathname}`, 'notFound'));
  }
  if (searchParams.get('source') === 'google') return runGoogle(searchParams, res);
  const request = parseRequest(searchParams);
  if (request.error) return send(res, 400, request.error);
  const started = Date.now();
  console.log(`[gauge] ${request.profile} ${request.strategy} ${request.url} ${request.categories.join(',')}`);
  const controller = new AbortController();
  res.on('close', () => {
    if (!res.writableEnded) controller.abort();
  });
  try {
    const lhr = await runAudit({ ...request, signal: controller.signal });
    if (lhr.runtimeError) {
      return send(res, 500, buildError(500, `Lighthouse returned error: ${lhr.runtimeError.code}. ${lhr.runtimeError.message}`, 'lighthouseError'));
    }
    const body = buildResult(lhr, request.url);
    console.log(`[gauge] done in ${((Date.now() - started) / 1000).toFixed(1)}s`, JSON.stringify(summarize(lhr).categories));
    return send(res, 200, searchParams.get('summary') === '1' ? summarize(lhr) : body);
  } catch (error) {
    if (error.code === 'STOPPED') {
      console.log(`[gauge] stopped after ${((Date.now() - started) / 1000).toFixed(1)}s`);
      return;
    }
    console.error('[gauge] failed', error);
    return send(res, 500, buildError(500, `Lighthouse returned error: ${error.message}`, 'lighthouseError'));
  }
}

http
  .createServer((req, res) => {
    handle(req, res).catch((error) => send(res, 500, buildError(500, error.message)));
  })
  .listen(PORT, HOST, () => {
    console.log(`[gauge] listening on http://${HOST}:${PORT}/pagespeedonline/v5/runPagespeed`);
  });
