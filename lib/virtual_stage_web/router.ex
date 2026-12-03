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

    # Early-iteration, self-contained product preview rendered entirely from
    # in-memory fixtures (no database reads). Kept for design review.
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

    # --- shared signed-in screens (both views) ----------------------------
    live_session :authenticated,
      on_mount: [{UserAuth, :ensure_authenticated}],
      layout: {VirtualStageWeb.Layouts, :desktop} do
      live "/verify", KycLive.Verify, :index
      live "/onboarding", OnboardingLive.Setup, :index
      live "/wallet", WalletLive.Index, :index
      live "/settings", SettingsLive.Index, :index
    end

    # --- rider-only modules -----------------------------------------------
    live_session :traveler,
      on_mount: [{UserAuth, :ensure_authenticated}, {UserAuth, {:ensure_role, :traveler}}],
      layout: {VirtualStageWeb.Layouts, :desktop} do
      live "/explore", TravelerLive.Explore, :index
      live "/rides/:id", RideLive.Active, :show
    end

    # --- driver-only modules ----------------------------------------------
    live_session :driver,
      on_mount: [{UserAuth, :ensure_authenticated}, {UserAuth, {:ensure_role, :driver}}],
      layout: {VirtualStageWeb.Layouts, :desktop} do
      live "/driver/create", DriverLive.CreateTrip, :new
      live "/driver", DriverLive.Dashboard, :index
    end

    # --- admin --------------------------------------------------------------
    live_session :admin,
      on_mount: [{UserAuth, :ensure_admin}],
      layout: {VirtualStageWeb.Layouts, :desktop} do
      live "/admin", AdminLive.Dashboard, :index
      live "/admin/analytics", AdminLive.Analytics, :index
      live "/admin/co2-reduction", AdminLive.Reduction, :index
      live "/admin/routes", AdminLive.Routes, :index
      live "/admin/driving", AdminLive.Driving, :index
      live "/admin/riding", AdminLive.Riding, :index
      live "/admin/pricing", AdminLive.Pricing, :index
      live "/admin/settings", AdminLive.Settings, :index
      live "/admin/cms", AdminLive.Cms, :index
      live "/admin/integrations", AdminLive.Integrations, :index
      live "/admin/insights", AdminLive.Insights, :index
    end

    # --- controllers --------------------------------------------------------
    get "/auth/confirm", SessionController, :confirm
    get "/admin/esg_report.csv", AdminReportController, :export_esg
    get "/auth/role", SessionController, :choose_role
    delete "/logout", SessionController, :delete
    get "/logout", SessionController, :delete
    post "/webhooks/kyc", WebhookController, :smile_id
    post "/webhooks/mpesa", WebhookController, :mpesa_stk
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
