defmodule VirtualStageWeb.AdminLive.Dashboard do
  @moduledoc "Admin dashboard: marketplace snapshot, quick modules and latest activity."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Admin dashboard")
     |> assign(:analytics, Insights.platform_analytics())
     |> assign(:bookings, Admin.recent_bookings(6))
     |> assign(:trips, Admin.recent_trips(6))
     |> assign(:flagged, Insights.flagged_bookings(5))}
  end

  def handle_event("logout", _params, socket), do: {:noreply, redirect(socket, to: "/logout")}

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:dashboard}
      kicker="Admin · Dashboard"
      title="Dashboard"
      subtitle="A live snapshot of the platform: supply, demand, money and the queues that need a human."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Users</p>
            <p class="font-display text-lg font-bold tabular-nums">{@analytics.users.total}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Open stages</p>
            <p class="font-display text-lg font-bold tabular-nums">{@analytics.supply.open}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Fees earned</p>
            <p class="font-display text-sm font-bold tabular-nums">
              {AdminComponents.money(@analytics.money.total_fees)}
            </p>
          </div>
        </div>
      </:aside>

      <%!-- Snapshot -----------------------------------------------------------%>
      <section class="grid grid-cols-2 gap-2.5 sm:grid-cols-4">
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Bookings</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
            {@analytics.bookings.total}
          </p>
          <p class="mt-0.5 text-[11px] text-muted">{@analytics.bookings.seats_booked} seats</p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Active rides</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
            {@analytics.bookings.active}
          </p>
          <p class="mt-0.5 text-[11px] text-muted">
            {@analytics.bookings.pending_driver} awaiting driver
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Unmatched searches</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
            {@analytics.demand.unmatched}
          </p>
          <p class="mt-0.5 text-[11px] text-muted">across {@analytics.demand.alerts} alerts</p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Flagged bookings</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
            {@analytics.safety.flagged}
          </p>
          <p class="mt-0.5 text-[11px] text-rose-500">{@analytics.safety.pin_locked} PIN locked</p>
        </div>
      </section>

      <%!-- Admin modules ------------------------------------------------------%>
      <section>
        <div class="flex items-center justify-between">
          <h2 class="font-display text-base font-bold text-brand-slate">Admin modules</h2>
          <span class="text-[11px] font-semibold text-muted">Seven tools</span>
        </div>
        <div class="mt-3 grid grid-cols-2 gap-2.5 sm:grid-cols-3 lg:grid-cols-4">
          <a
            href="/admin/analytics"
            class="group rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100 transition hover:bg-brand-cyan-soft hover:ring-brand-cyan/25"
          >
            <span class="grid size-8 place-items-center rounded-xl bg-white text-brand-cyan-deep ring-1 ring-slate-200">
              <.icon name="hero-chart-bar" class="size-4" />
            </span>
            <p class="mt-2 text-sm font-bold text-brand-slate">Analytics</p>
            <p class="text-[11px] text-muted">Marketplace, funnel, money</p>
          </a>
          <a
            href="/admin/driving"
            class="group rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100 transition hover:bg-brand-cyan-soft hover:ring-brand-cyan/25"
          >
            <span class="grid size-8 place-items-center rounded-xl bg-white text-brand-cyan-deep ring-1 ring-slate-200">
              <.icon name="hero-truck" class="size-4" />
            </span>
            <p class="mt-2 text-sm font-bold text-brand-slate">Driving</p>
            <p class="text-[11px] text-muted">Drivers, vehicles, stages</p>
          </a>
          <a
            href="/admin/riding"
            class="group rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100 transition hover:bg-brand-cyan-soft hover:ring-brand-cyan/25"
          >
            <span class="grid size-8 place-items-center rounded-xl bg-white text-brand-cyan-deep ring-1 ring-slate-200">
              <.icon name="hero-user-group" class="size-4" />
            </span>
            <p class="mt-2 text-sm font-bold text-brand-slate">Riding</p>
            <p class="text-[11px] text-muted">Riders, bookings, PINs</p>
          </a>
          <a
            href="/admin/pricing"
            class="group rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100 transition hover:bg-brand-cyan-soft hover:ring-brand-cyan/25"
          >
            <span class="grid size-8 place-items-center rounded-xl bg-white text-brand-cyan-deep ring-1 ring-slate-200">
              <.icon name="hero-banknotes" class="size-4" />
            </span>
            <p class="mt-2 text-sm font-bold text-brand-slate">Pricing</p>
            <p class="text-[11px] text-muted">Fees and launch offers</p>
          </a>
          <a
            href="/admin/settings"
            class="group rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100 transition hover:bg-brand-cyan-soft hover:ring-brand-cyan/25"
          >
            <span class="grid size-8 place-items-center rounded-xl bg-white text-brand-cyan-deep ring-1 ring-slate-200">
              <.icon name="hero-cog-6-tooth" class="size-4" />
            </span>
            <p class="mt-2 text-sm font-bold text-brand-slate">Setting</p>
            <p class="text-[11px] text-muted">AI features and access</p>
          </a>
          <a
            href="/admin/integrations"
            class="group rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100 transition hover:bg-brand-cyan-soft hover:ring-brand-cyan/25"
          >
            <span class="grid size-8 place-items-center rounded-xl bg-white text-brand-cyan-deep ring-1 ring-slate-200">
              <.icon name="hero-link" class="size-4" />
            </span>
            <p class="mt-2 text-sm font-bold text-brand-slate">Integration</p>
            <p class="text-[11px] text-muted">SMS, payments, KYC, AI</p>
          </a>
          <a
            href="/admin/insights"
            class="group rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100 transition hover:bg-brand-cyan-soft hover:ring-brand-cyan/25"
          >
            <span class="grid size-8 place-items-center rounded-xl bg-white text-brand-cyan-deep ring-1 ring-slate-200">
              <.icon name="hero-sparkles" class="size-4" />
            </span>
            <p class="mt-2 text-sm font-bold text-brand-slate">AI operations</p>
            <p class="text-[11px] text-muted">Digests and dossiers</p>
          </a>
        </div>
      </section>

      <%!-- Needs attention ----------------------------------------------------%>
      <section :if={@flagged != []} class="rounded-3xl bg-rose-50/60 p-4 ring-1 ring-rose-100">
        <div class="flex items-center justify-between">
          <h2 class="font-display text-base font-bold text-rose-700">Needs attention</h2>
          <a
            href="/admin/insights"
            class="text-[11px] font-semibold text-rose-700 underline underline-offset-2"
          >
            Review in AI ops
          </a>
        </div>
        <div class="mt-2 space-y-1.5">
          <div
            :for={booking <- @flagged}
            class="flex items-center justify-between gap-2 rounded-xl bg-white px-3 py-2 text-xs ring-1 ring-rose-100"
          >
            <span class="truncate font-semibold text-brand-slate">
              {booking.traveler && booking.traveler.full_name}
            </span>
            <span class="text-muted">{booking.pin_attempts} PIN attempts</span>
            <span class="rounded-full bg-rose-100 px-2 py-0.5 text-[10px] font-bold text-rose-700">
              {if booking.ai_dispute_dossier, do: "dossier", else: "locked"}
            </span>
          </div>
        </div>
      </section>

      <%!-- Latest activity ----------------------------------------------------%>
      <div class="grid gap-4 lg:grid-cols-2">
        <section class="rounded-3xl bg-app-mist/60 p-4 ring-1 ring-slate-100">
          <h2 class="font-display text-sm font-bold text-brand-slate">Latest bookings</h2>
          <div class="mt-2 space-y-1.5">
            <p :if={@bookings == []} class="rounded-xl bg-white px-3 py-2.5 text-xs text-muted">
              No bookings yet.
            </p>
            <div
              :for={booking <- @bookings}
              class="rounded-xl bg-white px-3 py-2 text-xs ring-1 ring-slate-100"
            >
              <div class="flex items-center justify-between gap-2">
                <span class="truncate font-semibold text-brand-slate">
                  {booking.traveler && booking.traveler.full_name}
                </span>
                <span class="text-[10px] text-muted tabular-nums">
                  {AdminComponents.money(booking.traveler_fee_paid_kes)}
                </span>
              </div>
              <div class="mt-0.5 flex items-center justify-between gap-2">
                <span class="truncate text-[11px] text-muted">
                  {booking.trip && "#{booking.trip.origin_name} → #{booking.trip.destination_name}"}
                </span>
                <span class={AdminComponents.status_class(booking.status)}>
                  {AdminComponents.status_label(booking.status)}
                </span>
              </div>
            </div>
          </div>
        </section>

        <section class="rounded-3xl bg-app-mist/60 p-4 ring-1 ring-slate-100">
          <h2 class="font-display text-sm font-bold text-brand-slate">Latest stages</h2>
          <div class="mt-2 space-y-1.5">
            <p :if={@trips == []} class="rounded-xl bg-white px-3 py-2.5 text-xs text-muted">
              No stages listed yet.
            </p>
            <div
              :for={trip <- @trips}
              class="rounded-xl bg-white px-3 py-2 text-xs ring-1 ring-slate-100"
            >
              <div class="flex items-center justify-between gap-2">
                <span class="truncate font-semibold text-brand-slate">
                  {trip.driver && trip.driver.full_name}
                </span>
                <span class={AdminComponents.status_class(trip.status)}>
                  {AdminComponents.status_label(trip.status)}
                </span>
              </div>
              <p class="mt-0.5 truncate text-[11px] text-muted">
                {trip.origin_name} → {trip.destination_name} · {AdminComponents.short_time(
                  trip.departure_time
                )}
              </p>
            </div>
          </div>
        </section>
      </div>
    </AdminComponents.shell>
    """
  end
end
