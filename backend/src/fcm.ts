/**
 * Firebase Cloud Messaging HTTP v1 sender.
 * Uses a service-account JSON (secret FCM_SERVICE_ACCOUNT) to mint an OAuth2
 * access token (RS256 JWT bearer grant) with WebCrypto.
 */
import { conditionFor, type Notification } from './notify';

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
}

let cached: { token: string; exp: number; email: string } | null = null;

const b64url = (data: ArrayBuffer | Uint8Array | string) => {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : new Uint8Array(data);
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

function pemToDer(pem: string): ArrayBuffer {
  const body = pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  const raw = atob(body);
  const buf = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) buf[i] = raw.charCodeAt(i);
  return buf.buffer;
}

export function parseServiceAccount(json: string): ServiceAccount {
  const sa = JSON.parse(json) as ServiceAccount;
  if (!sa.project_id || !sa.client_email || !sa.private_key) throw new Error('Invalid FCM_SERVICE_ACCOUNT');
  return sa;
}

async function accessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.email === sa.client_email && cached.exp - 60 > now) return cached.token;
  const tokenUri = sa.token_uri ?? 'https://oauth2.googleapis.com/token';
  const header = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = b64url(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: tokenUri,
      iat: now,
      exp: now + 3600,
    }),
  );
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToDer(sa.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${header}.${claims}`));
  const res = await fetch(tokenUri, {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${header}.${claims}.${b64url(sig)}`,
    }),
  });
  if (!res.ok) throw new Error(`OAuth token request failed: ${res.status}`);
  const body = (await res.json()) as { access_token: string; expires_in: number };
  cached = { token: body.access_token, exp: now + body.expires_in, email: sa.client_email };
  return body.access_token;
}

/** Builds the FCM v1 message: data-only so the app filters and de-duplicates it. */
export function buildMessage(n: Notification) {
  return {
    message: {
      condition: conditionFor(n.topics),
      data: { type: n.type, key: n.key, title: n.title, body: n.body, route: n.route, group: n.group },
      android: {
        priority: n.type === 'goal' || n.type === 'redCard' || n.type === 'penalty' ? 'high' : 'normal',
        // Drop the message rather than deliver a stale goal hours later.
        ttl: n.type === 'fulltime' ? '3600s' : '600s',
        collapse_key: n.key,
      },
    },
  };
}

export async function sendAll(serviceAccountJson: string, list: Notification[]): Promise<number> {
  if (!list.length) return 0;
  const sa = parseServiceAccount(serviceAccountJson);
  const token = await accessToken(sa);
  const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
  let sent = 0;
  for (const n of list) {
    const res = await fetch(url, {
      method: 'POST',
      headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
      body: JSON.stringify(buildMessage(n)),
    });
    if (res.ok) sent++;
    else console.warn('FCM send failed', res.status, await res.text());
  }
  return sent;
}
