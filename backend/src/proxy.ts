import { ALLOWED_PATHS, HOSTS, cacheTtl, type Env } from './config';

const json = (status: number, body: unknown, extra: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', ...extra },
  });

/** Envelope shaped like API-Sports so the app's error handling applies. */
export const errorEnvelope = (key: string, message: string) => ({
  get: '',
  parameters: [],
  errors: { [key]: message },
  results: 0,
  response: [],
});

// Best-effort per-isolate limiter. For hard limits add a Cloudflare WAF
// rate-limiting rule in front of the worker (see README).
const hits = new Map<string, { windowStart: number; count: number }>();

export function allowRequest(ip: string, limit: number, now = Date.now()): boolean {
  const w = hits.get(ip);
  if (!w || now - w.windowStart >= 60_000) {
    hits.set(ip, { windowStart: now, count: 1 });
    if (hits.size > 5000) hits.clear();
    return true;
  }
  w.count++;
  return w.count <= limit;
}

/** Parses `/v1/{sport}/{path}`; returns null when the route is not allowed. */
export function parseRoute(pathname: string): { sport: string; path: string } | null {
  const m = /^\/v1\/([a-z0-9-]+)(\/[a-z/]+)$/.exec(pathname);
  if (!m) return null;
  const sport = m[1]!;
  const path = m[2]!.replace(/\/+$/, '');
  if (!HOSTS[sport] || !ALLOWED_PATHS[sport]?.includes(path)) return null;
  return { sport, path };
}

/** Normalised query string (sorted, only short safe values) used for upstream and cache key. */
export function normaliseQuery(params: URLSearchParams): URLSearchParams | null {
  const out = new URLSearchParams();
  const keys = [...new Set(params.keys())].sort();
  if (keys.length > 8) return null;
  for (const k of keys) {
    const v = params.get(k) ?? '';
    if (!/^[a-z_]{1,20}$/.test(k) || v.length > 80) return null;
    out.set(k, v);
  }
  return out;
}

/** Fetches from API-Sports through the edge cache. */
export async function cachedUpstream(
  env: Env,
  sport: string,
  path: string,
  query: URLSearchParams,
  ctx?: ExecutionContext,
): Promise<Response> {
  const host = HOSTS[sport]!;
  const upstreamUrl = `https://${host}${path}${query.size ? `?${query}` : ''}`;
  // Cache key on a synthetic URL so the client token never becomes part of it.
  const cacheKey = new Request(`https://cache.scorvia.internal/${sport}${path}?${query}`);
  const cache = caches.default;
  const hit = await cache.match(cacheKey);
  if (hit) {
    const h = new Response(hit.body, hit);
    h.headers.set('x-scorvia-cache', 'HIT');
    return h;
  }

  const res = await fetch(upstreamUrl, { headers: { 'x-apisports-key': env.APISPORTS_KEY } });
  const text = await res.text();
  let cacheable = res.ok;
  if (cacheable) {
    try {
      const body = JSON.parse(text) as { errors?: unknown };
      const errs = body.errors;
      if ((Array.isArray(errs) && errs.length) || (errs && typeof errs === 'object' && Object.keys(errs).length)) {
        cacheable = false; // never cache quota/auth errors
      }
    } catch {
      cacheable = false;
    }
  }
  const ttl = cacheTtl(path, query);
  const out = new Response(text, {
    status: res.status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': cacheable ? `public, max-age=${ttl}` : 'no-store',
      'x-scorvia-cache': 'MISS',
    },
  });
  if (cacheable) {
    const put = cache.put(cacheKey, out.clone());
    if (ctx) ctx.waitUntil(put);
    else await put;
  }
  return out;
}

export async function handleRequest(req: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
  const url = new URL(req.url);
  if (url.pathname === '/health') return json(200, { ok: true });
  if (req.method !== 'GET') return json(405, errorEnvelope('method', 'Only GET is supported'));

  if (env.CLIENT_TOKEN && req.headers.get('x-client-token') !== env.CLIENT_TOKEN) {
    return json(401, errorEnvelope('token', 'Invalid client token'));
  }
  const limit = Number(env.RATE_LIMIT_PER_MINUTE ?? '120') || 120;
  const ip = req.headers.get('cf-connecting-ip') ?? 'unknown';
  if (!allowRequest(ip, limit)) {
    return json(429, errorEnvelope('rateLimit', 'Too many requests'), { 'retry-after': '30' });
  }

  const route = parseRoute(url.pathname);
  if (!route) return json(404, errorEnvelope('endpoint', 'Unknown endpoint'));
  const query = normaliseQuery(url.searchParams);
  if (!query) return json(400, errorEnvelope('parameters', 'Invalid parameters'));
  if (!env.APISPORTS_KEY) return json(500, errorEnvelope('key', 'Proxy is missing APISPORTS_KEY'));

  try {
    return await cachedUpstream(env, route.sport, route.path, query, ctx);
  } catch {
    return json(502, errorEnvelope('upstream', 'Data provider unreachable'));
  }
}
