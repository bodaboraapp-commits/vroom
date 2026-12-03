# Virtual Stage — local development setup

This repository is a Phoenix 1.8 / LiveView PWA with PostgreSQL 16 + PostGIS and
Oban. The managed build environment already has a portable PostgreSQL + PostGIS
installed under `.runtime/`, so no system installation is required.

## 1. Start PostgreSQL

The database server runs as an ordinary process (no Windows service, no admin
rights needed). Start it in a background terminal:

```powershell
$env:PATH = "$PWD\.runtime\pgsql\bin;$env:PATH"
& .\.runtime\pgsql\bin\postgres.exe -D .\.runtime\pgdata -p 5432 -c listen_addresses=127.0.0.1
```

Verify:

```powershell
$env:PATH = "$PWD\.runtime\pgsql\bin;$env:PATH"
psql -h 127.0.0.1 -U postgres -d vroom -c "select postgis_version();"
```

Portable install details (already provisioned, for reproducibility):

| Item | Value |
| :--- | :--- |
| Binaries | `.runtime/pgsql` (PostgreSQL 16.9 + PostGIS 3.7 bundle merged in) |
| Data directory | `.runtime/pgdata` (`initdb ... -U postgres -A trust -E UTF8 --locale=C`) |
| Host / port | `127.0.0.1:5432`, user `postgres`, trust auth |
| Databases | `vroom` (development), `virtual_stage_test` (tests) — both have `CREATE EXTENSION postgis` |

The PostGIS bundle needs `libgeos_c`, `libproj`, `libprotobuf-c`, `libxml2`,
`libstdc++`, `libgcc`, `libwinpthread` and a curl build without nghttp2/brotli in
the PostgreSQL `bin` and `lib` directories. Those DLLs are already merged; do not
clean `.runtime/` unless you intend to repeat the merge.

> **Sandbox note:** the DSH file sandbox blocks Erlang's Windows DNS helper
> (`inet_gethost`), which the default resolver spawns even for `127.0.0.1`.
> `config/runtime.exs` therefore calls `:inet_db.set_lookup([:file, :dns])` at
> boot, which resolves numeric addresses without the helper. Do not remove it,
> and keep the database `hostname` as `127.0.0.1` (not `localhost`).

## 2. Environment and dependencies

```powershell
mix deps.get                 # first time only (needs network: Hex + GitHub)
mix assets.setup             # first time only (downloads tailwind/esbuild binaries)
mix ecto.migrate             # dev database: vroom
mix test                     # all tests (uses virtual_stage_test)
```

The first compile of the `test` environment must run outside the sandbox,
because rebar3/escript cannot be spawned inside it:

```powershell
$env:MIX_ENV = "test"; mix deps.compile
```

After that, ordinary `mix test`, `mix phx.server` and `mix ecto.migrate` run
inside the sandbox.

## 3. Run the app

```powershell
mix phx.server
```

Open <http://127.0.0.1:4000>. In development every external provider is replaced
by a deterministic local simulator:

| Integration | Dev implementation | Where to see it |
| :--- | :--- | :--- |
| SMS OTP | `Services.Sms.Console` | the 6 digit code is printed in the server log |
| M-Pesa STK | `Services.Payments.Simulated` | "Simulate M-Pesa" buttons call the same confirmation path as the Daraja webhook |
| Smile ID KYC | `Services.Kyc.Simulated` | the verify screen offers a simulate-approval action |
| Web Push | `Services.Push.Log` | delivery is logged; all VAPID/encryption code still runs for real clients |
| AI layer | local heuristics when `AI_API_KEY` is unset | all 8 features still return structured results |
| Google Directions | `Services.Routing.Offline` | Kenyan corridor polylines from `VirtualStage.RouteCatalog` |

### Demo accounts (seeded by `mix ecto.setup`)

| Role | Phone | Notes |
| :--- | :--- | :--- |
| Admin | `+254700000001` | `/admin` and `/admin/insights` |
| Driver | `+254711000111` Brian Mwangi | silver Toyota Axio KDA 123X, Ruiru + Karen trips |
| Driver | `+254711000222` Achieng Otieno | women-only Ruaka trip, Nissan Note KCB 456Y |
| Traveler | `+254722000222` Wanjiku Kamau | has a live accepted ride with a handshake PIN |
| Traveler | `+254733000333` Peter Kariuki | unverified traveler |

Sign in with any phone; the OTP appears in the server log. New accounts get the
launch offer credits configured in `/admin`.

## 4. Production credentials

Set these environment variables (all optional; missing credentials keep the
local simulators for that provider):

| Variable | Purpose |
| :--- | :--- |
| `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST` | release configuration |
| `AFRICAS_TALKING_API_KEY`, `AFRICAS_TALKING_USERNAME`, `AFRICAS_TALKING_SENDER_ID` | SMS OTP and match alerts |
| `DARAJA_BASE_URL`, `DARAJA_CONSUMER_KEY`, `DARAJA_CONSUMER_SECRET`, `DARAJA_SHORTCODE`, `DARAJA_PASSKEY`, `DARAJA_CALLBACK_URL` | stage-fee STK push |
| `SMILE_ID_API_KEY`, `SMILE_ID_PARTNER_ID`, `SMILE_ID_CALLBACK_URL` | selfie KYC + HMAC webhook |
| `GOOGLE_MAPS_API_KEY` | Places autocomplete + Directions polylines |
| `AI_API_KEY`, `AI_BASE_URL`, `AI_MODEL`, `AI_VISION_MODEL` | OpenAI-compatible structured AI layer |
| `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` | Web Push (dev generates a pair on boot) |

Webhook endpoints to register with the providers:

* `POST /webhooks/kyc` — Smile ID (`x-signature` HMAC-SHA256 over the raw body)
* `POST /webhooks/mpesa` — Daraja STK callback

## 5. Useful commands

```powershell
mix ecto.reset      # drop, create, migrate, seed (destructive)
mix format
mix precommit       # compile --warnings-as-errors + format + test
mix test test/virtual_stage/transit_test.exs   # one file
```
