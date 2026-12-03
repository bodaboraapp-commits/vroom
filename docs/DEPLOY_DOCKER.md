# Virtual Stage — Docker / PWA production deploy

The production stack is a Phoenix 1.8 release (LiveView + Tailwind 4 + PWA)
backed by PostgreSQL 16 with the **PostGIS** extension. The included
`Dockerfile` builds the release (assets are digested during the build) and ships
it in a slim Debian runtime with a health check.

## 1. Build

```bash
docker build -t virtual-stage .
```

The builder stage is `elixir:1.20.3-otp-29-slim`; override with
`--build-arg ELIXIR_IMAGE=...` if you pin a different tag.

## 2. Run

Virtual Stage needs a PostGIS-enabled database. Example with the official
Postgres image:

```bash
docker network create vstage

docker run -d --name vstage-db --network vstage \
  -e POSTGRES_PASSWORD=postgres \
  -e POSTGRES_DB=virtual_stage_prod \
  postgis/postgis:16-3.4

docker run -d --name vstage --network vstage -p 4000:4000 \
  -e SECRET_KEY_BASE="$(mix phx.gen.secret)" \
  -e PHX_HOST=localhost \
  -e DATABASE_URL=ecto://postgres:postgres@vstage-db:5432/virtual_stage_prod \
  -e SEED_DEMO=1 \
  virtual-stage
```

Boot behaviour (`/app/bin/server`):

* `RUN_MIGRATIONS=1` (default) runs `bin/migrate` before the server starts.
* `SEED_DEMO=1` loads the demo commuter/driver accounts after migrating.
* `GET /health` is unauthenticated, never touches the database and returns
  `{"status":"ok", ...}` for load balancers. `/health` is excluded from the
  HTTPS redirect in `config/prod.exs`.

## 3. Environment

See [`.env.example`](../.env.example) for the complete list. Required in
production:

| Variable | Purpose |
| :--- | :--- |
| `SECRET_KEY_BASE` | cookie/session signing (`mix phx.gen.secret`) |
| `DATABASE_URL` | PostGIS database (`ecto://user:pass@host/db`) |
| `PHX_HOST` | public hostname used in URLs |
| `PORT` | HTTP port (default `4000`) |

All provider credentials are optional at boot: when blank, the development
simulators stay active (SMS console, simulated M-Pesa STK, simulated Smile ID,
local AI heuristics, offline routing). Supply the real values to switch each
integration to its live API.

## 4. PWA notes

* The web app manifest is served at `/manifest.json`, the service worker at
  `/sw.js`, and the offline fallback at `/offline.html`.
* Installability requires **HTTPS** (or `localhost` during development) plus the
  manifest, the 192/512 icons and the service worker. The app shell is cached
  network-first, so a rebuilt asset bundle is never stale; only offline
  navigations fall back to the cache.
* Web push uses the VAPID keys (`VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`,
  `VAPID_SUBJECT`). The service worker is already wired for `push` and
  `notificationclick`.
* `/sw.js` must not be aggressively cached by a CDN/reverse proxy; the
  registration requests updates with `updateViaCache: "none"`.

## 5. Releases without Docker

`rel/overlays/bin/` contains the container entrypoints, which also work on a
plain Elixir host:

```bash
MIX_ENV=prod mix deps.get --only prod
MIX_ENV=prod mix assets.deploy
MIX_ENV=prod mix release
_build/prod/rel/virtual_stage/bin/migrate
PHX_SERVER=true _build/prod/rel/virtual_stage/bin/virtual_stage start
```

See [`DEPLOY_CPANEL.md`](DEPLOY_CPANEL.md) for a shared-host deployment.
