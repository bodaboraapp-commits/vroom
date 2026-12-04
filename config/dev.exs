import Config

# Configure your database. The loopback IP is used instead of "localhost" so
# the BEAM never needs to resolve a hostname (the managed sandbox blocks
# Erlang's native inet_gethost helper).
config :virtual_stage, VirtualStage.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "127.0.0.1",
  port: 5432,
  database: "vroom",
  stacktrace: true,
  show_sensitive_data_on_connection_error: true,
  pool_size: 10

# The managed development environment blocks the BEAM from spawning
# external executables (esbuild/tailwind binaries, rebar3, ...), so the
# file watchers and the executable version checks are disabled there.
# Assets are built explicitly with `mix assets.build`. Normal local
# development keeps the default watchers and version checks.
sandboxed? = System.get_env("DSH_SESSION_ID") != nil or System.get_env("VS_SKIP_WATCHERS") == "1"
# VS_STABLE=1 runs the preview server without in-process recompilation so a
# concurrent `mix compile` from another shell cannot briefly undefine the
# endpoint mid-request. Restart after code changes instead.
stable? = System.get_env("VS_STABLE") == "1"

watchers =
  if sandboxed? do
    []
  else
    [
      esbuild: {Esbuild, :install_and_run, [:virtual_stage, ~w(--sourcemap=inline --watch)]},
      tailwind: {Tailwind, :install_and_run, [:virtual_stage, ~w(--watch)]}
    ]
  end

config :esbuild, version_check: not sandboxed?
config :tailwind, version_check: not sandboxed?

# file_system's Windows backend shells out to inotifywait.exe through a port,
# which the managed sandbox blocks. Poll instead so live reload keeps working.
if sandboxed? do
  config :phoenix_live_reload,
    backend: :fs_poll,
    backend_opts: [interval: 1_500]
end

# For development, we disable any cache and enable
# debugging and code reloading.
config :virtual_stage, VirtualStageWeb.Endpoint,
  # Binding to loopback ipv4 address prevents access from other machines.
  http: [ip: {127, 0, 0, 1}, port: 4000],
  check_origin: false,
  code_reloader: not stable?,
  debug_errors: true,
  secret_key_base: "gx1UPgSzCvcntmghZlzwH37ogA9ckWnQhIhK/5kxVT1J9n1QbciEAXhBklRzak1F",
  watchers: watchers

# Enable dev routes for dashboard and mailbox
config :virtual_stage, dev_routes: true

# In development every outbound provider (SMS, M-Pesa, Smile ID, Web Push,
# Google Directions) falls back to a local simulator so the whole product can be
# exercised without production credentials. Add the provider env vars in
# config/runtime.exs to switch to the live APIs.
config :virtual_stage, :services,
  sms: VirtualStage.Services.Sms.Console,
  payments: VirtualStage.Services.Payments.Simulated,
  kyc: VirtualStage.Services.Kyc.Simulated,
  push: VirtualStage.Services.Push.Log,
  routing: VirtualStage.Services.Routing.Offline

# Safaricom Daraja sandbox test values for local development. Production
# credentials and the public callback URL still come from environment variables.
config :virtual_stage, :daraja,
  base_url: "https://sandbox.safaricom.co.ke",
  shortcode: "174379",
  passkey: "bfb279f9aa9bdbcf158e97dd71a467cd2e0c893059b10f78e6b72ada1ed2c919",
  callback_url: "http://localhost:4000/webhooks/mpesa"

# Do not include metadata nor timestamps in development logs
config :logger, :default_formatter, format: "[$level] $message\n"

# Set a higher stacktrace during development.
config :phoenix, :stacktrace_depth, 20

# Initialize plugs at runtime for faster development compilation
config :phoenix, :plug_init_mode, :runtime

config :phoenix_live_view,
  debug_heex_annotations: true,
  debug_attributes: true,
  enable_expensive_runtime_checks: true
