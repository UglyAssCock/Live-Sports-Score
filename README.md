# Scorvia – live scores, fixtures & stats

Scorvia is an Android live-score app built with Flutter. Football comes first, and ten other sports are supported. It shows real data only, and the provider key never leaves the server.

| | |
|---|---|
| App id / package | `com.scorvia.app` |
| Play Store URL | `https://play.google.com/store/apps/details?id=com.scorvia.app` (built at runtime from the installed package name, see `lib/services/app_info.dart`) |
| Stack | Flutter 3.50 · Riverpod 3 · GoRouter · Dio · Drift (SQLite) · Firebase Messaging · Google Mobile Ads |
| Data | [API-Sports](https://api-sports.io) (API-Football v3 + API-Basketball/Hockey/Baseball/American-Football/Rugby/Volleyball/Handball/Formula-1/MMA), through a Cloudflare Worker proxy |

---

## 1. Data-provider research and choice

All prices and limits below were checked in December 2026 against each provider's own pages, plus a few third-party summaries. **Re-check them before launch.** They change often, and terms of use are what actually decide commercial use.

| Provider | Coverage | Free tier | Paid | Notes |
|---|---|---|---|---|
| **API-Football (API-Sports)** | 1,100+ leagues; fixtures, live events, line-ups, statistics, player ratings, standings, top scorers, H2H, predictions, squads, transfers | 100 requests/day, all endpoints. Reports conflict on whether the free plan includes the current season. | Pro ≈ $19/mo for 7,500 req/day; Ultra/Mega for more | Same account also covers the API-Sports APIs for basketball, hockey, baseball, NFL, rugby, volleyball, handball, F1 and MMA. Commercial use is allowed on paid plans; see their terms. Sources: https://www.api-football.com/pricing, https://rapidapi.com/api-sports/api/api-football/pricing |
| football-data.org | 12 competitions on the free tier | 10 req/min, scores delayed on the free plan | from €12/mo | Not enough coverage for a Flashscore-class app; free-tier terms restrict commercial use. https://docs.football-data.org/general/v4/policies.html |
| Sportmonks | Very deep football data | Free plan: Danish Superliga + Scottish Premiership only | from €29/mo (5 leagues) and up | Excellent, but expensive for broad coverage. https://www.sportmonks.com/football-api/plans-pricing |
| TheSportsDB | Crowd-sourced, many sports | Limited free key | Patreon tiers | Live scores and completeness not reliable enough to promise "real-time". |

**Choice: API-Sports.** One key, one documented JSON envelope, and one provider covering the widest set of sports and features at the lowest entry price. It also gives an explicit commercial path.

Consequences that are visible in the app, with no faking:

- **Tennis, cricket and boxing** are not offered by API-Sports, so they appear in the sport picker with a *Soon* chip and cannot be opened.
- **Live text commentary** is not available from the provider, so the Commentary tab is never shown. Tabs are built from `Sport.capabilities` (`lib/data/models/sport.dart`).
- **Non-football sports** get scores, periods and standings only. Their APIs have no events, line-ups or player endpoints.
- **Aggregate scores** are computed from the first leg when it can be found in the competition's fixtures.
- **Player "preferred foot"** is not provided by the API, so it is not shown.
- **Predictions** are API-Football's own model, labelled *Estimate*.
- On the **free plan (100 requests/day)** the app works for development, but a public release needs a paid plan. When the quota is hit the app shows a "data limit reached" message and keeps the cached data on screen.

## 2. Architecture

```
Android app (Flutter)                         Cloudflare Worker (backend/)                 API-Sports
┌───────────────────────────────┐   HTTPS    ┌────────────────────────────────────┐ HTTPS ┌────────────┐
│ UI (features/*) ── Riverpod ──┼──────────▶ │ /v1/{sport}/{path}  allow-list      │ ────▶ │ v3.football│
│ PollingNotifier (status-based)│            │ edge cache (TTL per endpoint)       │       │ v1.basket… │
│ SportsRepository              │            │ x-apisports-key (secret)            │       └────────────┘
│   ApiSportsRepository         │            │ cron 1/min: /fixtures?live=all ─────┼──▶ diff (KV) ──▶ FCM v1
│   Drift cache + stale fallback│ ◀──────────┤ untouched provider JSON envelope   │                   │
│ NotificationService (FCM+local)│ ◀──────────────────────────────────────────────────────────────────┘
└───────────────────────────────┘   data-only push (type/key/title/body/route)
```

```
lib/
  app/            router (GoRouter + StatefulShellRoute), theme (ScoreColors, accents), app.dart
  core/           config/env, network (ApiClient, errors), l10n (en/ar), utils, shared widgets
  data/
    models/       domain models + Sport enum with per-sport capabilities
    sources/      api_sports/ JSON parsers (pure, unit-tested)
    db/           Drift database: cache entries with TTL, favourites, recent searches
    repositories/ SportsRepository interface, ApiSportsRepository, Riverpod providers
  features/       home, match, competitions, team, player, search, favourites, settings, onboarding, shell
  services/       ads_manager, notification_service, app_info
backend/          Cloudflare Worker: proxy + live notifier (TypeScript, vitest)
```

The layers follow Clean Architecture. Screens depend on Riverpod providers, providers depend on the abstract `SportsRepository`, and only `ApiSportsRepository` and the parsers know the API-Sports wire format. Adding a provider means implementing `SportsRepository` and overriding `repositoryProvider`. Adding a sport means adding a `Sport` value with its proxy path and capabilities, plus a host in `backend/src/config.ts`.

### Real-time strategy
- **Polling** is driven by match status (`PollingNotifier`, `lib/data/repositories/providers.dart`):
  - Home refreshes every 30 s while a listed match is live and every 5 min otherwise.
  - The match centre refreshes every 20 s while the match is live. Finished matches are not polled.
  - Polling pauses when the app is in the background.
- The **cache** stores raw responses in Drift with a TTL per data type. When the network fails, the app serves the last cached copy and shows "Offline – showing data from HH:mm".
- **Robustness**:
  - Identical concurrent requests are merged.
  - Rate-limit responses (`errors.requests`, HTTP 429 + `Retry-After`) trigger a back-off.
  - Each list shows its last-update time, and pull-to-refresh forces a reload.
  - Events are de-duplicated by identity.
- **Time zones**:
  - Kick-off times are kept in UTC and shown in the device zone, with DST handled by `DateTime.toLocal()`.
  - "Matches on date X" is requested with the device IANA time zone (`flutter_timezone`), so day boundaries are correct.
  - Reminders use `timezone` (`zonedSchedule`).

### Notifications
- **Local reminders**: the bell button on a match schedules a reminder N minutes before kick-off (setting).
- **Push** (needs Firebase and the deployed worker):
  - Following a match, team or competition subscribes to the FCM topics `fx_{id}`, `team_{id}` and `league_{id}`.
  - The worker cron polls `/fixtures?live=all` every minute and diffs it against state in KV. It sends **data-only** messages with a topic *condition*, so a device that follows both teams still gets one copy.
  - Every message carries a deterministic `key`, such as `123:goal:2-1`. The worker remembers sent keys, and the app also drops keys it has already shown and uses `hash(key)` as the notification id. The same event can never notify twice.
  - The app filters by type (kick-off, goals, half-time, full-time, red cards, penalties) using the user's toggles.
- **Android channels**: *Goals & cards*, *Kick-off & results*, *Match reminders*, *Team & competition updates*.
- **Unsubscribing**: Settings → Notifications → Subscriptions, or by un-following.

### Ads (AdMob), centralised in `lib/services/ads_manager.dart`
- **Development**: Google's official **test ad units** are used whenever no id is supplied.
- **Consent**: UMP consent is gathered first, and *Ad privacy choices* are available in Settings.
- **Banner**: anchored adaptive, on list screens only.
- **Interstitial**:
  - Only on natural transitions (leaving a detail screen back to a tab).
  - Never while a live match is open and never on the first launch.
  - At most one every 4 transitions, with at least 4 minutes in between and 2 minutes of grace at session start.
- **App open**: only after ≥45 s in the background, at most once every 4 h, never over a live match.
- **Rewarded**: optional. It unlocks premium accent colours for 24 hours (cosmetic only).

## 3. Getting started

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # Drift code (already committed)
flutter test

# Run against your deployed proxy
flutter run --dart-define=API_BASE_URL=https://scorvia-proxy.<you>.workers.dev
```

Without `API_BASE_URL` the app asks for the user's own API-Sports key (*Settings → API-Sports key*, or the button on the empty Home screen). The key is checked against `/status`, stored only on the device, and sent only to `*.api-sports.io`. This is meant for personal use; a public release should use the proxy so no key is needed on devices. With neither configured the app shows a clear "Data source not configured" state and never falls back to sample data.

Screenshots for design review can be rendered with real fonts and test data:

```bash
flutter test test/screenshot_tool.dart --update-goldens   # writes test/screenshots/*.png (git-ignored)
```

## 4. Configuration reference: every secret and variable

### App build (`--dart-define`, or GitHub *Variables*/*Secrets* in CI)
| Name | Required | Where | Purpose |
|---|---|---|---|
| `API_BASE_URL` | yes, for data | Variable (or Secret) | Base URL of the deployed worker, no trailing `/v1` |
| `CLIENT_TOKEN` | no | Secret | Sent as `X-Client-Token`; must match the worker's `CLIENT_TOKEN`. Anyone can extract it from the APK, so it only filters casual abuse and is not a secret. |
| `ADMOB_BANNER_ID`, `ADMOB_INTERSTITIAL_ID`, `ADMOB_APP_OPEN_ID`, `ADMOB_REWARDED_ID` | for production | Variables | Your ad unit ids. Empty means Google test units. |
| `PRIVACY_POLICY_URL`, `TERMS_URL` | no | Variables | Defaults point to `docs/*.md` in this repo |

### Android Gradle (environment variables or `android/key.properties`)
| Name | Required | Purpose |
|---|---|---|
| `ADMOB_APP_ID` | for production | AdMob **app** id (`ca-app-pub-…~…`), written to the manifest. Defaults to Google's sample app id. |
| `ANDROID_KEYSTORE_BASE64` (CI secret) → `ANDROID_KEYSTORE_PATH` | for Play upload | Upload keystore. CI decodes the base64 secret to a file. |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | for Play upload | Keystore credentials. Without them release builds are debug-signed and a warning is printed. |
| `GOOGLE_SERVICES_JSON` (CI secret) | for push | Contents of `android/app/google-services.json`. When absent, the Google Services plugin is skipped and push is disabled, but everything else works. |

Local alternative, `android/key.properties` (git-ignored):
```properties
storeFile=/absolute/path/upload.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

Create an upload key:
```bash
keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
base64 -w0 upload.jks   # → GitHub secret ANDROID_KEYSTORE_BASE64
```

### Backend worker (see `backend/wrangler.toml`)
| Name | Kind | Required | Purpose |
|---|---|---|---|
| `APISPORTS_KEY` | `wrangler secret` | yes | Your API-Sports dashboard key. It exists **only** here. |
| `CLIENT_TOKEN` | `wrangler secret` | no | When set, requests without the matching `X-Client-Token` are rejected |
| `FCM_SERVICE_ACCOUNT` | `wrangler secret` | for push | Full JSON of a Firebase service account with the *Firebase Cloud Messaging API* enabled |
| `NOTIFY_ENABLED` | var | – | `"true"` turns on the cron notifier |
| `TRACKED_LEAGUES` | var | – | League ids watched by the notifier. Empty means all live fixtures. |
| `RATE_LIMIT_PER_MINUTE` | var | – | Best-effort per-IP limit (default 120) |
| `STATE` | KV binding | yes | Stores the last seen live state and the sent notification keys |
| `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` | GitHub secrets | for CI deploy | Used by `.github/workflows/deploy-backend.yml` |
| `KV_NAMESPACE_ID` | GitHub variable | for CI deploy | Written into `wrangler.toml` at deploy time |

## 5. Deploying the backend

```bash
cd backend
npm ci
npx wrangler login
npx wrangler kv namespace create STATE        # put the id in wrangler.toml (or the KV_NAMESPACE_ID variable)
npx wrangler secret put APISPORTS_KEY
npx wrangler secret put CLIENT_TOKEN          # optional
npx wrangler secret put FCM_SERVICE_ACCOUNT   # optional, paste the service-account JSON
npx wrangler deploy
curl https://scorvia-proxy.<you>.workers.dev/health
```

After that, set `NOTIFY_ENABLED = "true"` in `wrangler.toml` and redeploy to turn on push. Deploys can also run from GitHub using **Actions → Deploy backend**.

Cost notes:
- The notifier calls `/fixtures?live=all` once a minute, which is about 1,440 provider requests per day. A paid API-Sports plan is required for it.
- Worker KV free tier allows 1,000 writes/day. The notifier writes only when a tracked match changes, but tracking every league needs Workers Paid.
- For a hard rate limit, add a Cloudflare **WAF rate-limiting rule** on the worker route as well.

## 6. Firebase setup (push)
1. In the Firebase console, create a project and add an Android app with package name `com.scorvia.app`.
2. Download `google-services.json`. Put it at `android/app/google-services.json` locally, or store its contents in the GitHub secret `GOOGLE_SERVICES_JSON`.
3. In *Project settings → Service accounts*, generate a private key and store it as the worker secret `FCM_SERVICE_ACCOUNT`.

## 7. AdMob setup
1. Create the app in AdMob and set `ADMOB_APP_ID`.
2. Create banner, interstitial, app-open and rewarded units and set the four `ADMOB_*_ID` variables.
3. Configure the GDPR / US-states messages in AdMob *Privacy & messaging*. The app shows them through UMP.
4. Keep test ids for every development build. Never click your own live ads.

## 8. CI/CD

`.github/workflows/build.yml` runs on every push:
- **App**: `pub get`, Drift codegen, `flutter analyze`, `flutter test`, then builds the **debug APK**, **release APK** and **release AAB**, all uploaded as workflow artifacts.
- **Backend**: type-check and unit tests.

## 9. Features
- **Home**:
  - Sport selector and a date strip (±30 days plus calendar).
  - Filters: All / Live / Upcoming / Finished / Favourites.
  - Matches grouped by competition in collapsible cards with flags and logos.
  - Match rows show live minute, HT/FT/AET/pens, red cards and score-change flashes.
  - Followed matches are pinned on top, and an exit confirmation dialog guards back.
- **Match centre**:
  - Collapsing scoreboard with an animated score.
  - Tabs: Overview (timeline, periods, venue, referee, estimate), Statistics (comparison bars), Line-ups (pitch with formation, numbers, ratings and coach), Standings, H2H (record, form and meetings).
  - Reminder, follow and share actions.
- **Competitions**:
  - Browse by continent and country, a 3D carousel of popular leagues, and search.
  - Competition page: season picker, table with zones and legend, groups, fixtures, results, knockout ties with aggregate, top scorers and assists, team leaders, and format and coverage.
- **Teams** (overview, fixtures, results, squad, stats, standings) and **players** (profile, season stats by competition, career).
- **Search** across teams, competitions, players, countries and today's matches, with recent searches.
- **Favourites** (matches, teams, competitions, players) stored locally, with swipe to remove.
- **Settings**:
  - Theme: System (تلقائي حسب النظام) / Light (فاتح) / Dark (داكن), plus accent colours and language (English/العربية, RTL).
  - Notifications per type, reminder lead time, 12/24 h time, start of week, compact cards, haptics, reduce motion, exit confirmation.
  - Clear cache and history, rate the app ("تقييم التطبيق", Play Store), privacy, terms and ad privacy.
- **Onboarding**: animated and skippable on first launch, replayable from Settings.

Fonts: Titillium Web, Rajdhani and Tajawal, licensed under the SIL Open Font License (`assets/fonts/OFL-*.txt`).
