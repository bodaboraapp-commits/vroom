defmodule VirtualStageWeb.AdminLive.Analytics do
  @moduledoc """
  Platform analytics (`/admin/analytics`): marketplace size, supply vs demand,
  the booking funnel, stage-fee money and trust signals — plus the rider/driver
  view switch so admins can drop into the app and come back without losing the
  admin section.
  """

  use VirtualStageWeb, :live_view

  import VirtualStageWeb.AdminComponents, only: [money: 1]

  alias VirtualStage.Insights
  alias VirtualStageWeb.AdminComponents
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    analytics = Insights.platform_analytics()

    {:ok,
     socket
     |> assign(:page_title, "Platform analytics")
     |> assign(:analytics, analytics)
     |> assign(:kpis, Insights.kpi_dashboard(:"30d"))
     |> assign(:activity_max, activity_max(analytics.activity))}
  end

  def handle_event("set_range", %{"range" => range}, socket) do
    case Enum.find(Insights.kpi_ranges(), &(Atom.to_string(&1) == range)) do
      nil ->
        {:noreply, socket}

      range_atom ->
        {:noreply, assign(socket, :kpis, Insights.kpi_dashboard(range_atom))}
    end
  end

  defp activity_max(activity) do
    activity
    |> Enum.flat_map(&[&1.bookings, &1.trips, &1.users])
    |> Enum.max(fn -> 1 end)
    |> max(1)
  end

  defp bar_height(count, max), do: max(round(count / max * 56), if(count > 0, do: 3, else: 1))

  defp rating(nil), do: "—"
  defp rating(value) when is_number(value), do: :erlang.float_to_binary(value / 1, decimals: 1)

  defp format_metric(%{format: :money, value: value}), do: money(value)

  defp format_metric(%{format: :percent, value: value}), do: "#{value}%"

  defp format_metric(%{format: :kg, value: %Decimal{} = value}) do
    "#{Decimal.round(value, 1)} kg"
  end

  defp format_metric(%{format: :kg, value: value}) when is_number(value) do
    "#{Float.round(value / 1, 1)} kg"
  end

  defp format_metric(%{format: :minutes, value: nil}), do: "—"

  defp format_metric(%{format: :minutes, value: value}) when is_number(value) do
    "#{Float.round(value / 1, 1)} min"
  end

  defp format_metric(%{format: :rate, value: value}) when is_number(value) do
    :erlang.float_to_binary(value / 1, decimals: 2)
  end

  defp format_metric(%{format: :number, value: value}), do: to_string(value)

  defp delta_text(%{previous: nil}), do: "—"

  defp delta_text(%{format: format, delta_pp: delta_pp})
       when format in [:percent, :rate] and is_number(delta_pp) do
    "#{signed(delta_pp)} pp vs previous"
  end

  defp delta_text(%{delta_pct: delta_pct}) when is_number(delta_pct) do
    "#{signed(delta_pct)}% vs previous"
  end

  defp delta_text(_metric), do: "—"

  defp delta_class(%{delta_pp: delta_pp}) when is_number(delta_pp) do
    delta_colour(delta_pp)
  end

  defp delta_class(%{delta_pct: delta_pct}) when is_number(delta_pct) do
    delta_colour(delta_pct)
  end

  defp delta_class(_metric), do: "text-muted"

  defp delta_colour(value) when value > 0, do: "text-emerald-600"
  defp delta_colour(value) when value < 0, do: "text-rose-500"
  defp delta_colour(_value), do: "text-muted"

  defp signed(value) when value > 0, do: "+#{value}"
  defp signed(value), do: "#{value}"

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:mx-0 lg:min-h-[calc(100dvh-4rem)] lg:max-w-none lg:flex-1 lg:bg-transparent lg:p-4 xl:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />

      <div class="rounded-b-[32px] bg-brand-slate px-6 pt-6 pb-8 text-white shadow-sm lg:hidden">
        <PC.status_bar />
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
              Admin · Analytics
            </p>
            <h1 class="mt-1 font-display text-2xl font-extrabold">Platform analytics</h1>
          </div>
          <span class="rounded-full bg-white/15 px-3 py-2 text-xs font-semibold">Live</span>
        </div>

        <p class="mt-2 text-sm text-white/70">
          Marketplace health across users, supply, demand, bookings and stage fees.
        </p>

        <AdminComponents.admin_links active={:analytics} />

        <div class="mt-4 grid grid-cols-3 gap-2">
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
              {money(@analytics.money.total_fees)}
            </p>
          </div>
        </div>

        <AdminComponents.switch_view />

        <div class="mt-3 flex items-center justify-between text-[10px] text-white/35">
          <span>Admin console</span>
          <a href="/logout" class="font-semibold text-rose-300">Sign out</a>
        </div>

        <p class="mt-3 text-[10px] leading-relaxed text-white/35">
          Updated {Calendar.strftime(@analytics.generated_at, "%d %b · %H:%M")} UTC.
          Numbers come straight from the production tables.
        </p>
      </div>

      <div class="-mt-4 flex flex-1 flex-col gap-5 rounded-t-[32px] bg-white px-5 pt-6 pb-8 lg:mx-0 lg:mt-0 lg:w-full lg:max-w-none lg:flex-1 lg:rounded-[28px] lg:px-6 lg:py-7 lg:shadow-lg xl:px-8">

        <section id="kpi-dashboard" class="rounded-3xl bg-white p-4 ring-1 ring-slate-100 sm:p-5">
          <div class="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2 class="font-display text-base font-bold text-brand-slate">Marketplace health</h2>
              <p class="mt-0.5 text-[11px] text-muted">
                {@kpis.range_label} · {@kpis.comparison_label}
              </p>
            </div>
            <div class="flex flex-wrap gap-1.5">
              <button
                :for={{range, label} <- [{"7d", "7d"}, {"30d", "30d"}, {"90d", "90d"}, {"all", "All"}]}
                type="button"
                phx-click="set_range"
                phx-value-range={range}
                class={[
                  "min-h-8 rounded-full px-3 text-[11px] font-semibold transition",
                  Atom.to_string(@kpis.range) == range && "bg-brand-slate text-white",
                  Atom.to_string(@kpis.range) != range &&
                    "bg-app-mist text-brand-slate ring-1 ring-slate-200 hover:bg-brand-cyan-soft"
                ]}
              >
                {label}
              </button>
            </div>
          </div>

          <div class="mt-3 grid grid-cols-2 gap-2.5 sm:grid-cols-3">
            <div
              :for={metric <- @kpis.hero}
              class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100"
            >
              <p class="text-[11px] font-semibold text-muted">{metric.label}</p>
              <p class="mt-0.5 font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {format_metric(metric)}
              </p>
              <p class={["mt-0.5 text-[11px] font-semibold", delta_class(metric)]}>
                {delta_text(metric)}
              </p>
            </div>
          </div>

          <div class="mt-3 grid grid-cols-2 gap-2 sm:grid-cols-3 lg:grid-cols-6">
            <div
              :for={metric <- @kpis.secondary}
              class="rounded-xl bg-app-mist/70 p-2.5 ring-1 ring-slate-100"
            >
              <p class="text-[10px] font-semibold text-muted">{metric.label}</p>
              <p class="font-display text-base font-bold tabular-nums text-brand-slate">
                {format_metric(metric)}
              </p>
              <p class={["text-[10px] font-semibold", delta_class(metric)]}>{delta_text(metric)}</p>
            </div>
          </div>
        </section>

        <%!-- Marketplace ------------------------------------------------------%>
        <section>
          <div class="flex items-center justify-between">
            <h2 class="font-display text-base font-bold text-brand-slate">Marketplace</h2>
            <span class="text-[11px] font-semibold text-muted">All time</span>
          </div>
          <div class="mt-3 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Total users</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.users.total}
              </p>
              <p class="mt-0.5 text-[11px] text-brand-cyan-deep">
                +{@analytics.users.new_7d} this week
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">KYC verified</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.users.verified}
              </p>
              <p class="mt-0.5 text-[11px] text-muted">
                {@analytics.users.pending_kyc} pending
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Ready drivers</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.users.drivers}
              </p>
              <p class="mt-0.5 text-[11px] text-muted">verified + Pochi</p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Admins</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.users.admins}
              </p>
              <p class="mt-0.5 text-[11px] text-muted">platform operators</p>
            </div>
          </div>
        </section>

        <%!-- Supply & demand --------------------------------------------------%>
        <section class="rounded-3xl bg-app-mist/60 p-4 ring-1 ring-slate-100 sm:p-5">
          <div class="flex flex-wrap items-center justify-between gap-2">
            <h2 class="font-display text-base font-bold text-brand-slate">Supply &amp; demand</h2>
            <span class="rounded-full bg-white px-2.5 py-1 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200">
              {@analytics.demand.unmatched} unmatched rider searches
            </span>
          </div>

          <div class="mt-3 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
            <div class="rounded-2xl bg-white p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Stages listed</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.supply.trips}
              </p>
            </div>
            <div class="rounded-2xl bg-white p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Upcoming</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.supply.upcoming}
              </p>
            </div>
            <div class="rounded-2xl bg-white p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Seats offered</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.supply.seats_offered}
              </p>
              <p class="mt-0.5 text-[11px] text-muted">
                {@analytics.supply.fill_rate}% filled
              </p>
            </div>
            <div class="rounded-2xl bg-white p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Women-only</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.supply.women_only}
              </p>
              <p class="mt-0.5 text-[11px] text-muted">stages</p>
            </div>
          </div>

          <div class="mt-4">
            <p class="text-[11px] font-semibold tracking-[0.12em] text-muted uppercase">
              Top demand routes today
            </p>
            <div class="mt-2 space-y-1.5">
              <p
                :if={@analytics.demand.top_routes == []}
                class="rounded-xl bg-white px-3 py-2.5 text-xs text-muted ring-1 ring-slate-100"
              >
                No unmatched searches or open stages on the routes yet today.
              </p>
              <div
                :for={route <- @analytics.demand.top_routes}
                class="flex items-center gap-3 rounded-xl bg-white px-3 py-2 ring-1 ring-slate-100"
              >
                <span class="min-w-0 flex-1 truncate text-xs font-semibold text-brand-slate">
                  {route.name}
                </span>
                <span class="text-[11px] text-muted tabular-nums">
                  {route.demand} demand · {route.supply} supply
                </span>
                <span class={[
                  "rounded-full px-2 py-0.5 text-[10px] font-bold tabular-nums",
                  (route.gap > 0 && "bg-rose-50 text-rose-600") || "bg-emerald-50 text-emerald-700"
                ]}>
                  gap {route.gap}
                </span>
              </div>
            </div>
          </div>
        </section>

        <%!-- Booking funnel ---------------------------------------------------%>
        <section>
          <div class="flex flex-wrap items-center justify-between gap-2">
            <h2 class="font-display text-base font-bold text-brand-slate">Booking funnel</h2>
            <span class="text-[11px] font-semibold text-muted">
              {@analytics.bookings.total} bookings · {@analytics.bookings.seats_booked} seats
            </span>
          </div>
          <div class="mt-3 grid grid-cols-2 gap-2.5 sm:grid-cols-3">
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Awaiting payment</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.bookings.pending_payment}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Awaiting driver</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.bookings.pending_driver}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Active rides</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.bookings.active}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Completed</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.bookings.completed}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Acceptance rate</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.bookings.acceptance_rate}%
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Completion rate</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.bookings.completion_rate}%
              </p>
            </div>
          </div>
          <p class="mt-2 text-[11px] text-muted">
            Declined {@analytics.bookings.declined} · cancelled {@analytics.bookings.cancelled} · auto-refunded on decline/timeout.
          </p>
        </section>

        <%!-- Money ------------------------------------------------------------%>
        <section id="platform-money">
          <div class="flex flex-wrap items-center justify-between gap-2">
            <h2 class="font-display text-base font-bold text-brand-slate">Stage-fee money</h2>
            <span class="rounded-full bg-brand-cyan-soft px-2.5 py-1 text-[11px] font-semibold text-brand-cyan-deep">
              Zero escrow
            </span>
          </div>
          <div class="mt-3 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
            <div class="rounded-2xl bg-callout-navy p-3.5 text-white">
              <p class="text-[11px] font-semibold text-white/50">Total fees</p>
              <p class="font-display text-lg font-extrabold tabular-nums">
                {money(@analytics.money.total_fees)}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Traveler fees</p>
              <p class="font-display text-lg font-extrabold tabular-nums text-brand-slate">
                {money(@analytics.money.traveler_fees)}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Driver fees</p>
              <p class="font-display text-lg font-extrabold tabular-nums text-brand-slate">
                {money(@analytics.money.driver_fees)}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Refunds</p>
              <p class="font-display text-lg font-extrabold tabular-nums text-brand-slate">
                {money(@analytics.money.refunds)}
              </p>
            </div>
          </div>
          <div class="mt-2 flex flex-wrap items-center justify-between gap-2 rounded-2xl bg-app-mist/60 px-3.5 py-2.5 text-[11px] text-muted ring-1 ring-slate-100">
            <span>{money(@analytics.money.wallet_balances)} rider wallets · {money(
              @analytics.money.topups
            )} M-Pesa top-ups</span>
            <span>Fuel share stays on Lipa na Pochi — the platform only earns stage fees.</span>
          </div>
        </section>

        <%!-- Trust ------------------------------------------------------------%>
        <section>
          <h2 class="font-display text-base font-bold text-brand-slate">Trust &amp; safety</h2>
          <div class="mt-3 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Flagged bookings</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.safety.flagged}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">PIN locked</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.safety.pin_locked}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Reviews</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {@analytics.safety.reviews}
              </p>
            </div>
            <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
              <p class="text-[11px] font-semibold text-muted">Avg rating</p>
              <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
                {rating(@analytics.safety.avg_rating)}
              </p>
            </div>
          </div>
        </section>

        <%!-- Activity ---------------------------------------------------------%>
        <section>
          <h2 class="font-display text-base font-bold text-brand-slate">Last 7 days</h2>
          <div class="mt-3 flex items-end justify-between gap-2 rounded-2xl bg-app-mist/60 p-4 ring-1 ring-slate-100">
            <div :for={day <- @analytics.activity} class="flex flex-1 flex-col items-center gap-1">
              <div class="flex h-16 items-end gap-0.5">
                <div
                  class="w-1.5 rounded-t bg-brand-cyan"
                  style={"height: #{bar_height(day.bookings, @activity_max)}px"}
                  title={"#{day.bookings} bookings"}
                >
                </div>
                <div
                  class="w-1.5 rounded-t bg-brand-slate/70"
                  style={"height: #{bar_height(day.trips, @activity_max)}px"}
                  title={"#{day.trips} stages"}
                >
                </div>
                <div
                  class="w-1.5 rounded-t bg-slate-300"
                  style={"height: #{bar_height(day.users, @activity_max)}px"}
                  title={"#{day.users} new users"}
                >
                </div>
              </div>
              <p class="text-[10px] font-semibold text-muted">{day.label}</p>
              <p class="text-[10px] font-bold tabular-nums text-brand-slate">{day.bookings}</p>
            </div>
          </div>
          <div class="mt-2 flex flex-wrap items-center gap-3 text-[10px] text-muted">
            <span class="flex items-center gap-1"><span class="size-2 rounded-full bg-brand-cyan"></span>
            bookings</span>
            <span class="flex items-center gap-1"><span class="size-2 rounded-full bg-brand-slate/70"></span>
            stages</span>
            <span class="flex items-center gap-1"><span class="size-2 rounded-full bg-slate-300"></span>
            new users</span>
          </div>
        </section>
      </div>
    </div>
    """
  end
end
