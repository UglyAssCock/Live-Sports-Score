/**
 * Live-event detection for push notifications.
 *
 * Every minute the cron fetches API-Football `/fixtures?live=all`, compares
 * each fixture with the state stored on the previous run and emits one
 * notification per new event. Every notification carries a deterministic
 * `key`; the app also drops keys it has already shown, so retries can never
 * produce duplicates.
 *
 * The `type` values match `NotifType` in lib/features/settings/app_settings.dart
 * and topics match `Topics` in lib/services/notification_service.dart.
 */

export type NotifType = 'kickoff' | 'goal' | 'halftime' | 'fulltime' | 'redCard' | 'penalty';

export interface FixtureState {
  s: string; // status short code
  h: number; // home goals
  a: number; // away goals
  e: string[]; // keys of red-card / penalty events already notified
  t: number; // last seen (epoch ms)
  // Kept so a fixture that drops off the live list can still be described.
  hn: string;
  an: string;
  hi: number;
  ai: number;
  l: number;
}

export type State = Record<string, FixtureState>;

export interface Notification {
  type: NotifType;
  key: string;
  title: string;
  body: string;
  route: string;
  group: string;
  topics: string[];
}

// Minimal view of the API-Football fixture object (only fields we read).
export interface ApiFixture {
  fixture: { id: number; status: { short: string; elapsed: number | null; extra?: number | null } };
  league: { id: number; name: string };
  teams: { home: { id: number; name: string }; away: { id: number; name: string } };
  goals: { home: number | null; away: number | null };
  score?: { penalty?: { home: number | null; away: number | null } };
  events?: Array<{
    time: { elapsed: number | null; extra: number | null };
    team: { id: number | null };
    player: { name: string | null };
    type: string;
    detail: string;
  }>;
}

const FIRST_HALF = new Set(['1H']);
const HALF_TIME = new Set(['HT']);
const FINISHED = new Set(['FT', 'AET', 'PEN']);
const IN_PLAY = new Set(['1H', 'HT', '2H', 'ET', 'BT', 'P', 'LIVE', 'INT', 'SUSP']);

export const topicsFor = (fixtureId: number, homeId: number, awayId: number, leagueId: number) => [
  `fx_${fixtureId}`,
  `team_${homeId}`,
  `team_${awayId}`,
  `league_${leagueId}`,
];

/** FCM condition (max 5 topics) so a device subscribed to several gets one copy. */
export const conditionFor = (topics: string[]) => topics.map((t) => `'${t}' in topics`).join(' || ');

const minute = (t: { elapsed: number | null; extra?: number | null }) =>
  t.elapsed == null ? '' : `${t.elapsed}${t.extra ? `+${t.extra}` : ''}'`;

function stateFrom(f: ApiFixture, prev?: FixtureState, now = Date.now()): FixtureState {
  return {
    s: f.fixture.status.short,
    h: f.goals.home ?? 0,
    a: f.goals.away ?? 0,
    e: prev?.e ?? [],
    t: now,
    hn: f.teams.home.name,
    an: f.teams.away.name,
    hi: f.teams.home.id,
    ai: f.teams.away.id,
    l: f.league.id,
  };
}

/**
 * Compares the live list with the previous state.
 * Returns the notifications to send, the new state, and the ids of fixtures
 * that were live before but are missing now (to be checked for full time).
 */
export function diffLive(
  fixtures: ApiFixture[],
  prev: State,
  now = Date.now(),
): { notifications: Notification[]; next: State; disappeared: number[] } {
  const out: Notification[] = [];
  const next: State = {};

  for (const f of fixtures) {
    const id = f.fixture.id;
    const old = prev[id];
    const cur = stateFrom(f, old, now);
    const home = f.teams.home.name;
    const away = f.teams.away.name;
    const score = `${home} ${cur.h}-${cur.a} ${away}`;
    const base = {
      route: `/match/football/${id}`,
      group: `fx_${id}`,
      topics: topicsFor(id, f.teams.home.id, f.teams.away.id, f.league.id),
    };

    if (!old) {
      // First sighting. Only announce kick-off if it really just started, so a
      // worker restart mid-match does not re-announce old events.
      if (FIRST_HALF.has(cur.s) && (f.fixture.status.elapsed ?? 0) <= 5 && cur.h === 0 && cur.a === 0) {
        out.push({ ...base, type: 'kickoff', key: `${id}:ko`, title: 'Kick-off', body: `${home} vs ${away}` });
      }
      cur.e = eventKeys(f); // remember existing events silently
      next[id] = cur;
      continue;
    }

    // Goals: one notification per new score (VAR reversals lower the score and
    // are not announced; a later re-equaliser gets a new key with the new score).
    if (cur.h + cur.a > old.h + old.a && (cur.h >= old.h && cur.a >= old.a)) {
      const scorer = latestGoal(f);
      out.push({
        ...base,
        type: 'goal',
        key: `${id}:goal:${cur.h}-${cur.a}`,
        title: `Goal! ${score}`,
        body: scorer ?? f.league.name,
      });
    }

    if (!HALF_TIME.has(old.s) && HALF_TIME.has(cur.s)) {
      out.push({ ...base, type: 'halftime', key: `${id}:ht`, title: 'Half-time', body: score });
    }

    // Red cards and penalties from the events list, when the provider includes it.
    const seen = new Set(old.e);
    for (const ev of f.events ?? []) {
      const k = eventKey(ev);
      if (!k || seen.has(k)) continue;
      seen.add(k);
      const who = ev.player.name ?? '';
      const team = ev.team.id === f.teams.home.id ? home : ev.team.id === f.teams.away.id ? away : '';
      if (ev.type === 'Card' && /red/i.test(ev.detail)) {
        out.push({
          ...base,
          type: 'redCard',
          key: `${id}:${k}`,
          title: `Red card ${minute(ev.time)}`,
          body: [who, team].filter(Boolean).join(' – '),
        });
      } else if (ev.type === 'Goal' && /missed penalty/i.test(ev.detail)) {
        out.push({
          ...base,
          type: 'penalty',
          key: `${id}:${k}`,
          title: `Penalty missed ${minute(ev.time)}`,
          body: [who, team].filter(Boolean).join(' – '),
        });
      }
    }
    cur.e = [...seen].slice(-60);
    next[id] = cur;
  }

  const disappeared: number[] = [];
  for (const [id, st] of Object.entries(prev)) {
    if (next[id]) continue;
    if (FINISHED.has(st.s)) continue; // already notified
    // Keep tracking for up to 4 hours so a missed poll does not lose the result.
    if (now - st.t < 4 * 3600_000) disappeared.push(Number(id));
  }
  return { notifications: out, next, disappeared };
}

/** Full-time notification for a fixture fetched by id after it left the live list. */
export function finishedNotification(f: ApiFixture): Notification | null {
  const s = f.fixture.status.short;
  if (!FINISHED.has(s)) return null;
  const id = f.fixture.id;
  const pen = f.score?.penalty;
  const tail = s === 'PEN' && pen?.home != null ? ` (pens ${pen.home}-${pen.away})` : s === 'AET' ? ' (a.e.t.)' : '';
  return {
    type: 'fulltime',
    key: `${id}:ft`,
    title: 'Full-time',
    body: `${f.teams.home.name} ${f.goals.home ?? 0}-${f.goals.away ?? 0} ${f.teams.away.name}${tail}`,
    route: `/match/football/${id}`,
    group: `fx_${id}`,
    topics: topicsFor(id, f.teams.home.id, f.teams.away.id, f.league.id),
  };
}

export const isStillPlaying = (short: string) => IN_PLAY.has(short);

function eventKey(ev: NonNullable<ApiFixture['events']>[number]): string | null {
  const relevant = (ev.type === 'Card' && /red/i.test(ev.detail)) || (ev.type === 'Goal' && /penalty/i.test(ev.detail));
  if (!relevant) return null;
  const name = (ev.player.name ?? '').toLowerCase().replace(/[^a-z0-9]/g, '');
  return `${ev.type[0]}${ev.detail.length}:${ev.time.elapsed ?? 0}:${ev.time.extra ?? 0}:${ev.team.id ?? 0}:${name}`;
}

const eventKeys = (f: ApiFixture) => (f.events ?? []).map(eventKey).filter((k): k is string => k != null);

function latestGoal(f: ApiFixture): string | null {
  const goals = (f.events ?? []).filter((e) => e.type === 'Goal' && !/missed/i.test(e.detail));
  const last = goals[goals.length - 1];
  if (!last?.player.name) return null;
  const pen = /penalty/i.test(last.detail) ? ' (pen)' : /own/i.test(last.detail) ? ' (OG)' : '';
  return `${last.player.name}${pen} ${minute(last.time)}`.trim();
}
