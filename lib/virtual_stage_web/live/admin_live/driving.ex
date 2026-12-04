defmodule VirtualStageWeb.AdminLive.Driving do
  @moduledoc "Admin driving side: drivers, vehicles and stages."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights}
  alias VirtualStageWeb.{AdminComponents, ViewModels}

  @stage_filters [
    {:all, "All"},
    {:open, "Open"},
    {:full, "Full"},
    {:in_progress, "In progress"},
    {:completed, "Completed"},
    {:cancelled, "Cancelled"}
  ]

  def mount(_params, _session, socket) do
    drivers = Admin.drivers_with_vehicles(20)

    {:ok,
     socket
     |> assign(:page_title, "Driving")
     |> assign(:drivers, drivers)
     |> assign(:trip_query, "")
     |> assign(:trip_filter, :all)
     |> assign(:trip_filters, @stage_filters)
     |> assign(:stats, Admin.stage_stats())
     |> assign(:trip_page, 1)
     |> assign(:all_trips, Admin.recent_trips(50))
     |> assign_trips_page()
     |> assign(:analytics, Insights.platform_analytics())}
  end

  def handle_event("filter", %{"status" => status}, socket) do
    filter =
      case Enum.find(@stage_filters, fn {key, _label} -> Atom.to_string(key) == status end) do
        {key, _label} -> key
        nil -> :all
      end

    {:noreply,
     socket |> assign(:trip_filter, filter) |> assign(:trip_page, 1) |> assign_trips_page()}
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:trip_query, query)
     |> assign(:trip_page, 1)
     |> assign_trips_page()}
  end

  def handle_event("page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:trip_page, page) |> assign_trips_page()}
  end

  defp assign_trips_page(socket) do
    query = socket.assigns.trip_query

    rows =
      socket.assigns.all_trips
      |> Enum.filter(fn trip ->
        socket.assigns.trip_filter == :all or trip.status == socket.assigns.trip_filter
      end)
      |> Enum.filter(fn trip ->
        AdminComponents.table_match?(query, [
          trip.driver && trip.driver.full_name,
          trip.origin_name,
          trip.destination_name,
          AdminComponents.status_label(trip.status),
          trip.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.trip_page)

    assign(socket,
      trips: visible,
      trip_page: page,
      trip_total_pages: total_pages,
      trip_total: total,
      trip_from: from,
      trip_to: to
    )
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:driving}
      kicker="Admin · Driving"
      title="Driving"
      subtitle="Driver supply: verification, vehicles and the stages currently listed on the platform."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Drivers</p>
            <p class="font-display text-lg font-bold tabular-nums">{@analytics.users.drivers}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Stages</p>
            <p class="font-display text-lg font-bold tabular-nums">{@analytics.supply.trips}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Seats</p>
            <p class="font-display text-lg font-bold tabular-nums">
              {@analytics.supply.seats_offered}
            </p>
          </div>
        </div>
      </:aside>

      <section>
        <div class="flex items-center justify-between">
          <h2 class="font-display text-base font-bold text-brand-slate">Drivers</h2>
          <span class="text-[11px] font-semibold text-muted">Latest {length(@drivers)}</span>
        </div>

        <p :if={@drivers == []} class="mt-3 rounded-2xl bg-app-mist px-4 py-3 text-sm text-muted">
          No drivers have signed up yet.
        </p>

        <div class="mt-3 space-y-2.5">
          <article
            :for={{driver, vehicle} <- @drivers}
            class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100"
          >
            <div class="flex items-start justify-between gap-3">
              <div class="flex min-w-0 items-center gap-2.5">
                <span class="grid size-9 shrink-0 place-items-center rounded-full bg-brand-slate font-display text-xs font-bold text-white">
                  {ViewModels.initials(driver.full_name)}
                </span>
                <div class="min-w-0">
                  <p class="truncate text-sm font-bold text-brand-slate">{driver.full_name}</p>
                  <p class="truncate text-[11px] text-muted">{driver.phone_number}</p>
                </div>
              </div>
              <div class="flex shrink-0 flex-wrap justify-end gap-1">
                <span class={[
                  "rounded-full px-2 py-0.5 text-[10px] font-bold",
                  (driver.kyc_status == :verified && "bg-emerald-50 text-emerald-700") ||
                    "bg-amber-50 text-amber-700"
                ]}>
                  {driver.kyc_status}
                </span>
                <span class={[
                  "rounded-full px-2 py-0.5 text-[10px] font-bold",
                  (driver.pochi_phone_number && "bg-brand-cyan-soft text-brand-cyan-deep") ||
                    "bg-white text-muted ring-1 ring-slate-200"
                ]}>
                  {if driver.pochi_phone_number, do: "Pochi set", else: "No Pochi"}
                </span>
              </div>
            </div>

            <div class="mt-2 flex flex-wrap items-center gap-x-4 gap-y-1 text-[11px] text-muted">
              <span>★ {driver.rating_avg} ({driver.rating_count})</span>
              <span>Member since {Calendar.strftime(driver.inserted_at, "%b %Y")}</span>
              <span :if={vehicle} class="font-semibold text-brand-slate">
                {vehicle.make_model} · {vehicle.license_plate} · {vehicle.color}
              </span>
              <span :if={is_nil(vehicle)} class="text-amber-600">No vehicle yet</span>
            </div>
          </article>
        </div>
      </section>

      <section class="grid grid-cols-2 gap-2.5 sm:grid-cols-5">
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Total stages</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
            {@stats.total}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Open</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-emerald-600">
            {@stats.open}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Full</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-amber-600">{@stats.full}</p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">In progress</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-cyan-deep">
            {@stats.in_progress}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Cancelled</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-rose-500">
            {@stats.cancelled}
          </p>
        </div>
      </section>

      <section>
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="font-display text-base font-bold text-brand-slate">Latest stages</h2>
          <div class="flex flex-wrap gap-1.5">
            <button
              :for={{key, label} <- @trip_filters}
              type="button"
              phx-click="filter"
              phx-value-status={key}
              class={[
                "min-h-8 rounded-full px-3 text-[11px] font-semibold transition",
                @trip_filter == key && "bg-brand-slate text-white",
                @trip_filter != key &&
                  "bg-app-mist text-brand-slate ring-1 ring-slate-200 hover:bg-brand-cyan-soft"
              ]}
            >
              {label}
            </button>
          </div>
        </div>
        <div class="mt-2 flex flex-wrap items-center justify-between gap-2">
          <AdminComponents.table_search
            query={@trip_query}
            placeholder="Search driver, route or status…"
            id="driving-table-search"
          />
          <p class="text-[11px] font-semibold text-muted">{@trip_total} stage(s)</p>
        </div>
        <div class="mt-3 overflow-hidden rounded-2xl ring-1 ring-slate-100">
          <table class="w-full text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th scope="col" class="px-3 py-2 font-semibold">Driver</th>
                <th scope="col" class="px-3 py-2 font-semibold">Route</th>
                <th scope="col" class="px-3 py-2 font-semibold">Departure</th>
                <th scope="col" class="px-3 py-2 font-semibold">Seats</th>
                <th scope="col" class="px-3 py-2 font-semibold">Status</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@trips == []}>
                <td colspan="5" class="px-3 py-4 text-center text-muted">
                  {cond do
                    @trip_query != "" -> "No stages match your search."
                    @trip_filter != :all -> "No stages match this filter."
                    true -> "No stages yet."
                  end}
                </td>
              </tr>
              <tr :for={trip <- @trips} id={"admin-driving-trip-#{trip.id}"}>
                <td class="px-3 py-2 font-semibold text-brand-slate">
                  {trip.driver && trip.driver.full_name}
                </td>
                <td class="px-3 py-2 text-muted">
                  {trip.origin_name} → {trip.destination_name}
                </td>
                <td class="px-3 py-2 text-muted">
                  {AdminComponents.short_time(trip.departure_time)}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {trip.available_seats}/{trip.total_seats}
                </td>
                <td class="px-3 py-2">
                  <span class={AdminComponents.status_class(trip.status)}>
                    {AdminComponents.status_label(trip.status)}
                  </span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <AdminComponents.table_pagination
          page={@trip_page}
          total_pages={@trip_total_pages}
          total={@trip_total}
        />
      </section>
    </AdminComponents.shell>
    """
  end
end
