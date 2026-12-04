defmodule VirtualStageWeb.AdminLive.Driving do
  @moduledoc "Admin driving side: drivers, vehicles and their latest stages in one table."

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
    drivers = Admin.drivers_with_vehicles(100)
    trips = Admin.recent_trips(300)

    {:ok,
     socket
     |> assign(:page_title, "Driving")
     |> assign(:trip_query, "")
     |> assign(:trip_filter, :all)
     |> assign(:trip_filters, @stage_filters)
     |> assign(:stats, Admin.stage_stats())
     |> assign(:trip_page, 1)
     |> assign(:all_driver_rows, build_driver_rows(drivers, trips))
     |> assign_driving_page()
     |> assign(:analytics, Insights.platform_analytics())}
  end

  def handle_event("filter", %{"status" => status}, socket) do
    filter =
      case Enum.find(@stage_filters, fn {key, _label} -> Atom.to_string(key) == status end) do
        {key, _label} -> key
        nil -> :all
      end

    {:noreply,
     socket |> assign(:trip_filter, filter) |> assign(:trip_page, 1) |> assign_driving_page()}
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:trip_query, query)
     |> assign(:trip_page, 1)
     |> assign_driving_page()}
  end

  def handle_event("page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:trip_page, page) |> assign_driving_page()}
  end

  defp assign_driving_page(socket) do
    query = socket.assigns.trip_query

    rows =
      socket.assigns.all_driver_rows
      |> Enum.filter(fn row ->
        socket.assigns.trip_filter == :all or
          (row.trip && row.trip.status == socket.assigns.trip_filter)
      end)
      |> Enum.filter(fn row ->
        AdminComponents.table_match?(query, [
          row.driver.full_name,
          row.driver.phone_number,
          row.vehicle && row.vehicle.make_model,
          row.vehicle && row.vehicle.license_plate,
          row.vehicle && row.vehicle.color,
          row.trip && row.trip.origin_name,
          row.trip && row.trip.destination_name,
          row.trip && AdminComponents.status_label(row.trip.status),
          row.driver.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.trip_page)

    assign(socket,
      driver_rows: visible,
      trip_page: page,
      trip_total_pages: total_pages,
      trip_total: total,
      trip_from: from,
      trip_to: to
    )
  end

  defp build_driver_rows(drivers, trips) do
    trips_by_driver = Enum.group_by(trips, & &1.driver_id)

    drivers
    |> Enum.map(fn {driver, vehicle} ->
      %{
        driver: driver,
        vehicle: vehicle,
        trip: List.first(Map.get(trips_by_driver, driver.id, []))
      }
    end)
    |> Enum.sort_by(
      fn row -> if row.trip, do: DateTime.to_unix(row.trip.inserted_at), else: 0 end,
      :desc
    )
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:driving}
      kicker="Admin · Driving"
      title="Driving"
      subtitle="Driver supply, vehicles and latest listed stages in one table."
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
          <h2 class="font-display text-base font-bold text-brand-slate">Drivers &amp; stages</h2>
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
            placeholder="Search driver, vehicle, route or status…"
            id="driving-table-search"
          />
          <p class="text-[11px] font-semibold text-muted">{@trip_total} driver(s)</p>
        </div>

        <div class="mt-3 overflow-x-auto rounded-2xl ring-1 ring-slate-100">
          <table class="w-full min-w-[980px] text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th scope="col" class="px-3 py-2 font-semibold">Driver</th>
                <th scope="col" class="px-3 py-2 font-semibold">Vehicle</th>
                <th scope="col" class="px-3 py-2 font-semibold">Rating</th>
                <th scope="col" class="px-3 py-2 font-semibold">Verification</th>
                <th scope="col" class="px-3 py-2 font-semibold">Latest route</th>
                <th scope="col" class="px-3 py-2 font-semibold">Departure</th>
                <th scope="col" class="px-3 py-2 font-semibold">Seats</th>
                <th scope="col" class="px-3 py-2 font-semibold">Status</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@driver_rows == []}>
                <td colspan="8" class="px-3 py-4 text-center text-muted">
                  {cond do
                    @trip_query != "" -> "No drivers match your search."
                    @trip_filter != :all -> "No drivers match this filter."
                    true -> "No drivers have signed up yet."
                  end}
                </td>
              </tr>
              <tr :for={row <- @driver_rows} id={"admin-driver-#{row.driver.id}"}>
                <td class="px-3 py-2">
                  <div class="flex min-w-0 items-center gap-2.5">
                    <span class="grid size-8 shrink-0 place-items-center rounded-full bg-brand-slate font-display text-[10px] font-bold text-white">
                      {ViewModels.initials(row.driver.full_name)}
                    </span>
                    <div class="min-w-0">
                      <p class="truncate font-semibold text-brand-slate">{row.driver.full_name}</p>
                      <p class="truncate text-[11px] text-muted">{row.driver.phone_number}</p>
                    </div>
                  </div>
                </td>
                <td class="px-3 py-2 text-muted">
                  <span :if={row.vehicle}>
                    <span class="font-semibold text-brand-slate">{row.vehicle.make_model}</span>
                    · {row.vehicle.license_plate} · {row.vehicle.color}
                  </span>
                  <span :if={is_nil(row.vehicle)} class="font-semibold text-amber-600">
                    No vehicle yet
                  </span>
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  ★ {row.driver.rating_avg} ({row.driver.rating_count})
                </td>
                <td class="px-3 py-2">
                  <span class={[
                    "rounded-full px-2 py-0.5 text-[10px] font-bold",
                    (row.driver.kyc_status == :verified && "bg-emerald-50 text-emerald-700") ||
                      "bg-amber-50 text-amber-700"
                  ]}>
                    {row.driver.kyc_status}
                  </span>
                  <span class={[
                    "ml-1 rounded-full px-2 py-0.5 text-[10px] font-bold",
                    (row.driver.pochi_phone_number && "bg-brand-cyan-soft text-brand-cyan-deep") ||
                      "bg-white text-muted ring-1 ring-slate-200"
                  ]}>
                    {if row.driver.pochi_phone_number, do: "Pochi", else: "No Pochi"}
                  </span>
                </td>
                <td class="px-3 py-2 text-muted">
                  {if row.trip,
                    do: "#{row.trip.origin_name} → #{row.trip.destination_name}",
                    else: "—"}
                </td>
                <td class="px-3 py-2 text-muted">
                  {if row.trip, do: AdminComponents.short_time(row.trip.departure_time), else: "—"}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {if row.trip,
                    do: "#{row.trip.available_seats}/#{row.trip.total_seats}",
                    else: "—"}
                </td>
                <td class="px-3 py-2">
                  <span :if={row.trip} class={AdminComponents.status_class(row.trip.status)}>
                    {AdminComponents.status_label(row.trip.status)}
                  </span>
                  <span
                    :if={is_nil(row.trip)}
                    class="rounded-full bg-slate-100 px-2 py-0.5 text-[10px] font-bold text-slate-500"
                  >
                    No stage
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
