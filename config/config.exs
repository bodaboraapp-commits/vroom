# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :virtual_stage,
  ecto_repos: [VirtualStage.Repo],
  generators: [timestamp_type: :utc_datetime_usec, binary_id: true]

# Configure the repo. PostGIS types are decoded by geo_postgis through a
# custom Postgrex types module (see lib/virtual_stage/postgres_types.ex).
config :virtual_stage, VirtualStage.Repo,
  types: VirtualStage.PostgresTypes,
  migration_primary_key: [name: :id, type: :binary_id],
  migration_foreign_key: [type: :binary_id]

# Configure the endpoint
config :virtual_stage, VirtualStageWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: VirtualStageWeb.ErrorHTML, json: VirtualStageWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: VirtualStage.PubSub,
  live_view: [signing_salt: "VS-liveview-2026"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r",
  # Windows sandbox cannot create symlinks for colocated assets; harmless in dev.
  colocated_assets: [disable_symlink_warning: true]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  virtual_stage: [
    args:
      ~w(js/app.js --bundle --splitting --format=esm --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.0",
  virtual_stage: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Oban background jobs. The 15 minute booking expiry, SMS/push
# notifications and webhook retries all run through these queues.
config :virtual_stage, Oban,
  repo: VirtualStage.Repo,
  queues: [bookings: 10, notifications: 10, push: 10, webhooks: 5],
  plugins: [
    {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 7},
    {Oban.Plugins.Cron,
     crontab: [
       # 05:00 Africa/Nairobi == 02:00 UTC
       {"0 2 * * *", VirtualStage.Workers.DailyDemandDigestWorker},
       # Every 15 minutes: expire stages that departed more than the grace period ago.
       {"*/15 * * * *", VirtualStage.Workers.ExpireStagesWorker}
     ]}
  ]

# Third party service implementations. Every integration is behind a behaviour
# so the app runs fully offline in dev/test and uses the live provider in prod.
config :virtual_stage, :services,
  sms: VirtualStage.Services.Sms.AfricasTalking,
  payments: VirtualStage.Services.Payments.Daraja,
  kyc: VirtualStage.Services.Kyc.SmileId,
  push: VirtualStage.Services.Push.WebPush,
  routing: VirtualStage.Services.Routing.GoogleDirections

config :geo_postgis, json_library: Jason

# Applied AI layer. Without an API key every feature falls back to deterministic
# local heuristics, so the product works offline in dev and in demos.
config :virtual_stage, :ai,
  provider: VirtualStage.Services.AI.OpenAI,
  base_url: "https://api.openai.com/v1",
  model: "gpt-4o-mini",
  vision_model: "gpt-4o-mini",
  api_key: nil

# Web Push VAPID keys. In dev a key pair is generated on first use; in production
# they must be supplied through the environment (see config/runtime.exs).
config :virtual_stage, :web_push,
  public_key: nil,
  private_key: nil,
  subject: "mailto:ops@virtualstage.co.ke"

# External providers. Every key is optional: missing credentials select the
# offline/local implementations configured per environment.
config :virtual_stage, :africas_talking,
  api_key: nil,
  username: "sandbox",
  sender_id: nil

config :virtual_stage, :daraja,
  base_url: "https://sandbox.safaricom.co.ke",
  consumer_key: nil,
  consumer_secret: nil,
  shortcode: nil,
  passkey: nil,
  callback_url: nil,
  transaction_type: "CustomerPayBillOnline"

config :virtual_stage, :smile_id,
  api_key: nil,
  partner_id: nil,
  callback_url: nil,
  sdk_url: "https://smileid.xyz"

config :virtual_stage, :google_maps, api_key: nil

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
