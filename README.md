# Vroom

A mobile-first **Progressive Web App for Kenyan commuter carpooling** ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â "Tinder
for public transit". Drivers publish scheduled trips along fixed corridors with
selectable seats; travelers swipe through verified matches, pick their exact seat
on a right-hand-drive seat map, and pay a fixed **rider matchmaking fee**; drivers pay a **non-refundable virtual-stage fee per trip**. Fuel money
never touches the platform: after a physical meetup and a 4-digit handshake PIN,
the traveler pays the driver directly with **Lipa na Pochi**.

Built with **Phoenix 1.8 / LiveView**, **PostgreSQL 16 + PostGIS**, **Oban**,
**Tailwind CSS 4**, **Req**, and an applied **AI layer** (structured LLM calls
with deterministic local fallbacks).

## Highlights

* Phone-OTP login, Smile ID selfie KYC (HMAC verified webhook), launch credits.
* PostGIS route matching (`ST_DWithin` + `ST_LineLocatePoint`) across Kenyan
  corridor stages, with an offline `RouteCatalog` fallback for Google Directions.
* Seat-level concurrency: `Ecto.Multi` + `FOR UPDATE` locking, per-seat state,
  15-minute Oban expiry with atomic wallet/promo refunds.
* Zero-escrow payments: strict fee funding order (free credit ÃƒÂ¢Ã¢â‚¬Â Ã¢â‚¬â„¢ wallet ÃƒÂ¢Ã¢â‚¬Â Ã¢â‚¬â„¢ M-Pesa
  STK), idempotent Daraja webhooks, append-only wallet ledger.
* 4-digit handshake PIN gates the Lipa na Pochi reveal and live GPS tracking.
* AI anti-bypass chat guard, safe-stage/fuel advisor, NL commute parser, viral
  WhatsApp copy, review summaries, daily demand digest, dispute dossiers.
* PWA manifest, service worker, Web Push (VAPID + RFC 8291 encryption).
* Mobile-first LiveView screens that become a full **desktop web app**: persistent
  navigation rail, top bar, two-column explore/ride/driver/wallet/admin layouts
  and a split-screen login/marketing surface on large screens.

## Desktop web version

Every signed-in screen is rendered through `Layouts.desktop/1` on screens
`>= 1024px`: left navigation rail (Explore, Wallet, Driver, Offer a stage,
Settings, Verify, Admin), sticky top bar with quick actions, user card and sign
out. Explore, ride, driver dashboard, wallet, create-stage and admin screens
switch to two-column layouts; settings/onboarding/verify widen into centred
cards; `/login` and `/` are full split-screen pages. Below `1024px` the original
mobile experience is untouched (status bar + thumb-zone bottom navigation).

## Quick start

```powershell
# 1. start the bundled PostgreSQL 16 + PostGIS (see docs/DEV_SETUP.md)
$env:PATH = "$PWD\.runtime\pgsql\bin;$env:PATH"
& .\.runtime\pgsql\bin\postgres.exe -D .\.runtime\pgdata -p 5432 -c listen_addresses=127.0.0.1

# 2. install, migrate, seed, run
mix deps.get
mix ecto.setup              # database: vroom @ 127.0.0.1:5432
mix assets.setup
mix phx.server        # http://127.0.0.1:4000
```

Set `PORT=9111` before `mix phx.server` to run on another port.

For a **tester/demo instance** with no external credentials, start with demo mode:

```powershell
$env:VROOM_DEMO_MODE="1"
$env:PORT="9111"
mix phx.server   # OTP shown on the login screen, simulated M-Pesa/KYC/routing
```

See [docs/TESTER_GUIDE.md](docs/TESTER_GUIDE.md) for the full traveller test script.

### Routes

| URL | What it is |
| :--- | :--- |
| `/` | Public landing page (signed-in users see a Dashboard button instead of Sign in) |
| `/login` | Phone-OTP sign in |
| `/explore` | Traveler swipe deck + AI search + seat map |
| `/driver` / `/driver/create` | Driver dashboard and virtual-stage creator |
| `/rides/:id` | Handshake PIN, Lipa na Pochi reveal, guarded chat |
| `/wallet`, `/settings`, `/onboarding`, `/verify` | Commuter account screens |
| `/admin`, `/admin/insights` | Admin pricing + AI operations |
| `/trip/:id`, `/track/:token` | Public WhatsApp preview and live tracking |
| `/preview` | Self-contained design preview (in-memory fixtures, no DB) |
| `/health` | Unauthenticated JSON health check |

Demo accounts (in demo mode the OTP is also shown on the login screen; otherwise it is printed in the server log):

| Role | Phone |
| :--- | :--- |
| Admin | `+254700000001` |
| Driver (Brian, Toyota Axio) | `+254711000111` |
| Driver (Achieng, women-only ride) | `+254711000222` |
| Traveler (Wanjiku, live accepted ride) | `+254722000222` |
| Traveler (Peter) | `+254733000333` |

## Progressive Web App

The PWA wraps the **full-feature web app** in a lightweight installable shell;
it is not a reduced mobile product. Optimizations only remove network and paint
cost on slow connections and low-spec phones. See [`PWA.md`](PWA.md) for the
normative policy.

* `/manifest.json` is installable (`start_url: /`, 192/512/maskable icons,
  shortcuts, standalone launch) and `/sw.js` handles the public shell, offline
  fallback and push notifications.
* `app.js` registers the service worker on localhost and HTTPS; `PwaInstall`
  exposes the install prompt on Chrome/Edge and the Share -> Add to Home Screen
  hint on iOS.
* `/offline.html` is a branded, no-PII offline shell.
* Low-network/low-spec hints are applied by `pwa_environment.js` and never hide
  a booking, PIN, chat, KYC or payment action.

## Tests

```powershell
mix test     # 113 tests: contexts, PostGIS, concurrency, AI, webhooks, LiveViews
```

Coverage includes OTP lifecycle, fee funding order, PostGIS matching, seat race
conditions, expiry refunds, PIN brute-force lock, anti-bypass chat masking,
idempotent M-Pesa/KYC webhooks, AI heuristics, the admin insights digest, plus
LiveView coverage for login, explore/seat selection, the ride handshake and the
driver dashboard.

## Production deploy

* [`Dockerfile`](Dockerfile) + [`docs/DEPLOY_DOCKER.md`](docs/DEPLOY_DOCKER.md) ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â
  multi-stage release image, automatic migrations, `/health` probe, PWA notes.
* [`.env.example`](.env.example) ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â every required secret/provider variable.
* [`docs/DEPLOY_CPANEL.md`](docs/DEPLOY_CPANEL.md) ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â shared-host deployment.

## Documentation

* [`docs/DEV_SETUP.md`](docs/DEV_SETUP.md) ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â portable PostgreSQL + PostGIS, dev
  providers, demo accounts, troubleshooting.
* [`docs/ROADMAP.md`](docs/ROADMAP.md) ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â module map, booking/KYC state machines,
  AI feature table, MVP and incremental delivery plan.
* [`docs/DEPLOY_DOCKER.md`](docs/DEPLOY_DOCKER.md) ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â production container,
  migrations, health probe and PWA hosting notes.
* [`docs/DEPLOY_CPANEL.md`](docs/DEPLOY_CPANEL.md) ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â GitHub ÃƒÂ¢Ã¢â‚¬Â Ã¢â‚¬â„¢ cPanel pull and
  Elixir host deployment.
* [`PWA.md`](PWA.md) - full-feature PWA policy, low-network and low-spec rules.
* [`PROJECT_SPEC-v2.md`](PROJECT_SPEC-v2.md) ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â product + engineering spec.

## Repository layout

```
lib/virtual_stage/          domain contexts, schemas, services, workers
lib/virtual_stage_web/      LiveViews, controllers, components, layouts
priv/repo/migrations/       PostGIS schema (13 migrations including Oban)
priv/repo/seeds.exs         demo admin/drivers/travelers/trips/ride
assets/                     Tailwind 4, JS hooks, fonts
docs/                       setup, roadmap, deployment
```
