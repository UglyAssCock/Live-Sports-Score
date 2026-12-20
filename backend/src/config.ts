export interface Env {
  STATE: KVNamespace;
  APISPORTS_KEY: string;
  CLIENT_TOKEN?: string;
  FCM_SERVICE_ACCOUNT?: string;
  NOTIFY_ENABLED?: string;
  TRACKED_LEAGUES?: string;
  RATE_LIMIT_PER_MINUTE?: string;
}

/** App sport segment -> official API-Sports host. */
export const HOSTS: Record<string, string> = {
  football: 'v3.football.api-sports.io',
  basketball: 'v1.basketball.api-sports.io',
  hockey: 'v1.hockey.api-sports.io',
  baseball: 'v1.baseball.api-sports.io',
  'american-football': 'v1.american-football.api-sports.io',
  rugby: 'v1.rugby.api-sports.io',
  volleyball: 'v1.volleyball.api-sports.io',
  handball: 'v1.handball.api-sports.io',
  'formula-1': 'v1.formula-1.api-sports.io',
  mma: 'v1.mma.api-sports.io',
};

/** Only the endpoints the app actually uses are forwarded. */
export const ALLOWED_PATHS: Record<string, readonly string[]> = {
  football: [
    '/fixtures',
    '/fixtures/headtohead',
    '/predictions',
    '/leagues',
    '/standings',
    '/players/topscorers',
    '/players/topassists',
    '/teams',
    '/teams/statistics',
    '/players/squads',
    '/coachs',
    '/players/seasons',
    '/players',
    '/players/teams',
    '/players/profiles',
    '/countries',
  ],
  basketball: ['/games', '/leagues', '/standings', '/teams'],
  hockey: ['/games', '/leagues', '/standings', '/teams'],
  baseball: ['/games', '/leagues', '/standings', '/teams'],
  'american-football': ['/games', '/leagues', '/standings', '/teams'],
  rugby: ['/games', '/leagues', '/standings', '/teams'],
  volleyball: ['/games', '/leagues', '/standings', '/teams'],
  handball: ['/games', '/leagues', '/standings', '/teams'],
  'formula-1': ['/races'],
  mma: ['/fights'],
};

const MIN = 60;
const HOUR = 3600;

/**
 * Edge cache lifetime (seconds) for a request. Live data is cached briefly so
 * many app users share one upstream call; reference data much longer.
 */
export function cacheTtl(path: string, params: URLSearchParams): number {
  const today = new Date().toISOString().slice(0, 10);
  switch (path) {
    case '/fixtures':
    case '/games':
    case '/races':
    case '/fights': {
      if (params.has('live')) return 15;
      if (params.has('id') || params.has('ids')) return 15;
      const date = params.get('date');
      if (date && date < today) return 6 * HOUR;
      if (date && date > today) return 10 * MIN;
      return 30;
    }
    case '/fixtures/headtohead':
      return 6 * HOUR;
    case '/standings':
      return 15 * MIN;
    case '/predictions':
      return 3 * HOUR;
    case '/players/topscorers':
    case '/players/topassists':
    case '/teams/statistics':
      return HOUR;
    case '/players':
    case '/players/squads':
    case '/coachs':
      return 6 * HOUR;
    default:
      return 12 * HOUR;
  }
}
