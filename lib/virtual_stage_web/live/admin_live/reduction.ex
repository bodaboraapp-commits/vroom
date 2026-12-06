defmodule VirtualStageWeb.AdminLive.Reduction do
  @moduledoc """
  Admin CO₂ Reduction dashboard: platform climate impact, the greenest
  corridors, the emission baseline and the corporate/university ESG export.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Billing}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    climate = Admin.climate_stats()
    settings = Billing.get_settings()

    {:ok,
     socket
     |> assign(:page_title, "CO₂ Reduction")
     |> assign(:climate, climate)
     |> assign(:factor, settings.co2_factor_kg_per_km)
     |> assign(:esg_rows, Admin.esg_rows())}
  end

  def handle_event("export_esg_csv", _params, socket) do
    {:noreply, redirect(socket, to: "/admin/esg_report.csv")}
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:reduction}
      kicker="Admin · Sustainability"
      title="CO₂ Reduction"
      subtitle="Every completed shared ride becomes a measurable climate win. This is the platform ledger behind the Green Receipts."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">CO₂ avoided</p>
            <p class="font-display text-lg font-bold tabular-nums">{@climate.metric_tons}</p>
            <p class="text-[10px] text-white/45">metric tons</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Cars removed</p>
            <p class="font-display text-lg font-bold tabular-nums">{@climate.solo_cars_removed}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Trees</p>
            <p class="font-display text-lg font-bold tabular-nums">
              {@climate.trees_equivalent_label}
            </p>
            <p class="text-[10px] text-white/45">Karura eq.</p>
          </div>
        </div>
      </:aside>

      <%!-- Headline impact ----------------------------------------------------%>
      <section class="rounded-3xl bg-brand-cyan-soft/70 p-4 ring-1 ring-brand-cyan/30 sm:p-5">
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p class="inline-flex items-center gap-1.5 text-[11px] font-bold tracking-[0.14em] text-brand-cyan-deep uppercase">
              <.icon name="hero-leaf" class="size-3.5" /> Platform climate ledger
            </p>
            <h2 class="mt-1 font-display text-lg font-bold text-brand-slate">
              Total CO₂ avoided: {@climate.metric_tons} metric tons
            </h2>
            <p class="mt-1 text-xs leading-relaxed text-brand-slate/70">
              {@climate.solo_cars_removed} solo cars removed · {@climate.litres_saved} litres of petrol kept off rush-hour
              traffic · {@climate.trees_equivalent_label} Karura tree equivalents.
            </p>
          </div>
          <button
            type="button"
            id="export-esg-csv"
            phx-click="export_esg_csv"
            class="inline-flex min-h-10 items-center gap-1.5 rounded-full bg-brand-slate px-4 text-[11px] font-semibold text-white"
          >
            <.icon name="hero-arrow-up-tray" class="size-3.5" /> Export ESG CSV
          </button>
        </div>

        <div class="mt-4 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
          <div class="rounded-2xl bg-white p-3.5 ring-1 ring-brand-cyan/20">
            <p class="text-[11px] font-semibold text-muted">CO₂ avoided</p>
            <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
              {@climate.metric_tons}
            </p>
            <p class="text-[11px] text-muted">metric tons</p>
          </div>
          <div class="rounded-2xl bg-white p-3.5 ring-1 ring-brand-cyan/20">
            <p class="text-[11px] font-semibold text-muted">Solo cars removed</p>
            <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
              {@climate.solo_cars_removed}
            </p>
            <p class="text-[11px] text-muted">shared rides</p>
          </div>
          <div class="rounded-2xl bg-white p-3.5 ring-1 ring-brand-cyan/20">
            <p class="text-[11px] font-semibold text-muted">Fuel saved</p>
            <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
              {@climate.litres_saved}
            </p>
            <p class="text-[11px] text-muted">litres of petrol</p>
          </div>
          <div class="rounded-2xl bg-white p-3.5 ring-1 ring-brand-cyan/20">
            <p class="text-[11px] font-semibold text-muted">Karura tree eq.</p>
            <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
              {@climate.trees_equivalent_label}
            </p>
            <p class="text-[11px] text-muted">20 kg CO₂ = 1 tree</p>
          </div>
        </div>
      </section>

      <%!-- Greenest corridors -------------------------------------------------%>
      <section>
        <div class="flex items-center justify-between">
          <h2 class="font-display text-base font-bold text-brand-slate">Top 5 greenest corridors</h2>
          <span class="text-[11px] font-semibold text-muted">by avoided CO₂</span>
        </div>
        <div class="mt-3 space-y-1.5">
          <p
            :if={@climate.top_corridors == []}
            class="rounded-2xl bg-app-mist px-4 py-3 text-sm text-muted"
          >
            No completed shared rides yet — the first Green Receipt will open this leaderboard.
          </p>
          <div
            :for={{corridor, index} <- Enum.with_index(@climate.top_corridors, 1)}
            class="flex items-center gap-3 rounded-2xl bg-app-mist px-3.5 py-2.5 ring-1 ring-slate-100"
          >
            <span class="grid size-6 shrink-0 place-items-center rounded-full bg-white font-display text-[11px] font-bold text-brand-cyan-deep ring-1 ring-slate-200">
              {index}
            </span>
            <span class="min-w-0 flex-1 truncate text-sm font-semibold text-brand-slate">
              {corridor.name}
            </span>
            <span class="text-[11px] text-muted">{corridor.rides} rides</span>
            <span class="rounded-full bg-white px-2 py-0.5 text-[10px] font-bold text-brand-cyan-deep ring-1 ring-brand-cyan/20 tabular-nums">
              {AdminComponents.co2_label(corridor.co2_kg)}
            </span>
          </div>
        </div>
      </section>

      <%!-- Emission baseline + ESG -------------------------------------------%>
      <div class="grid gap-4 lg:grid-cols-2">
        <section class="rounded-3xl bg-app-mist/60 p-4 ring-1 ring-slate-100">
          <h2 class="font-display text-sm font-bold text-brand-slate">Emission baseline</h2>
          <p class="mt-1 text-[11px] leading-relaxed text-muted">
            Each completed booking uses <span class="font-semibold text-brand-slate">distance × seats × {@factor} kg/km</span>.
            The factor is the only tunable constant; edit it alongside stage fees.
          </p>
          <div class="mt-3 flex items-center justify-between rounded-2xl bg-white px-3.5 py-3 ring-1 ring-slate-100">
            <span class="text-xs font-semibold text-brand-slate">Current CO₂ factor</span>
            <span class="font-display text-base font-bold tabular-nums text-brand-cyan-deep">
              {@factor} kg/km
            </span>
          </div>
          <a
            href="/admin/pricing"
            class="mt-3 flex min-h-10 items-center justify-between rounded-2xl bg-white px-3.5 text-xs font-semibold text-brand-slate ring-1 ring-slate-100"
          >
            <span class="flex items-center gap-2">
              <.icon name="hero-banknotes" class="size-4 text-brand-cyan-deep" />
              Adjust baseline in Pricing
            </span>
            <.icon name="hero-chevron-right" class="size-3.5 text-slate-400" />
          </a>
        </section>

        <section class="rounded-3xl bg-app-mist/60 p-4 ring-1 ring-slate-100">
          <h2 class="font-display text-sm font-bold text-brand-slate">Corporate / university ESG</h2>
          <p class="mt-1 text-[11px] leading-relaxed text-muted">
            The CSV groups verified riders by their organisation domain. It contains
            aggregate counters only — no names, phone numbers or GPS.
          </p>
          <div class="mt-3 space-y-1.5">
            <p
              :if={@esg_rows == []}
              class="rounded-2xl bg-white px-3.5 py-2.5 text-xs text-muted ring-1 ring-slate-100"
            >
              No verified organisation domains with shared rides yet.
            </p>
            <div
              :for={row <- Enum.take(@esg_rows, 4)}
              class="flex items-center justify-between gap-2 rounded-2xl bg-white px-3.5 py-2 text-xs ring-1 ring-slate-100"
            >
              <span class="min-w-0 truncate font-semibold text-brand-slate">{row.org_domain}</span>
              <span class="text-muted">{row.shared_rides} rides</span>
              <span class="font-bold tabular-nums text-brand-cyan-deep">
                {AdminComponents.co2_label(row.co2_saved_kg)}
              </span>
            </div>
          </div>
          <button
            type="button"
            phx-click="export_esg_csv"
            class="mt-3 flex min-h-11 w-full items-center justify-center gap-2 rounded-full bg-brand-slate text-xs font-semibold text-white"
          >
            <.icon name="hero-arrow-up-tray" class="size-4" /> Download ESG report (CSV)
          </button>
        </section>
      </div>
    </AdminComponents.shell>
    """
  end
end
