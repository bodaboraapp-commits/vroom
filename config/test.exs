import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used to provide built-in
# test partitioning in CI environment.
config :virtual_stage, VirtualStage.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "127.0.0.1",
  port: 5432,
  database: "virtual_stage_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test.
config :virtual_stage, VirtualStageWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "jjxWOJvrvwbWzBtaMrn8twmHpC5QdNr1rpV5ZVjlQWk61XGaXxMKmys37rKtiWUw",
  server: false

# Oban runs inline/manual in test so workers only execute when enqueued by tests.
config :virtual_stage, Oban,
  testing: :manual,
  queues: false,
  plugins: false

# Deterministic local providers for every integration.
config :virtual_stage, :services,
  sms: VirtualStage.Services.Sms.Console,
  payments: VirtualStage.Services.Payments.Simulated,
  kyc: VirtualStage.Services.Kyc.Simulated,
  push: VirtualStage.Services.Push.Log,
  routing: VirtualStage.Services.Routing.Offline

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
