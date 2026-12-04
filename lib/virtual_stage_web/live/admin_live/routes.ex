defmodule VirtualStageWeb.AdminLive.Routes do
  @moduledoc """
  Admin routes module: every route listed on the platform (the Vroom
  trips), with status filters and the supply snapshot drivers create in
  `DriverLive.CreateTrip`.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.Admin
  alias VirtualStageWeb.AdminComponents

  @filters [
    {:all, "All"},
    {:open, "Open"},
    {:full, "Full"},
    {:in_progress, "In progress"},
    {:completed, "Completed"},
    {:cancelled, "Cancelled"}
  ]

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Routes")
     |> assign(:stats, Admin.stage_stats())
     |> assign(:filter, :all)
     |> assign(:filters, @filters)
     |> assign(:query, "")
     |> assign(:page, 1)
     |> assign(:all_routes, Admin.stages(200, :all))
     |> assign_routes_page()}
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:query, query)
     |> assign(:page, 1)
     |> assign_routes_page()}
  end

  def handle_event("page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:page, page) |> assign_routes_page()}
  end

  def handle_event("filter", %{"status" => status}, socket) do
    filter =
      case Enum.find(@filters, fn {key, _label} -> Atom.to_string(key) == status end) do
        {key, _label} -> key
        nil -> :all
      end

    {:noreply,
     socket
     |> assign(:filter, filter)
     |> assign(:page, 1)
     |> assign(:all_routes, Admin.stages(200, filter))
     |> assign_routes_page()}
  end

  defp assign_routes_page(socket) do
    query = socket.assigns.query

    rows =
      Enum.filter(socket.assigns.all_routes, fn route ->
        AdminComponents.table_match?(query, [
          route.driver && route.driver.full_name,
          route.origin_name,
          route.destination_name,
          AdminComponents.status_label(route.status),
          route.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.page)

    assign(socket,
      routes: visible,
      page: page,
      total_pages: total_pages,
      total_routes: total,
      from: from,
      to: to
    )
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:routes}
      kicker="Admin · Routes"
      title="Routes"
      subtitle="Every route listed on the platform: who is driving, where it is going, departure time and seat state."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Total</p>
            <p class="font-display text-lg font-bold tabular-nums">{@stats.total}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Open</p>
            <p class="font-display text-lg font-bold tabular-nums">{@stats.open}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Completed</p>
            <p class="font-display text-lg font-bold tabular-nums">{@stats.completed}</p>
          </div>
        </div>
      </:aside>

      <section class="grid grid-cols-2 gap-2.5 sm:grid-cols-5">
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Total routes</p>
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
          <h2 class="font-display text-base font-bold text-brand-slate">Listed routes</h2>
          <div class="flex flex-wrap gap-1.5">
            <button
              :for={{key, label} <- @filters}
              type="button"
              phx-click="filter"
              phx-value-status={key}
              class={[
                "min-h-8 rounded-full px-3 text-[11px] font-semibold transition",
                @filter == key && "bg-brand-slate text-white",
                @filter != key &&
                  "bg-app-mist text-brand-slate ring-1 ring-slate-200 hover:bg-brand-cyan-soft"
              ]}
            >
              {label}
            </button>
          </div>
        </div>

        <div class="mt-3 flex flex-wrap items-center justify-between gap-2">
          <AdminComponents.table_search
            query={@query}
            placeholder="Search driver, route or status…"
            id="routes-search"
          />
          <p class="text-[11px] font-semibold text-muted">{@total_routes} route(s)</p>
        </div>

        <div id="routes-table" class="mt-3 overflow-x-auto rounded-2xl ring-1 ring-slate-100">
          <table class="w-full min-w-[640px] text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th scope="col" class="px-3 py-2 font-semibold">Driver</th>
                <th scope="col" class="px-3 py-2 font-semibold">Route</th>
                <th scope="col" class="px-3 py-2 font-semibold">Departure</th>
                <th scope="col" class="px-3 py-2 font-semibold">Seats</th>
                <th scope="col" class="px-3 py-2 font-semibold">Fuel share</th>
                <th scope="col" class="px-3 py-2 font-semibold">Flags</th>
                <th scope="col" class="px-3 py-2 font-semibold">Status</th>
                <th scope="col" class="px-3 py-2 font-semibold"></th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@routes == []}>
                <td colspan="8" class="px-3 py-6 text-center text-muted">
                  {if @query == "",
                    do: "No routes match this filter yet.",
                    else: "No routes match your search."}
                </td>
              </tr>
              <tr :for={route <- @routes} id={"admin-route-#{route.id}"}>
                <td class="px-3 py-2 font-semibold text-brand-slate">
                  {route.driver && route.driver.full_name}
                </td>
                <td class="px-3 py-2 text-muted">
                  {route.origin_name} → {route.destination_name}
                </td>
                <td class="px-3 py-2 whitespace-nowrap text-muted">
                  {AdminComponents.short_time(route.departure_time)}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {route.available_seats}/{route.total_seats}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {AdminComponents.money(route.fuel_share_price_kes)}
                </td>
                <td class="px-3 py-2">
                  <span
                    :if={route.women_only}
                    class="rounded-full bg-violet-50 px-2 py-0.5 text-[10px] font-bold text-violet-700"
                  >
                    Women only
                  </span>
                  <span :if={!route.women_only} class="text-[10px] text-muted">—</span>
                </td>
                <td class="px-3 py-2">
                  <span class={AdminComponents.status_class(route.status)}>
                    {AdminComponents.status_label(route.status)}
                  </span>
                </td>
                <td class="px-3 py-2 text-right">
                  <a
                    href={~p"/trip/#{route.id}"}
                    class="text-[11px] font-semibold text-brand-cyan-deep underline decoration-cyan-200 underline-offset-2"
                  >
                    View
                  </a>
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <AdminComponents.table_pagination
          page={@page}
          total_pages={@total_pages}
          total={@total_routes}
        />
      </section>
    </AdminComponents.shell>
    """
  end
end
