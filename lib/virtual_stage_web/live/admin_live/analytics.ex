defmodule VirtualStageWeb.AdminLive.Analytics do
  @moduledoc """
  Platform analytics (`/admin/analytics`): a clean, windowed marketplace-health
  dashboard with six hero KPIs and six operational KPIs. Each metric compares
  against the previous equal window; admins can switch period without leaving
  the admin section.
  """

  use VirtualStageWeb, :live_view

  import VirtualStageWeb.AdminComponents, only: [money: 1]

  alias VirtualStage.Insights
  alias VirtualStageWeb.AdminComponents
  alias VirtualStageWeb.PreviewComponents, as: PC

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

  defp delta_class(%{delta_pp: delta_pp}) when is_number(delta_pp), do: delta_colour(delta_pp)
  defp delta_class(%{delta_pct: delta_pct}) when is_number(delta_pct), do: delta_colour(delta_pct)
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
          Six hero KPIs and six operational KPIs, compared against the previous equal window.
        </p>

        <AdminComponents.admin_links active={:analytics} />
        <AdminComponents.switch_view />

        <div class="mt-3 flex items-center justify-between text-[10px] text-white/35">
          <span>Admin console</span>
          <a href="/logout" class="font-semibold text-rose-300">Sign out</a>
        </div>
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
              <VirtualStageWeb.UiComponents.sparkline
                :if={Map.get(metric, :trend)}
                values={Map.get(metric, :trend)}
                class="text-brand-cyan-deep"
              />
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
              <p class={["text-[10px] font-semibold", delta_class(metric)]}>
                {delta_text(metric)}
              </p>
            </div>
          </div>
        </section>

        <section id="trend-review" class="rounded-3xl bg-white p-4 ring-1 ring-slate-100 sm:p-5">
          <div class="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2 class="font-display text-base font-bold text-brand-slate">Trend review</h2>
              <p class="mt-0.5 text-[11px] text-muted">
                {@kpis.range_label} · the four metrics that matter most
              </p>
            </div>
            <span class="rounded-full bg-app-mist px-2.5 py-1 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200">
              CEO view
            </span>
          </div>

          <div class="mt-3 grid gap-3 sm:grid-cols-2">
            <div :for={metric <- @kpis.hero} :if={Map.get(metric, :trend)}>
              <VirtualStageWeb.UiComponents.trend_chart
                values={metric.trend}
                label={metric.label}
                value={format_metric(metric)}
                delta={delta_text(metric)}
                delta_class={delta_class(metric)}
              />
            </div>
          </div>
        </section>
      </div>
    </div>
    """
  end
end
