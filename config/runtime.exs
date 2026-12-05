import Config

config :virtual_stage, :environment, config_env()
config :virtual_stage, :firebase_login_override, System.get_env("VROOM_FIREBASE_LOGIN")

# The managed build sandbox blocks Erlang's Windows DNS helper process
# (`inet_gethost`), which is spawned even for numeric addresses by the default
# resolver. File lookup resolves numeric/local hosts without that helper while
# DNS stays available as a fallback for real outbound HTTP calls.
try do
  :inet_db.set_lookup([:file, :dns])
rescue
  _ -> :ok
end

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/virtual_stage start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :virtual_stage, VirtualStageWeb.Endpoint, server: true
end

config :virtual_stage, VirtualStageWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# ---------------------------------------------------------------------------
# Third party provider credentials.
#
# Every value is optional. Blank credentials keep the development simulators
# (SMS console, simulated STK, simulated KYC, local AI heuristics, offline
# routing) active; production must supply the real secrets through the
# environment. Secrets are never compiled into the release.
# ---------------------------------------------------------------------------

config :virtual_stage, :africas_talking,
  api_key: System.get_env("AFRICAS_TALKING_API_KEY"),
  username: System.get_env("AFRICAS_TALKING_USERNAME") || "sandbox",
  sender_id: System.get_env("AFRICAS_TALKING_SENDER_ID")

daraja_defaults = Application.get_env(:virtual_stage, :daraja, [])

config :virtual_stage, :daraja,
  base_url:
    System.get_env("DARAJA_BASE_URL") || daraja_defaults[:base_url] ||
      "https://sandbox.safaricom.co.ke",
  consumer_key: System.get_env("DARAJA_CONSUMER_KEY") || daraja_defaults[:consumer_key],
  consumer_secret: System.get_env("DARAJA_CONSUMER_SECRET") || daraja_defaults[:consumer_secret],
  shortcode: System.get_env("DARAJA_SHORTCODE") || daraja_defaults[:shortcode],
  passkey: System.get_env("DARAJA_PASSKEY") || daraja_defaults[:passkey],
  callback_url: System.get_env("DARAJA_CALLBACK_URL") || daraja_defaults[:callback_url],
  party_b: System.get_env("DARAJA_PARTY_B") || daraja_defaults[:party_b],
  transaction_type:
    System.get_env("DARAJA_TRANSACTION_TYPE") || daraja_defaults[:transaction_type] ||
      "CustomerPayBillOnline"

config :virtual_stage, :smile_id,
  api_key: System.get_env("SMILE_ID_API_KEY"),
  partner_id: System.get_env("SMILE_ID_PARTNER_ID"),
  callback_url: System.get_env("SMILE_ID_CALLBACK_URL"),
  sdk_url: System.get_env("SMILE_ID_SDK_URL") || "https://smileid.xyz"

config :virtual_stage, :google_maps, api_key: System.get_env("GOOGLE_MAPS_API_KEY")

# Demo mode for local/manual test deployments (e.g. VROOM_DEMO_MODE=1). It keeps
# every third-party provider on the deterministic simulators and surfaces the
# OTP dev hint in the login UI, so a QA/tester can walk the whole journey
# without real SMS, M-Pesa, Smile ID or routing credentials.
demo_mode? = System.get_env("VROOM_DEMO_MODE") in ["1", "true", "yes"]
config :virtual_stage, :demo_mode, demo_mode?

if demo_mode? do
  # Local QA/test instances are opened from localhost, 127.0.0.1 and sometimes a
  # LAN IP on a phone. Allow those origins so the LiveView socket (and therefore
  # all phx-hook interactions such as swipe cards) can connect.
  config :virtual_stage, VirtualStageWeb.Endpoint, check_origin: false

  config :virtual_stage, :services,
    sms: VirtualStage.Services.Sms.Console,
    payments: VirtualStage.Services.Payments.Simulated,
    kyc: VirtualStage.Services.Kyc.Simulated,
    push: VirtualStage.Services.Push.Log,
    routing: VirtualStage.Services.Routing.Offline
end

# Admin-only demo OTP (e.g. VROOM_ADMIN_OTP=1). Keeps /admin/login usable on a
# host without SMS credentials by routing admin OTP SMS to the console logger and
# showing the generated code on the admin sign-in screen. Other providers and
# routes keep their normal production configuration.
admin_otp_demo? = System.get_env("VROOM_ADMIN_OTP") in ["1", "true", "yes"]

if admin_otp_demo? do
  config :virtual_stage, :admin_otp_demo, true

  services = Application.get_env(:virtual_stage, :services, [])
  config :virtual_stage, :services, Keyword.put(services, :sms, VirtualStage.Services.Sms.Console)
end

config :virtual_stage, :ai,
  api_key: System.get_env("AI_API_KEY"),
  base_url: System.get_env("AI_BASE_URL") || "https://api.openai.com/v1",
  model: System.get_env("AI_MODEL") || "gpt-4o-mini",
  vision_model: System.get_env("AI_VISION_MODEL") || "gpt-4o-mini"

config :virtual_stage, :web_push,
  public_key: System.get_env("VAPID_PUBLIC_KEY"),
  private_key: System.get_env("VAPID_PRIVATE_KEY"),
  subject: System.get_env("VAPID_SUBJECT") || "mailto:ops@virtualstage.co.ke"

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :virtual_stage, VirtualStageWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Gettext translations
        ~r"priv/gettext/.*\.po$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/virtual_stage_web/router\.ex$"E,
        ~r"lib/virtual_stage_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  db_ssl =
    case System.get_env("DATABASE_SSL") do
      value when value in ["true", "require", "1"] -> [ssl: [verify: :verify_none]]
      _ -> []
    end

  config :virtual_stage,
         VirtualStage.Repo,
         [
           url: database_url,
           pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
           # For machines with several cores, consider starting multiple pools of `pool_size`
           # pool_count: 4,
           socket_options: maybe_ipv6
         ] ++ db_ssl

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  # Render serves the app on both its generated hostname and the custom domain.
  # The LiveView socket checks the browser Origin, so both must be allowed or
  # pages opened via the Render URL load but every phx-submit/phx-click is dead.
  render_host =
    System.get_env("RENDER_EXTERNAL_HOSTNAME") || "vroom-app-5ozw.onrender.com"

  check_origins = ["https://#{host}", "https://#{render_host}"]

  # PHX_BIND=ipv4 binds 0.0.0.0 (useful for Docker/port-forwarding and local
  # 127.0.0.1 access); the default is the IPv6 "all interfaces" address used by
  # Fly.io-style deployments. A literal IPv4 address can also be supplied.
  bind_ip =
    case System.get_env("PHX_BIND") do
      nil -> {0, 0, 0, 0, 0, 0, 0, 0}
      "ipv4" -> {0, 0, 0, 0}
      value -> value |> String.split(".") |> Enum.map(&String.to_integer/1) |> List.to_tuple()
    end

  config :virtual_stage, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :virtual_stage, VirtualStageWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    check_origin: check_origins,
    http: [
      # Set PHX_BIND=ipv4 for 0.0.0.0, or a literal IPv4 address for a specific
      # interface. See https://bandit.hexdocs.pm/Bandit.html#t:options/0
      ip: bind_ip
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :virtual_stage, VirtualStageWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :virtual_stage, VirtualStageWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Here is an example configuration for Mailgun:
  #
  #     config :virtual_stage, VirtualStage.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # Most non-SMTP adapters require an API client. Swoosh supports Req, Hackney,
  # and Finch out-of-the-box. This configuration is typically done at
  # compile-time in your config/prod.exs:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Req
  #
  # See https://swoosh.hexdocs.pm/Swoosh.html#module-installation for details.
end
