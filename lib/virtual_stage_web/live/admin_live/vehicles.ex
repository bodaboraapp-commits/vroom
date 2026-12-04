defmodule VirtualStageWeb.AdminLive.Vehicles do
  @moduledoc "Admin vehicles board: every car linked to a verified driver."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    vehicles = Admin.vehicles(100)

    {:ok,
     socket
     |> assign(:page_title, "Vehicles")
     |> assign(:all_vehicles, vehicles)
     |> assign(:vehicle_query, "")
     |> assign(:vehicle_page, 1)
     |> assign(:vehicle_kpis, vehicle_kpis(vehicles))
     |> assign(:listed_vehicles, listed_vehicles())
     |> assign_payments_page()
     |> assign_form_defaults()
     |> assign(:analytics, Insights.platform_analytics())}
  end

  def handle_event("new_vehicle", _params, socket) do
    {:noreply,
     assign(socket,
       form_mode: :vehicle,
       form_error: nil,
       form:
         to_form(
           %{
             "driver_id" => "",
             "make_model" => "",
             "license_plate" => "",
             "color" => "",
             "max_seats" => "4"
           },
           as: :vehicle
         )
     )}
  end

  def handle_event("create_vehicle", %{"vehicle" => params}, socket) do
    case Admin.create_vehicle(params) do
      {:ok, vehicle} ->
        {:noreply,
         socket
         |> refresh_vehicles()
         |> close_form()
         |> put_flash(
           :info,
           "#{vehicle.make_model} saved to the fleet. Publish a stage to make it visible to riders."
         )}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:form, to_form(params, as: :vehicle))
         |> assign(:form_error, form_error_message(reason))}
    end
  end

  def handle_event("close_form", _params, socket), do: {:noreply, close_form(socket)}

  def handle_event("vehicle_search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:vehicle_query, query)
     |> assign(:vehicle_page, 1)
     |> assign_payments_page()}
  end

  def handle_event("vehicle_page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:vehicle_page, page) |> assign_payments_page()}
  end

  defp assign_payments_page(socket) do
    query = socket.assigns.vehicle_query

    rows =
      Enum.filter(socket.assigns.all_vehicles, fn vehicle ->
        AdminComponents.table_match?(query, [
          vehicle.driver && vehicle.driver.full_name,
          vehicle.driver && vehicle.driver.phone_number,
          vehicle.make_model,
          vehicle.license_plate,
          vehicle.color,
          vehicle.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.vehicle_page)

    assign(socket,
      vehicle_rows: visible,
      vehicle_page: page,
      vehicle_total_pages: total_pages,
      vehicle_total: total,
      vehicle_from: from,
      vehicle_to: to
    )
  end

  defp listed_vehicles do
    now = DateTime.utc_now()

    VirtualStage.Admin.recent_trips(300)
    |> Enum.filter(fn trip ->
      trip.status in [:open, :full] and DateTime.compare(trip.departure_time, now) == :gt
    end)
    |> Map.new(fn trip -> {trip.vehicle_id, trip} end)
  end

  defp vehicle_kpis(vehicles) do
    %{
      total: length(vehicles),
      verified: Enum.count(vehicles, & &1.ai_verified_plate),
      pending: Enum.count(vehicles, &(!&1.ai_verified_plate)),
      seats: Enum.reduce(vehicles, 0, &(&1.max_seats + &2))
    }
  end

  defp refresh_vehicles(socket) do
    vehicles = Admin.vehicles(100)

    socket
    |> assign(:all_vehicles, vehicles)
    |> assign(:vehicle_kpis, vehicle_kpis(vehicles))
    |> assign(:listed_vehicles, listed_vehicles())
    |> assign(:vehicle_page, 1)
    |> assign_payments_page()
    |> assign_form_defaults()
    |> assign(:analytics, Insights.platform_analytics())
  end

  defp assign_form_defaults(socket) do
    vehicle_drivers =
      Admin.drivers_with_vehicles(100)
      |> Enum.filter(fn {_driver, vehicle} -> is_nil(vehicle) end)
      |> Enum.map(fn {driver, _vehicle} ->
        {driver.full_name <> " · " <> driver.phone_number, driver.id}
      end)

    assign(socket,
      vehicle_drivers: vehicle_drivers,
      form_mode: Map.get(socket.assigns, :form_mode),
      form_error: Map.get(socket.assigns, :form_error),
      form: Map.get(socket.assigns, :form) || to_form(%{}, as: :vehicle)
    )
  end

  defp close_form(socket) do
    assign(socket,
      form_mode: nil,
      form_error: nil,
      form: to_form(%{}, as: :vehicle)
    )
  end

  defp form_error_message(:unknown_driver), do: "Choose a valid driver."
  defp form_error_message(:driver_required), do: "Choose a driver."
  defp form_error_message(:kyc_required), do: "That driver's KYC is not verified."
  defp form_error_message(:no_vehicle), do: "That driver already has a vehicle."

  defp form_error_message(%Ecto.Changeset{} = changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {message, _opts} -> message end)
    |> Enum.map(fn {field, messages} -> "#{field} #{Enum.join(messages, ", ")}" end)
    |> Enum.take(2)
    |> Enum.join(". ")
  end

  defp form_error_message(_reason), do: "Check the fields and try again."

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:vehicles}
      kicker="Admin · Vehicles"
      title="Vehicles"
      subtitle="Every car linked to a verified driver, with its plate, seats and AI check."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Vehicles</p>
            <p class="font-display text-lg font-bold tabular-nums">{@vehicle_kpis.total}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Verified</p>
            <p class="font-display text-lg font-bold tabular-nums text-brand-cyan">
              {@vehicle_kpis.verified}
            </p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Seats</p>
            <p class="font-display text-lg font-bold tabular-nums">{@vehicle_kpis.seats}</p>
          </div>
        </div>
      </:aside>

      <section class="grid grid-cols-2 gap-2.5 sm:grid-cols-4">
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Total vehicles</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
            {@vehicle_kpis.total}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">AI verified</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-emerald-600">
            {@vehicle_kpis.verified}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Pending checks</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-amber-600">
            {@vehicle_kpis.pending}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Seats offered</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-cyan-deep">
            {@vehicle_kpis.seats}
          </p>
        </div>
      </section>

      <section>
        <div class="flex flex-wrap items-center justify-between gap-2">
          <div class="flex flex-wrap items-center gap-2">
            <h2 class="font-display text-base font-bold text-brand-slate">Vehicles</h2>
            <button
              type="button"
              id="add-vehicle-button"
              phx-click="new_vehicle"
              class="inline-flex min-h-8 items-center gap-1.5 rounded-xl bg-brand-slate px-3 text-[11px] font-semibold text-white shadow-sm transition hover:bg-brand-slate/90"
            >
              <.icon name="hero-plus" class="size-3.5" /> Add vehicle
            </button>
            <AdminComponents.table_search
              query={@vehicle_query}
              placeholder="Search driver, vehicle, plate or colour…"
              id="vehicles-table-search"
              event="vehicle_search"
            />
          </div>
        </div>

        <div class="mt-3 overflow-x-auto rounded-2xl ring-1 ring-slate-100">
          <table id="admin-vehicles-table" class="w-full min-w-[860px] text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th scope="col" class="px-3 py-2 font-semibold">Driver</th>
                <th scope="col" class="px-3 py-2 font-semibold">Vehicle</th>
                <th scope="col" class="px-3 py-2 font-semibold">Plate</th>
                <th scope="col" class="px-3 py-2 font-semibold">Colour</th>
                <th scope="col" class="px-3 py-2 font-semibold">Seats</th>
                <th scope="col" class="px-3 py-2 font-semibold">AI check</th>
                <th scope="col" class="px-3 py-2 font-semibold">Market</th>
                <th scope="col" class="px-3 py-2 font-semibold">Added</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@vehicle_rows == []}>
                <td colspan="7" class="px-3 py-4 text-center text-muted">
                  {if @vehicle_query == "",
                    do: "No vehicles have been linked yet.",
                    else: "No vehicles match your search."}
                </td>
              </tr>
              <tr :for={vehicle <- @vehicle_rows} id={"admin-vehicle-#{vehicle.id}"}>
                <td class="px-3 py-2">
                  <p class="font-semibold text-brand-slate">
                    {vehicle.driver && vehicle.driver.full_name}
                  </p>
                  <p class="text-[10px] text-muted">
                    {vehicle.driver && vehicle.driver.phone_number}
                  </p>
                </td>
                <td class="px-3 py-2 font-semibold text-brand-slate">{vehicle.make_model}</td>
                <td class="px-3 py-2 font-display font-bold tracking-wide text-brand-slate">
                  {vehicle.license_plate}
                </td>
                <td class="px-3 py-2 text-muted">{vehicle.color}</td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">{vehicle.max_seats}</td>
                <td class="px-3 py-2">
                  <span class={[
                    "rounded-full px-2 py-0.5 text-[10px] font-bold",
                    vehicle.ai_verified_plate && "bg-emerald-50 text-emerald-700",
                    !vehicle.ai_verified_plate && "bg-amber-50 text-amber-700"
                  ]}>
                    {if vehicle.ai_verified_plate, do: "Verified", else: "Pending"}
                  </span>
                </td>
                <td class="px-3 py-2">
                  <%= if @listed_vehicles[vehicle.id] do %>
                    <span class="rounded-full bg-emerald-50 px-2 py-0.5 text-[10px] font-bold text-emerald-700">
                      Listed
                    </span>
                    <p class="mt-0.5 text-[10px] text-muted">
                      {AdminComponents.short_time(@listed_vehicles[vehicle.id].departure_time)}
                    </p>
                  <% else %>
                    <span class="rounded-full bg-amber-50 px-2 py-0.5 text-[10px] font-bold text-amber-700">
                      Not listed
                    </span>
                    <a
                      href="/admin/stages"
                      class="mt-1 block text-[10px] font-semibold text-brand-cyan-deep underline decoration-cyan-200 underline-offset-2"
                    >
                      Publish a stage
                    </a>
                  <% end %>
                </td>
                <td class="px-3 py-2 text-muted">
                  {Calendar.strftime(vehicle.inserted_at, "%b %Y")}
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <AdminComponents.table_pagination
          page={@vehicle_page}
          total_pages={@vehicle_total_pages}
          total={@vehicle_total}
          id="vehicles-table-pagination"
          event="vehicle_page"
        />
      </section>

      <%= if @form_mode == :vehicle do %>
        <AdminComponents.crud_modal
          id="vehicle-form-modal"
          title="Add vehicle"
          subtitle="Pick an existing driver and link their vehicle."
        >
          <.form for={@form} id="vehicle-form" phx-submit="create_vehicle" class="space-y-3">
            <p
              :if={@form_error}
              class="rounded-xl bg-rose-50 px-3 py-2 text-[11px] font-medium text-rose-700"
            >
              {@form_error}
            </p>
            <p
              :if={@vehicle_drivers == []}
              class="rounded-xl bg-amber-50 px-3 py-2 text-[11px] font-medium text-amber-700"
            >
              Every driver already has a vehicle. Add a driver first, then link their vehicle.
            </p>
            <AdminComponents.vehicle_form_fields form={@form} drivers={@vehicle_drivers} />
            <div class="flex items-center justify-end gap-2 pt-1">
              <button
                type="button"
                phx-click="close_form"
                class="min-h-10 rounded-xl bg-app-mist px-4 text-xs font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                Cancel
              </button>
              <button
                type="submit"
                phx-disable-with="Linking…"
                disabled={@vehicle_drivers == []}
                class="min-h-10 rounded-xl bg-brand-slate px-4 text-xs font-semibold text-white disabled:opacity-50"
              >
                Link vehicle
              </button>
            </div>
          </.form>
        </AdminComponents.crud_modal>
      <% end %>
    </AdminComponents.shell>
    """
  end
end
