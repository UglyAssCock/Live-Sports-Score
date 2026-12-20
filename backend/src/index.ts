import type { Env } from './config';
import { sendAll } from './fcm';
import { diffLive, finishedNotification, isStillPlaying, type ApiFixture, type Notification, type State } from './notify';
import { cachedUpstream, handleRequest } from './proxy';

const STATE_KEY = 'live-state-v1';
const SENT_KEY = 'sent-keys-v1';

async function fetchFixtures(env: Env, params: Record<string, string>): Promise<ApiFixture[]> {
  const res = await cachedUpstream(env, 'football', '/fixtures', new URLSearchParams(params));
  if (!res.ok) throw new Error(`fixtures ${res.status}`);
  const body = (await res.json()) as { errors?: unknown; response?: ApiFixture[] };
  const errs = body.errors;
  if (errs && typeof errs === 'object' && Object.keys(errs).length) {
    throw new Error(`provider error: ${JSON.stringify(errs)}`);
  }
  return body.response ?? [];
}

export async function runNotifier(env: Env): Promise<void> {
  if (env.NOTIFY_ENABLED !== 'true' || !env.FCM_SERVICE_ACCOUNT || !env.APISPORTS_KEY) return;

  const tracked = new Set(
    (env.TRACKED_LEAGUES ?? '')
      .split(',')
      .map((s) => Number(s.trim()))
      .filter((n) => n > 0),
  );
  const live = (await fetchFixtures(env, { live: 'all' })).filter((f) => !tracked.size || tracked.has(f.league.id));

  const prev = ((await env.STATE.get<State>(STATE_KEY, 'json')) ?? {}) as State;
  const { notifications, next, disappeared } = diffLive(live, prev);

  // Fixtures that left the live list: fetch them by id to confirm full time.
  for (const id of disappeared.slice(0, 5)) {
    const [f] = await fetchFixtures(env, { id: String(id) });
    if (!f) continue;
    const ft = finishedNotification(f);
    if (ft) {
      notifications.push(ft);
      next[id] = { ...prev[id]!, s: f.fixture.status.short, t: Date.now() };
    } else if (isStillPlaying(f.fixture.status.short) || f.fixture.status.short === 'NS') {
      next[id] = prev[id]!; // temporarily missing from the live list
    }
  }
  // Carry forward fixtures we could not check this run (limit of 5 per run).
  for (const id of disappeared.slice(5)) next[id] = prev[id]!;
  // Finished fixtures are kept a few hours so a late reappearance is not re-announced.
  for (const [id, st] of Object.entries(prev)) {
    if (!next[id] && Date.now() - st.t < 4 * 3600_000 && ['FT', 'AET', 'PEN'].includes(st.s)) next[id] = st;
  }

  // Server-side de-duplication across runs (the app de-duplicates again by key).
  const sentBefore = new Set((await env.STATE.get<string[]>(SENT_KEY, 'json')) ?? []);
  const fresh: Notification[] = notifications.filter((n) => !sentBefore.has(n.key));
  await sendAll(env.FCM_SERVICE_ACCOUNT, fresh);

  // Write only when something changed: KV free tier allows 1,000 writes/day.
  const changed = JSON.stringify(next) !== JSON.stringify(prev);
  const stripT = (s: State) => JSON.stringify(Object.entries(s).map(([k, v]) => [k, v.s, v.h, v.a, v.e.length]));
  if (changed && (stripT(next) !== stripT(prev) || fresh.length)) {
    await env.STATE.put(STATE_KEY, JSON.stringify(next));
  }
  if (fresh.length) {
    const keys = [...sentBefore, ...fresh.map((n) => n.key)].slice(-500);
    await env.STATE.put(SENT_KEY, JSON.stringify(keys), { expirationTtl: 86400 });
  }
}

export default {
  fetch: (req: Request, env: Env, ctx: ExecutionContext) => handleRequest(req, env, ctx),
  scheduled: (_event: ScheduledController, env: Env, ctx: ExecutionContext) => {
    ctx.waitUntil(
      runNotifier(env).catch((e) => {
        console.error('notifier failed', e);
      }),
    );
  },
} satisfies ExportedHandler<Env>;
