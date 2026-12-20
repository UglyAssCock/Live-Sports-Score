import { describe, expect, it } from 'vitest';
import { conditionFor, diffLive, finishedNotification, type ApiFixture } from '../src/notify';
import { normaliseQuery, parseRoute, allowRequest } from '../src/proxy';
import { cacheTtl } from '../src/config';
import { buildMessage } from '../src/fcm';

const fx = (over: Partial<{ s: string; el: number; h: number; a: number; events: ApiFixture['events'] }> = {}): ApiFixture => ({
  fixture: { id: 7, status: { short: over.s ?? '1H', elapsed: over.el ?? 2 } },
  league: { id: 39, name: 'Premier League' },
  teams: { home: { id: 1, name: 'Home' }, away: { id: 2, name: 'Away' } },
  goals: { home: over.h ?? 0, away: over.a ?? 0 },
  events: over.events ?? [],
});

describe('diffLive', () => {
  it('announces kick-off only for a fixture that just started', () => {
    const r = diffLive([fx()], {});
    expect(r.notifications.map((n) => n.type)).toEqual(['kickoff']);
    const late = diffLive([fx({ el: 40, h: 1 })], {});
    expect(late.notifications).toEqual([]);
  });

  it('emits one goal per new score and never repeats it', () => {
    const s1 = diffLive([fx()], {}).next;
    const events = [{ time: { elapsed: 10, extra: null }, team: { id: 1 }, player: { name: 'Striker' }, type: 'Goal', detail: 'Normal Goal' }];
    const r2 = diffLive([fx({ el: 10, h: 1, events })], s1);
    expect(r2.notifications).toHaveLength(1);
    expect(r2.notifications[0]!.key).toBe('7:goal:1-0');
    expect(r2.notifications[0]!.body).toContain('Striker');
    const r3 = diffLive([fx({ el: 11, h: 1, events })], r2.next);
    expect(r3.notifications).toEqual([]);
  });

  it('does not announce a goal cancelled by VAR', () => {
    const s = diffLive([fx({ el: 30, h: 1 })], {}).next;
    expect(diffLive([fx({ el: 31, h: 0 })], s).notifications).toEqual([]);
  });

  it('detects half-time and red cards once', () => {
    const s = diffLive([fx({ el: 30 })], {}).next;
    const red = [{ time: { elapsed: 44, extra: null }, team: { id: 2 }, player: { name: 'Defender' }, type: 'Card', detail: 'Red Card' }];
    const r = diffLive([fx({ s: 'HT', el: 45, events: red })], s);
    expect(r.notifications.map((n) => n.type).sort()).toEqual(['halftime', 'redCard']);
    expect(diffLive([fx({ s: 'HT', el: 45, events: red })], r.next).notifications).toEqual([]);
  });

  it('existing events are not announced on first sighting', () => {
    const red = [{ time: { elapsed: 20, extra: null }, team: { id: 2 }, player: { name: 'X' }, type: 'Card', detail: 'Red Card' }];
    const s = diffLive([fx({ el: 50, events: red })], {});
    expect(s.notifications).toEqual([]);
    expect(diffLive([fx({ el: 51, events: red })], s.next).notifications).toEqual([]);
  });

  it('reports fixtures that left the live list', () => {
    const s = diffLive([fx({ el: 88 })], {}).next;
    expect(diffLive([], s).disappeared).toEqual([7]);
  });

  it('builds a full-time notification', () => {
    const n = finishedNotification({ ...fx({ s: 'PEN', h: 1, a: 1 }), score: { penalty: { home: 4, away: 3 } } });
    expect(n?.key).toBe('7:ft');
    expect(n?.body).toBe('Home 1-1 Away (pens 4-3)');
    expect(finishedNotification(fx({ s: '2H' }))).toBeNull();
  });
});

describe('proxy helpers', () => {
  it('only allows known endpoints', () => {
    expect(parseRoute('/v1/football/fixtures')).toEqual({ sport: 'football', path: '/fixtures' });
    expect(parseRoute('/v1/football/players/topscorers')).not.toBeNull();
    expect(parseRoute('/v1/football/status')).toBeNull();
    expect(parseRoute('/v1/cricket/games')).toBeNull();
    expect(parseRoute('/v1/basketball/games')).not.toBeNull();
  });

  it('normalises and validates parameters', () => {
    expect(normaliseQuery(new URLSearchParams('b=2&a=1'))!.toString()).toBe('a=1&b=2');
    expect(normaliseQuery(new URLSearchParams('A-B=1'))).toBeNull();
  });

  it('caches live data briefly and history long', () => {
    expect(cacheTtl('/fixtures', new URLSearchParams('live=all'))).toBe(15);
    expect(cacheTtl('/fixtures', new URLSearchParams('date=2000-01-01'))).toBeGreaterThan(3600);
    expect(cacheTtl('/leagues', new URLSearchParams())).toBeGreaterThan(3600);
  });

  it('rate limits per ip', () => {
    const t = 1_000_000;
    expect(allowRequest('1.1.1.1', 2, t)).toBe(true);
    expect(allowRequest('1.1.1.1', 2, t)).toBe(true);
    expect(allowRequest('1.1.1.1', 2, t)).toBe(false);
    expect(allowRequest('1.1.1.1', 2, t + 61_000)).toBe(true);
  });

  it('builds a data-only FCM condition message', () => {
    const n = diffLive([fx()], {}).notifications[0]!;
    const m = buildMessage(n);
    expect(m.message.condition).toBe(conditionFor(['fx_7', 'team_1', 'team_2', 'league_39']));
    expect(m.message.data.type).toBe('kickoff');
    expect(m.message).not.toHaveProperty('notification');
  });
});
