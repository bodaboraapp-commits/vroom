defmodule VirtualStageWeb.AdminLive.Driving do
  @moduledoc "Admin driving side: drivers, vehicles and stages."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    drivers =
      Admin.drivers(20)
      |> Enum.map(fn driver -> {driver, Admin.vehicle_for(driver)} end)

    {:ok,
     socket
     |> assign(:page_title, "Driving")
     |> assign(:drivers, drivers)
     |> assign(:trips, Admin.recent_trips(8))
     |> assign(:analytics, Insights.platform_analytics())}
  end

  def handle_event("logout", _params, socket), do: {:noreply, redirect(socket, to: "/logout")}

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
                  {initials(driver.full_name)}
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

      <section>
        <div class="flex items-center justify-between">
          <h2 class="font-display text-base font-bold text-brand-slate">Latest stages</h2>
          <span class="text-[11px] font-semibold text-muted">{length(@trips)} most recent</span>
        </div>
        <div class="mt-3 overflow-hidden rounded-2xl ring-1 ring-slate-100">
          <table class="w-full text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th class="px-3 py-2 font-semibold">Driver</th>
                <th class="px-3 py-2 font-semibold">Route</th>
                <th class="px-3 py-2 font-semibold">Departure</th>
                <th class="px-3 py-2 font-semibold">Seats</th>
                <th class="px-3 py-2 font-semibold">Status</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@trips == []}>
                <td colspan="5" class="px-3 py-4 text-center text-muted">No stages yet.</td>
              </tr>
              <tr :for={trip <- @trips}>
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
      </section>
    </AdminComponents.shell>
    """
  end

  defp initials(nil), do: "VS"

  defp initials(name) do
    name
    |> String.split(" ", trim: true)
    |> Enum.take(2)
    |> Enum.map_join(&String.first/1)
    |> String.upcase()
  end
end
