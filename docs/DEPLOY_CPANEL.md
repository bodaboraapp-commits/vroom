# Deploying Virtual Stage from GitHub (cPanel pull → Elixir host)

The repository is the single source of truth. cPanel pulls it with **Git Version
Control**, then a small deploy script builds and restarts the Phoenix release.
cPanel cannot run an Elixir/Phoenix application itself (no BEAM/OTP runtime), so
either:

* **A. File-sync only:** use cPanel Git Version Control purely to mirror the repo
  into a directory (useful for staging assets/docs), or
* **B. Recommended:** run the app on a VPS/container host that has Elixir, and
  pull the repo there; cPanel keeps the repo and deploys over SSH.

## 1. Push from the development machine

```powershell
git remote add origin git@github.com:bodaboraapp-commits/vroom.git
git push -u origin main
```

The repo `.gitignore` excludes `deps/`, `_build/`, `priv/static/assets/`,
`.runtime/` and scratch files, so builds are produced on the server.

## 2. cPanel Git Version Control (pull the repo)

1. cPanel → **Files → Git™ Version Control → Create**.
2. Clone URL: `https://github.com/bodaboraapp-commits/vroom.git`.
3. If the repository is private, use a GitHub fine-grained token (Contents: read)
   as the password, or add the cPanel server's SSH public key as a read-only
   deploy key on the repository.
4. Set the clone path, e.g. `~/virtual-stage`.
5. Use **Update from Remote** after each push (or add a `.cpanel.yml` deployment
   task to copy files to the app directory).

### Optional `.cpanel.yml` (file deployment task)

```yaml
---
deployment:
  tasks:
    - export DEPLOYPATH=/home/<cpanel-user>/virtual-stage
    - /bin/cp -R lib config priv $DEPLOYPATH
    - /bin/cp mix.exs mix.lock $DEPLOYPATH
```

## 3. Server requirements (Elixir host)

| Requirement | Version |
| :--- | :--- |
| Elixir / OTP | 1.17+ / OTP 26+ (built with 1.20 / OTP 29) |
| PostgreSQL | 16+ with PostGIS 3.4+ |
| Node.js | 20+ (only needed to build assets if not using `mix assets.deploy` binaries) |
| Reverse proxy | nginx/Caddy → `mix phx.server` on `127.0.0.1:4000` |

Create the database and enable PostGIS:

```sql
CREATE DATABASE virtual_stage_prod;
\c virtual_stage_prod
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
```

## 4. Environment variables

`config/runtime.exs` reads everything from the environment; never commit secrets.

```bash
# core
export DATABASE_URL="ecto://user:pass@127.0.0.1/virtual_stage_prod"
export SECRET_KEY_BASE="$(mix phx.gen.secret)"
export PHX_HOST="staging.example.co.ke"
export PORT=4000

# integrations (blank = local simulator, set for production)
export AFRICAS_TALKING_API_KEY=...
export AFRICAS_TALKING_USERNAME=...
export DARAJA_CONSUMER_KEY=...
export DARAJA_CONSUMER_SECRET=...
export DARAJA_SHORTCODE=...
export DARAJA_PASSKEY=...
export DARAJA_CALLBACK_URL="https://<host>/webhooks/mpesa"
export DARAJA_BASE_URL="https://api.safaricom.co.ke"
export SMILE_ID_API_KEY=...
export SMILE_ID_PARTNER_ID=...
export SMILE_ID_CALLBACK_URL="https://<host>/webhooks/kyc"
export GOOGLE_MAPS_API_KEY=...
export AI_API_KEY=...
export AI_BASE_URL="https://api.openai.com/v1"
export AI_MODEL="gpt-4o-mini"
export AI_VISION_MODEL="gpt-4o-mini"
export VAPID_PUBLIC_KEY=...
export VAPID_PRIVATE_KEY=...
export VAPID_SUBJECT="mailto:ops@virtualstage.co.ke"
```

Generate VAPID keys once:

```bash
mix run -e 'IO.puts(VirtualStage.Push.Vapid.public_key())'
```

Use the printed public key for `VAPID_PUBLIC_KEY`; keep the matching pair stable
between deploys so existing browser subscriptions keep working.

## 5. Build and start

```bash
export MIX_ENV=prod
mix deps.get --only prod
mix compile
mix ecto.create            # first deploy only
mix ecto.migrate
mix run priv/repo/seeds.exs   # optional: demo data, never on real production
mix assets.deploy
PHX_SERVER=true mix phx.server
# or, with releases:
MIX_ENV=prod mix release
_build/prod/rel/virtual_stage/bin/virtual_stage start
```

Terminate TLS at the reverse proxy and point the health check at `/` (302) or
`/preview` (200).

## 6. Webhooks to register with providers

| Provider | URL | Verification |
| :--- | :--- | :--- |
| Smile ID | `https://<host>/webhooks/kyc` | `x-signature` HMAC-SHA256 over raw body with `SMILE_ID_API_KEY` |
| Safaricom Daraja | `https://<host>/webhooks/mpesa` | callback `CheckoutRequestID` unique idempotency |

Both handlers are idempotent; retries are safe.

## 7. Operations notes

* Oban runs inside the web node (`queues: bookings, notifications, push,
  webhooks`). The daily demand digest is a cron job at 02:00 UTC (05:00 EAT).
* The 15 minute booking expiry and all refunds are Oban jobs — never kill the
  node with `kill -9` during a payment window without expecting Oban retries on
  restart (jobs are persisted in PostgreSQL).
* Wallet money is only ever a refund destination for platform stage fees; fuel
  money is paid directly to drivers at the stage and never touches the server.
* Back up PostgreSQL (it contains wallets/ledger) and rotate provider secrets
  through environment variables only.
