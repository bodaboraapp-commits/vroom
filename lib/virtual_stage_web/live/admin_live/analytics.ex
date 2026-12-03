defmodule VirtualStageWeb.AdminLive.Analytics do
  @moduledoc """
  Platform analytics (`/admin/analytics`): a windowed marketplace-health
  dashboard. Headline KPIs carry mini trend lines; full trend panels below give
  the CEO view with y-axis, zero baseline and date labels.

  Hero metrics compare against the previous equal window; admins switch periods
  without leaving the admin section.
  """

  use VirtualStageWeb, :live_view

  import VirtualStageWeb.AdminComponents, only: [money: 1]

  alias VirtualStage.Insights
  alias VirtualStageWeb.AdminComponents
  alias VirtualStageWeb.PreviewComponents, as: PC

  @ranges [{"7d", "7d"}, {"30d", "30d"}, {"90d", "90d"}, {"all", "All"}]
  @lower_is_better [:refund_rate, :incident_rate, :unmatched_demand_ratio, :median_time_to_match]

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Platform analytics")
     |> assign(:kpis, Insights.kpi_dashboard(:"30d"))}
  end

  def handle_event("set_range", %{"range" => range}, socket) do
    case Enum.find(Insights.kpi_ranges(), &(Atom.to_string(&1) == range)) do
      nil ->
        {:noreply, socket}

      range_atom ->
        {:noreply, assign(socket, :kpis, Insights.kpi_dashboard(range_atom))}
    end
  end

  defp ranges, do: @ranges

  defp format_metric(%{format: :money, value: value}), do: money(value)

  defp format_metric(%{format: :percent, value: value}), do: "#{value}%"

  defp format_metric(%{format: :multiple, value: value}) when is_number(value) do
    "#{:erlang.float_to_binary(value / 100, decimals: 1)}×"
  end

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

  defp axis_prefix(%{format: :money}), do: "KES "
  defp axis_prefix(_metric), do: ""

  defp axis_suffix(%{format: :kg}), do: " kg"
  defp axis_suffix(%{format: :percent}), do: "%"
  defp axis_suffix(%{format: :multiple}), do: "×"
  defp axis_suffix(_metric), do: ""

  defp delta_text(%{previous: nil}), do: "No comparison"

  defp delta_text(%{format: :multiple, delta_pp: delta_pp}) when is_number(delta_pp) do
    "#{signed(delta_pp)}× vs previous"
  end

  defp delta_text(%{format: format, delta_pp: delta_pp})
       when format in [:percent, :rate] and is_number(delta_pp) do
    "#{signed(delta_pp)} pp vs previous"
  end

  defp delta_text(%{delta_pct: delta_pct}) when is_number(delta_pct) do
    "#{signed(delta_pct)}% vs previous"
  end

  defp delta_text(_metric), do: "—"

  defp delta_class(%{key: key} = metric) do
    cond do
      is_number(Map.get(metric, :delta_pp)) -> delta_colour(Map.get(metric, :delta_pp), key)
      is_number(Map.get(metric, :delta_pct)) -> delta_colour(Map.get(metric, :delta_pct), key)
      true -> "text-slate-400"
    end
  end

  defp delta_colour(value, key) when value > 0 do
    if key in @lower_is_better, do: "text-rose-500", else: "text-emerald-600"
  end

  defp delta_colour(value, key) when value < 0 do
    if key in @lower_is_better, do: "text-emerald-600", else: "text-rose-500"
  end

  defp delta_colour(_value, _key), do: "text-slate-400"

  defp signed(value) when value > 0, do: "+#{value}"
  defp signed(value), do: "#{value}"

  # Additive totals (rides, money) read best as columns; a rate reads as a line;
  # a continuous quantity like CO2 reads as an area.
  defp chart_type(:completed_rides), do: :bar
  defp chart_type(:stage_fee_revenue), do: :bar
  defp chart_type(:seat_fill_rate), do: :line
  defp chart_type(:co2_saved_kg), do: :area
  defp chart_type(_metric), do: :line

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
          Six hero KPIs and six operational KPIs, compared against the previous equal window.
        </p>

        <AdminComponents.admin_links active={:analytics} />
        <AdminComponents.switch_view />

        <div class="mt-3 flex items-center justify-between text-[10px] text-white/35">
          <span>Admin console</span>
          <a href="/logout" class="font-semibold text-rose-300">Sign out</a>
        </div>
      </div>

      <div class="-mt-4 flex flex-1 flex-col gap-4 rounded-t-[32px] bg-app-mist px-4 pt-6 pb-8 lg:mx-0 lg:mt-0 lg:w-full lg:max-w-none lg:flex-1 lg:rounded-[28px] lg:bg-transparent lg:px-6 lg:py-5 xl:px-8">
        <header class="flex flex-wrap items-end justify-between gap-3">
          <div>
            <p class="text-[11px] font-semibold tracking-[0.16em] text-brand-cyan-deep uppercase">
              Marketplace analytics
            </p>
            <h1 class="mt-1 font-display text-xl font-extrabold tracking-tight text-brand-slate sm:text-2xl">
              Platform analytics
            </h1>
            <p class="mt-1 text-xs text-slate-500 sm:text-sm">
              {@kpis.range_label} · {@kpis.comparison_label}
            </p>
          </div>

          <div class="flex flex-wrap items-center gap-2">
            <span class="hidden items-center gap-1.5 rounded-full bg-white px-2.5 py-1 text-[11px] font-semibold text-emerald-700 ring-1 ring-slate-200 sm:inline-flex">
              <span class="size-1.5 rounded-full bg-emerald-500"></span> Live
            </span>
            <div class="inline-flex rounded-xl bg-white p-1 ring-1 ring-slate-200">
              <button
                :for={{range, label} <- ranges()}
                type="button"
                phx-click="set_range"
                phx-value-range={range}
                class={[
                  "min-h-8 rounded-lg px-3 text-[11px] font-semibold transition",
                  Atom.to_string(@kpis.range) == range && "bg-brand-slate text-white shadow-sm",
                  Atom.to_string(@kpis.range) != range &&
                    "text-slate-500 hover:bg-slate-50 hover:text-brand-slate"
                ]}
              >
                {label}
              </button>
            </div>
          </div>
        </header>

        <section
          id="kpi-dashboard"
          class="rounded-2xl border border-slate-200/70 bg-white p-4 shadow-sm sm:p-5"
        >
          <div class="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2 class="font-display text-base font-bold text-brand-slate">Marketplace health</h2>
              <p class="mt-0.5 text-xs text-slate-500">
                Six headline measures with mini trends. Deltas compare with the previous equal window.
              </p>
            </div>
            <span class="rounded-full bg-slate-50 px-2.5 py-1 text-[11px] font-semibold text-slate-500 ring-1 ring-slate-200">
              Windowed
            </span>
          </div>

          <div class="mt-4 grid grid-cols-2 gap-3 md:grid-cols-3 xl:grid-cols-6">
            <div
              :for={metric <- @kpis.hero}
              class="flex min-h-[134px] flex-col rounded-xl border border-slate-200/70 bg-white p-3.5"
            >
              <p class="text-[11px] font-semibold text-slate-500">{metric.label}</p>
              <p class="mt-1 font-display text-2xl leading-none font-extrabold tabular-nums text-brand-slate">
                {format_metric(metric)}
              </p>
              <p class={["mt-1 text-[11px] font-semibold", delta_class(metric)]}>
                {delta_text(metric)}
              </p>
              <VirtualStageWeb.UiComponents.sparkline
                :if={Map.get(metric, :trend)}
                values={Map.get(metric, :trend)}
                class="mt-auto h-9 text-brand-cyan-deep"
              />
            </div>
          </div>

          <div class="mt-4 border-t border-slate-100 pt-3.5">
            <p class="text-[11px] font-semibold tracking-[0.14em] text-slate-400 uppercase">
              Operations
            </p>
            <div class="mt-2.5 grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-6">
              <div
                :for={metric <- @kpis.secondary}
                class="rounded-xl bg-slate-50/80 p-3 ring-1 ring-slate-100"
              >
                <p class="text-[11px] font-semibold text-slate-500">{metric.label}</p>
                <p class="mt-0.5 font-display text-lg font-bold tabular-nums text-brand-slate">
                  {format_metric(metric)}
                </p>
                <p class={["mt-0.5 text-[10px] font-semibold", delta_class(metric)]}>
                  {delta_text(metric)}
                </p>
              </div>
            </div>
          </div>
        </section>

        <section
          id="trend-review"
          class="rounded-2xl border border-slate-200/70 bg-white p-4 shadow-sm sm:p-5"
        >
          <div class="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2 class="font-display text-base font-bold text-brand-slate">Trend review</h2>
              <p class="mt-0.5 text-xs text-slate-500">
                Daily, weekly or monthly buckets across the selected period — four metrics that matter most.
              </p>
            </div>
            <span class="rounded-full bg-slate-50 px-2.5 py-1 text-[11px] font-semibold text-slate-500 ring-1 ring-slate-200">
              CEO view
            </span>
          </div>

          <div class="mt-4 grid gap-3 lg:grid-cols-2">
            <div :for={metric <- @kpis.hero} :if={Map.get(metric, :trend)}>
              <VirtualStageWeb.UiComponents.trend_chart
                values={metric.trend}
                labels={Map.get(metric, :trend_labels, [])}
                type={chart_type(metric.key)}
                label={metric.label}
                value={format_metric(metric)}
                delta={delta_text(metric)}
                delta_class={delta_class(metric)}
                axis_prefix={axis_prefix(metric)}
                axis_suffix={axis_suffix(metric)}
              />
            </div>
          </div>
        </section>
      </div>
    </div>
    """
  end
end
