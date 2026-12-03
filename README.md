# Virtual Stage

A mobile-first **Progressive Web App for Kenyan commuter carpooling** — "Tinder
for public transit". Drivers publish scheduled trips along fixed corridors with
selectable seats; travelers swipe through verified matches, pick their exact seat
on a right-hand-drive seat map, and pay a fixed **Virtual Stage Fee**. Fuel money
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
* Zero-escrow payments: strict fee funding order (free credit → wallet → M-Pesa
  STK), idempotent Daraja webhooks, append-only wallet ledger.
* 4-digit handshake PIN gates the Lipa na Pochi reveal and live GPS tracking.
* AI anti-bypass chat guard, safe-stage/fuel advisor, NL commute parser, viral
  WhatsApp copy, review summaries, daily demand digest, dispute dossiers.
* PWA manifest, service worker, Web Push (VAPID + RFC 8291 encryption).

## Quick start

```powershell
# 1. start the bundled PostgreSQL 16 + PostGIS (see docs/DEV_SETUP.md)
$env:PATH = "$PWD\.runtime\pgsql\bin;$env:PATH"
& .\.runtime\pgsql\bin\postgres.exe -D .\.runtime\pgdata -p 5432 -c listen_addresses=127.0.0.1

# 2. install, migrate, seed, run
mix deps.get
mix ecto.setup
mix assets.setup
mix phx.server        # http://127.0.0.1:4000
```

Demo accounts (OTP is printed in the server log in development):

| Role | Phone |
| :--- | :--- |
| Admin | `+254700000001` |
| Driver (Brian, Toyota Axio) | `+254711000111` |
| Driver (Achieng, women-only ride) | `+254711000222` |
| Traveler (Wanjiku, live accepted ride) | `+254722000222` |
| Traveler (Peter) | `+254733000333` |

## Tests

```powershell
mix test     # 69 context/unit + webhook tests
```

Coverage includes OTP lifecycle, fee funding order, PostGIS matching, seat race
conditions, expiry refunds, PIN brute-force lock, anti-bypass chat masking,
idempotent M-Pesa/KYC webhooks, AI heuristics and the admin insights digest.

## Documentation

* [`docs/DEV_SETUP.md`](docs/DEV_SETUP.md) — portable PostgreSQL + PostGIS, dev
  providers, demo accounts, troubleshooting.
* [`docs/ROADMAP.md`](docs/ROADMAP.md) — module map, booking/KYC state machines,
  AI feature table, MVP and incremental delivery plan.
* [`docs/DEPLOY_CPANEL.md`](docs/DEPLOY_CPANEL.md) — GitHub → cPanel pull and
  Elixir host deployment.
* [`PROJECT_SPEC-v2.md`](PROJECT_SPEC-v2.md) — product + engineering spec.

## Repository layout

```
lib/virtual_stage/          domain contexts, schemas, services, workers
lib/virtual_stage_web/      LiveViews, controllers, components, layouts
priv/repo/migrations/       PostGIS schema (13 migrations including Oban)
priv/repo/seeds.exs         demo admin/drivers/travelers/trips/ride
assets/                     Tailwind 4, JS hooks, fonts
docs/                       setup, roadmap, deployment
```
