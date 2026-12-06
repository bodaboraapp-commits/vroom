defmodule VirtualStageWeb.Layouts do
  @moduledoc """
  Layouts for Vroom.

  The app is rendered as a mobile-first device frame. `app/1` only owns the
  full-screen canvas + toast rail so each LiveView can compose its own screen
  chrome (cyan split header, white sheet, thumb-zone tab bar).
  """
  use VirtualStageWeb, :html

  alias Phoenix.LiveView.JS
  alias VirtualStage.Accounts
  alias VirtualStageWeb.PreviewComponents

  embed_templates "layouts/*"

  @doc """
  Desktop application shell.

  Wraps every signed-in LiveView with a persistent navigation sidebar and a
  compact top bar on large screens. On phones the shell is transparent: the
  existing mobile screen renders edge-to-edge exactly as before.
  """
  attr :current_user, :map, default: nil
  attr :page_title, :string, default: "Vroom"
  attr :inner_content, :any, default: nil
  attr :role, :string, default: nil

  def desktop(assigns) do
    admin? = match?(%{role: :admin}, assigns[:current_user])
    role = assigns[:role]
    admin_mode? = admin? and is_nil(role)
    other_role = if role == "driver", do: "traveler", else: "driver"

    # A view switch is only meaningful once the commuter has deliberately
    # completed driver registration and is therefore genuinely both a rider
    # and a driver. New accounts stay in one view by default.
    both_roles? =
      admin? or
        case assigns[:current_user] do
          %{role: :user} = user ->
            profile_complete?(user) and Accounts.driver_ready?(user)

          _ ->
            false
        end

    switch_href =
      if admin?, do: "/choose-role", else: "/auth/role?role=#{other_role}"

    switch_label =
      cond do
        admin? -> "Switch view"
        other_role == "driver" -> "Switch to driver view"
        true -> "Switch to rider view"
      end

    assigns =
      assigns
      |> assign(:section, section_for(assigns[:page_title]))
      |> assign(:initials, initials(assigns[:current_user]))
      |> assign(:admin?, admin?)
      |> assign(:admin_mode?, admin_mode?)
      |> assign(:role, role)
      |> assign(
        :traveler_view?,
        not admin_mode? and (role == "traveler" or (is_nil(role) and not admin?))
      )
      |> assign(
        :driver_view?,
        not admin_mode? and (role == "driver" or (is_nil(role) and not admin?))
      )
      |> assign(:role_label, role_label(admin?, role))
      |> assign(:show_switch?, both_roles?)
      |> assign(:switch_href, switch_href)
      |> assign(:switch_label, switch_label)

    ~H"""
    <div class="desktop-app min-h-[100dvh] bg-[#EEF2F7] lg:flex">
      <aside class="hidden lg:fixed lg:inset-y-0 lg:left-0 lg:z-30 lg:flex lg:w-[268px] lg:flex-col lg:bg-[#0F172A] lg:text-white">
        <a
          href="/"
          title="Back to the Vroom landing page"
          class="flex items-center gap-2.5 px-5 pt-6 pb-5 transition hover:bg-white/5"
        >
          <PreviewComponents.brand_mark class="size-10" />
          <div>
            <VirtualStageWeb.BrandComponents.wordmark class="text-lg text-white" />
            <p class="mt-1 text-xs text-white/45">Back to home</p>
          </div>
        </a>

        <nav class="flex-1 space-y-5 overflow-y-auto px-3 pb-4">
          <div :if={@traveler_view?}>
            <p class="px-3 pb-1.5 text-xs font-semibold tracking-[0.18em] text-white/30 uppercase">
              Travel
            </p>

            <.desktop_nav_link
              href="/explore"
              icon="hero-map"
              label="Find a stage"
              active={@section == :explore}
            />
            <.desktop_nav_link
              href="/rides"
              icon="hero-clock"
              label="Ride history"
              active={@section == :history}
            />
          </div>

          <div :if={@driver_view?}>
            <p class="px-3 pb-1.5 text-xs font-semibold tracking-[0.18em] text-white/30 uppercase">
              Drive
            </p>

            <.desktop_nav_link
              href="/driver/requests"
              icon="hero-inbox"
              label="Request"
              active={@section == :requests}
            />
            <.desktop_nav_link
              href="/driver"
              icon="hero-calendar-days"
              label="Stage"
              active={@section == :stage}
            />
            <.desktop_nav_link
              href="/driver/history"
              icon="hero-car"
              label="Trips"
              active={@section == :trips}
            />
          </div>

          <div :if={not @admin_mode?}>
            <p class="px-3 pb-1.5 text-xs font-semibold tracking-[0.18em] text-white/30 uppercase">
              Account
            </p>

            <.desktop_nav_link
              href="/notifications"
              icon="hero-bell"
              label="Notifications"
              active={@section == :notifications}
            />
            <.desktop_nav_link
              href="/wallet"
              icon="hero-wallet"
              label="Wallet"
              active={@section == :wallet}
            />
            <.desktop_nav_link
              href="/settings"
              icon="hero-user-circle"
              label="Settings"
              active={@section == :settings}
            />
            <.desktop_nav_link
              href="/verify"
              icon="hero-shield-check"
              label="Verify identity"
              active={@section == :verify}
            />
          </div>

          <div :if={@admin? and is_nil(@role)}>
            <p class="px-3 pb-1.5 text-xs font-semibold tracking-[0.18em] text-white/30 uppercase">
              Admin
            </p>

            <.desktop_nav_link
              href="/admin"
              icon="hero-home"
              label="Dashboard"
              active={@section == :dashboard}
            />
            <.desktop_nav_link
              href="/admin/analytics"
              icon="hero-chart-bar"
              label="Analytics"
              active={@section == :analytics}
            />
            <.desktop_nav_link
              href="/admin/co2-reduction"
              icon="hero-leaf"
              label="CO₂ Reduction"
              active={@section == :reduction}
            />
            <.desktop_nav_link
              href="/admin/routes"
              icon="hero-map"
              label="Routes"
              active={@section == :routes}
            />
            <.desktop_nav_link
              href="/admin/stages"
              icon="hero-calendar-days"
              label="Stages"
              active={@section == :stages}
            />
            <.desktop_nav_link
              href="/admin/driving"
              icon="hero-steering-wheel"
              label="Driving"
              active={@section == :driving}
            />
            <.desktop_nav_link
              href="/admin/vehicles"
              icon="hero-car"
              label="Vehicles"
              active={@section == :vehicles}
            />
            <.desktop_nav_link
              href="/admin/verifications"
              icon="hero-shield-check"
              label="Verification"
              active={@section == :verifications}
            />
            <.desktop_nav_link
              href="/admin/riding"
              icon="hero-walking"
              label="Riding"
              active={@section == :riding}
            />
            <.desktop_nav_link
              href="/admin/bookings"
              icon="hero-clipboard-document-check"
              label="Booking"
              active={@section == :bookings}
            />
            <.desktop_nav_link
              href="/admin/payments"
              icon="hero-banknotes"
              label="Payments"
              active={@section == :pricing}
            />
            <.desktop_nav_link
              href="/admin/settings"
              icon="hero-cog-6-tooth"
              label="Setting"
              active={@section == :settings}
            />
            <.desktop_nav_link
              href="/admin/integrations"
              icon="hero-link"
              label="Integration"
              active={@section == :integrations}
            />
            <.desktop_nav_link
              href="/admin/insights"
              icon="hero-sparkles"
              label="AI operations"
              active={@section == :insights}
            />
          </div>
        </nav>

        <div class="mx-3 mb-3 rounded-2xl bg-white/5 p-3 ring-1 ring-white/10">
          <div class="flex items-center gap-2.5">
            <span class="grid size-9 place-items-center rounded-full bg-brand-cyan font-display text-xs font-bold text-callout-navy">
              {@initials}
            </span>

            <div class="min-w-0 flex-1">
              <p class="truncate text-sm font-semibold text-white">
                {(@current_user && @current_user.full_name) || "Commuter"}
              </p>

              <p class="truncate text-xs text-white/45">
                {@role_label}
              </p>
            </div>
          </div>

          <a
            :if={@show_switch?}
            href={@switch_href}
            class="mt-3 flex min-h-9 items-center justify-center gap-1.5 rounded-xl bg-brand-cyan/15 text-xs font-semibold text-brand-cyan ring-1 ring-brand-cyan/25 transition hover:bg-brand-cyan/25"
          >
            <.icon name="hero-arrow-path" class="size-3.5" /> {@switch_label}
          </a>

          <a
            href="/logout"
            class="mt-1.5 flex min-h-9 items-center justify-center gap-1 rounded-xl bg-white/5 text-xs font-semibold text-white/70 ring-1 ring-white/10 transition hover:bg-white/10"
          >
            <.icon name="hero-arrow-left" class="size-3.5" /> Sign out
          </a>
        </div>
      </aside>

      <div class="flex min-h-[100dvh] flex-1 flex-col lg:min-w-0 lg:pl-[268px]">
        <header class="sticky top-0 z-20 hidden h-16 items-center justify-between border-b border-slate-200/80 bg-white/90 px-8 backdrop-blur lg:flex">
          <div class="min-w-0">
            <p class="text-xs font-medium tracking-wide text-muted">
              Vroom{(@current_user && @current_user.role == :admin && " - Admin") ||
                " - Commuter app"}
            </p>

            <h1 class="truncate font-display text-lg font-bold text-brand-slate">
              {@page_title || "Vroom"}
            </h1>
          </div>

          <div class="flex items-center gap-2">
            <.link
              :if={@traveler_view?}
              navigate="/explore"
              class="inline-flex min-h-10 items-center gap-1.5 rounded-full bg-brand-cyan-soft px-4 text-xs font-semibold text-brand-cyan-deep ring-1 ring-brand-cyan/25 transition hover:bg-brand-cyan/20"
            >
              <.icon name="hero-map" class="size-4" /> Find a stage
            </.link>

            <.link
              :if={@driver_view?}
              navigate="/driver/create"
              class="inline-flex min-h-10 items-center gap-1.5 rounded-full bg-brand-slate px-4 text-xs font-semibold text-white transition hover:bg-[#344253]"
            >
              <.icon name="hero-plus" class="size-4" /> Offer a seat
            </.link>
          </div>
        </header>

        <div class="min-w-0 flex-1">{@inner_content}</div>
      </div>

      <div
        :if={!@admin_mode?}
        id="vs-pwa-install-desktop"
        phx-hook="PwaInstall"
        hidden
        class="fixed right-5 bottom-5 z-40 translate-y-4 opacity-0 transition-all duration-300"
      >
        <button
          data-install
          type="button"
          class="flex min-h-12 items-center gap-2 rounded-full bg-callout-navy px-4 text-sm font-semibold text-white shadow-float ring-1 ring-white/10 transition active:scale-95"
        >
          <.icon name="hero-arrow-up-tray" class="size-4 text-brand-cyan" /> Install app
        </button>
      </div>
    </div>
    """
  end

  attr :href, :string, required: true
  attr :icon, :string, required: true
  attr :label, :string, required: true
  attr :active, :boolean, default: false

  defp desktop_nav_link(assigns) do
    ~H"""
    <.link
      navigate={@href}
      aria-current={if @active, do: "page", else: nil}
      class={[
        "flex min-h-10 items-center gap-2.5 rounded-xl px-3 text-sm font-medium transition",
        @active && "bg-brand-cyan text-callout-navy shadow-sm",
        !@active && "text-white/65 hover:bg-white/5 hover:text-white"
      ]}
    >
      <.icon name={@icon} class="size-4 shrink-0" /> <span class="truncate">{@label}</span>
    </.link>
    """
  end

  defp role_label(true, "traveler"), do: "Rider account"
  defp role_label(true, "driver"), do: "Driver account"
  defp role_label(true, _role), do: "Administrator"
  defp role_label(false, "driver"), do: "Driver account"
  defp role_label(false, "traveler"), do: "Rider account"
  defp role_label(false, _role), do: "Verified commuter"

  defp profile_complete?(%{full_name: full_name, vibe_tags: vibes}) do
    full_name not in [nil, "", "New commuter"] and vibes not in [nil, []]
  end

  defp section_for(title) do
    cond do
      is_nil(title) -> :explore
      String.contains?(title, "Admin dashboard") -> :dashboard
      String.contains?(title, "Platform analytics") -> :analytics
      String.contains?(title, "CO₂ Reduction") -> :reduction
      String.contains?(title, "Routes") -> :routes
      String.contains?(title, "Stages") -> :stages
      String.contains?(title, "Website") -> :settings
      String.contains?(title, "Driving") -> :driving
      String.contains?(title, "Vehicles") -> :vehicles
      String.contains?(title, "Vehicles") -> :vehicles
      String.contains?(title, "Riding") -> :riding
      String.contains?(title, "Bookings") -> :bookings
      String.contains?(title, "Payments") -> :pricing
      String.contains?(title, "Pricing") -> :pricing
      String.contains?(title, "Integration") -> :integrations
      String.contains?(title, "AI insights") -> :insights
      String.contains?(title, "Admin settings") -> :settings
      String.contains?(title, "Setting") -> :settings
      String.contains?(title, "analytics") -> :analytics
      String.contains?(title, "Find your stage") -> :explore
      String.contains?(title, "Your ride") -> :explore
      String.contains?(title, "Ride history") -> :history
      String.contains?(title, "Driver history") -> :trips
      String.contains?(title, "Trips") -> :trips
      String.contains?(title, "Edit stage") -> :stage
      String.contains?(title, "Match requests") -> :requests
      String.contains?(title, "Driver dashboard") -> :stage
      String.contains?(title, "Offer a stage") -> :stage
      String.contains?(title, "Notifications") -> :notifications
      String.contains?(title, "Wallet") -> :wallet
      String.contains?(title, "Settings") -> :settings
      String.contains?(title, "Verify") -> :verify
      String.contains?(title, "profile") -> :settings
      String.contains?(title, "Admin") -> :admin
      String.contains?(title, "AI insights") -> :insights
      true -> :explore
    end
  end

  defp initials(nil), do: "VS"

  defp initials(%{full_name: nil}), do: "VS"

  defp initials(%{full_name: name}) do
    name
    |> String.split(" ", trim: true)
    |> Enum.take(2)
    |> Enum.map_join(&String.first/1)
    |> String.upcase()
  end

  @doc """
  Renders the app canvas around a screen.
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :class, :any, default: nil

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <div class={["app-backdrop relative min-h-[100dvh] w-full overflow-x-clip", @class]}>
      <div class="relative z-10 min-h-[100dvh]">{render_slot(@inner_block)}</div>
      <.flash_group flash={@flash} />
      <div
        id="vs-pwa-install"
        phx-hook="PwaInstall"
        hidden
        class="fixed right-4 bottom-[max(env(safe-area-inset-bottom),16px)] z-40 translate-y-4 opacity-0 transition-all duration-300"
      >
        <button
          data-install
          type="button"
          class="flex min-h-12 items-center gap-2 rounded-full bg-callout-navy px-4 text-sm font-semibold text-white shadow-float ring-1 ring-white/10 transition active:scale-95"
        >
          <.icon name="hero-arrow-up-tray" class="size-4 text-brand-cyan" /> Install app
        </button>
      </div>
    </div>
    """
  end

  @doc """
  Compact light/dark affordance kept for the stock scaffold pages.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="inline-flex items-center gap-1 rounded-full bg-slate-100 p-1">
      <button
        type="button"
        class="grid size-8 place-items-center rounded-full text-brand-slate hover:bg-white"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun" class="size-4" />
      </button>

      <button
        type="button"
        class="grid size-8 place-items-center rounded-full text-brand-slate hover:bg-white"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon" class="size-4" />
      </button>
    </div>
    """
  end

  @doc """
  Renders auto-dismissing toast notifications in the top safe area.
  """
  attr :flash, :map, required: true
  attr :id, :string, default: "flash-group"

  def flash_group(assigns) do
    ~H"""
    <div
      id={@id}
      aria-live="polite"
      class="pointer-events-none fixed inset-x-0 top-3 z-50 flex flex-col items-center gap-2 px-4"
    >
      <%= for {kind, message} <- @flash do %>
        <div
          id={"flash-#{kind}-#{:erlang.phash2(message)}"}
          role="status"
          data-flash-auto-dismiss
          class={[
            "flash-toast pointer-events-auto flex w-full max-w-[390px] items-start gap-3 rounded-2xl px-4 py-3 text-sm shadow-float",
            kind == :error && "bg-rose-600 text-white",
            kind == :info && "bg-callout-navy text-white"
          ]}
        >
          <.icon
            name={if kind == :error, do: "hero-exclamation-circle", else: "hero-check-badge"}
            class={[
              "mt-0.5 size-5 shrink-0",
              if(kind == :error, do: "text-rose-100", else: "text-brand-cyan")
            ]}
          />
          <p class="flex-1 leading-snug font-medium">{message}</p>

          <button
            type="button"
            aria-label="Dismiss"
            class="rounded-full p-1 text-white/70 transition hover:text-white"
            phx-click={JS.hide(to: "#flash-#{kind}-#{:erlang.phash2(message)}")}
          >
            <.icon name="hero-x-mark" class="size-4" />
          </button>
        </div>
      <% end %>
    </div>
    """
  end
end
