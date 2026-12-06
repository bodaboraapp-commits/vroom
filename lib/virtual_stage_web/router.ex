defmodule VirtualStageWeb.Router do
  use VirtualStageWeb, :router

  alias VirtualStageWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {VirtualStageWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", VirtualStageWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/about", PageController, :about
    get "/investors", PageController, :investors
    get "/terms", PageController, :terms
    get "/privacy", PageController, :privacy
    get "/community", PageController, :community
    post "/contact", PageController, :contact

    # Early-iteration, self-contained design preview rendered from in-memory
    # fixtures (no product data, explicitly a design sandbox). All product
    # surfaces are strictly DB-hosted; this page is not linked from the app.
    live "/preview", PreviewLive, :index

    # --- public screens -----------------------------------------------------
    live_session :public, on_mount: [{UserAuth, :current_user}] do
      live "/login", AuthLive.Login, :index
      live "/admin/login", AdminAuthLive.Login, :index
      live "/trip/:id", TripLive.PublicPreview, :show
      live "/track/:token", TripLive.PublicTrack, :show
    end

    # --- post-OTP role selection (traveller vs driver) ----------------------
    live_session :role_choice, on_mount: [{UserAuth, :ensure_authenticated}] do
      live "/choose-role", RoleLive.Choose, :index
    end

    # --- unified signed-in app ---------------------------------------------
    # One live session for every signed-in screen (shared, rider, driver and
    # admin). Navigation between tabs/screens is then a LiveView live redirect
    # over the existing websocket instead of a full page reload. `ensure_app`
    # enforces the same role/admin rules that the old per-role sessions did.
    live_session :app,
      on_mount: [{UserAuth, :ensure_app}],
      layout: {VirtualStageWeb.Layouts, :desktop} do
      # shared screens (both views)
      live "/verify", KycLive.Verify, :index
      live "/onboarding", OnboardingLive.Setup, :index
      live "/wallet", WalletLive.Index, :index
      live "/settings", SettingsLive.Index, :index
      live "/notifications", NotificationsLive.Index, :index
      live "/alerts", TravelerLive.Alerts, :index

      # rider modules
      live "/explore", TravelerLive.Explore, :index
      live "/rides", TravelerLive.History, :index
      live "/rides/:id", RideLive.Active, :show

      # driver modules
      live "/driver/create", DriverLive.CreateTrip, :new
      live "/driver/trips/:id/edit", DriverLive.CreateTrip, :edit
      live "/driver/trips/:id/activate", DriverLive.CreateTrip, :activate
      live "/driver/requests", DriverLive.Requests, :index
      live "/driver/history", DriverLive.History, :index
      live "/driver", DriverLive.Dashboard, :index
      live "/driver/verify", DriverVerifyLive, :index

      # admin modules
      live "/admin", AdminLive.Dashboard, :index
      live "/admin/analytics", AdminLive.Analytics, :index
      live "/admin/co2-reduction", AdminLive.Reduction, :index
      live "/admin/routes", AdminLive.Routes, :index
      live "/admin/stages", AdminLive.Stages, :index
      live "/admin/driving", AdminLive.Driving, :index
      live "/admin/vehicles", AdminLive.Vehicles, :index
      live "/admin/verifications", AdminLive.Verifications, :index
      live "/admin/riding", AdminLive.Riding, :index
      live "/admin/bookings", AdminLive.Bookings, :index
      live "/admin/pricing", AdminLive.Pricing, :index
      live "/admin/payments", AdminLive.Pricing, :index
      live "/admin/settings", AdminLive.Settings, :index
      live "/admin/settings/website", AdminLive.Cms, :index
      live "/admin/cms", AdminLive.Cms, :index
      live "/admin/integrations", AdminLive.Integrations, :index
      live "/admin/insights", AdminLive.Insights, :index
    end

    # --- controllers --------------------------------------------------------
    get "/avatars/:id", AvatarController, :show
    get "/verifications/:id/:kind", VerificationController, :show
    get "/driver-photo/:user_id", VerificationController, :vehicle_photo
    get "/vehicle-photo/:id", VehicleController, :show
    get "/ride", SessionController, :ride
    get "/auth/confirm", SessionController, :confirm
    get "/admin/esg_report.csv", AdminReportController, :export_esg
    get "/auth/role", SessionController, :choose_role
    delete "/logout", SessionController, :delete
    get "/logout", SessionController, :delete
  end

  # External provider callbacks are server-to-server and must not require a
  # browser CSRF token or HTML session.
  scope "/webhooks", VirtualStageWeb do
    pipe_through :api

    post "/kyc", WebhookController, :smile_id
    post "/mpesa", WebhookController, :mpesa_stk
  end

  # Other scopes may use custom stacks.
  # scope "/api", VirtualStageWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:virtual_stage, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: VirtualStageWeb.Telemetry
    end
  end
end
