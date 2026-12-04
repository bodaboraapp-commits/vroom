defmodule VirtualStageWeb.AdminLive.Driving do
  @moduledoc "Admin driving side: drivers, vehicles and their latest stages in one table."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights, RouteCatalog}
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
    vehicles = Admin.vehicles(100)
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
     |> assign(:all_vehicles, vehicles)
     |> assign(:vehicle_query, "")
     |> assign(:vehicle_page, 1)
     |> assign_driving_page()
     |> assign_vehicles_page()
     |> assign_form_defaults()
     |> assign(:analytics, Insights.platform_analytics())}
  end

  def handle_event("new_driver", _params, socket) do
    {:noreply,
     assign(socket,
       form_mode: :driver,
       form_error: nil,
       form:
         to_form(
           %{
             "full_name" => "",
             "phone_number" => "",
             "pochi_phone_number" => "",
             "gender" => "male"
           },
           as: :driver
         )
     )}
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
         |> refresh_driving()
         |> close_form()
         |> put_flash(:info, "#{vehicle.make_model} linked to the driver.")}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:form, to_form(params, as: :vehicle))
         |> assign(:form_error, form_error_message(reason))}
    end
  end

  def handle_event("new_stage", _params, socket) do
    {:noreply, assign_form(socket, :stage, default_stage_params(socket))}
  end

  def handle_event("create_driver", %{"driver" => params}, socket) do
    case Admin.create_driver(params) do
      {:ok, user} ->
        {:noreply,
         socket
         |> refresh_driving()
         |> close_form()
         |> put_flash(:info, "#{user.full_name} added as a driver. Link a vehicle next.")}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:form, to_form(params, as: :driver))
         |> assign(:form_error, form_error_message(reason))}
    end
  end

  def handle_event("create_stage", %{"stage" => params}, socket) do
    case Admin.create_stage(params) do
      {:ok, _trip} ->
        {:noreply,
         socket
         |> refresh_driving()
         |> close_form()
         |> put_flash(:info, "Stage published and visible on the platform.")}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:form, to_form(params, as: :stage))
         |> assign(:form_error, form_error_message(reason))}
    end
  end

  def handle_event("close_form", _params, socket), do: {:noreply, close_form(socket)}
  def handle_event("noop", _params, socket), do: {:noreply, socket}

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

  def handle_event("vehicle_search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:vehicle_query, query)
     |> assign(:vehicle_page, 1)
     |> assign_vehicles_page()}
  end

  def handle_event("vehicle_page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:vehicle_page, page) |> assign_vehicles_page()}
  end

  def handle_event("page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:trip_page, page) |> assign_driving_page()}
  end

  defp assign_vehicles_page(socket) do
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

  defp refresh_driving(socket) do
    drivers = Admin.drivers_with_vehicles(100)
    vehicles = Admin.vehicles(100)
    trips = Admin.recent_trips(300)

    socket
    |> assign(:all_driver_rows, build_driver_rows(drivers, trips))
    |> assign(:all_vehicles, vehicles)
    |> assign(:stats, Admin.stage_stats())
    |> assign(:trip_page, 1)
    |> assign(:vehicle_page, 1)
    |> assign_form_defaults()
    |> assign_driving_page()
    |> assign_vehicles_page()
    |> assign(:analytics, Insights.platform_analytics())
  end

  defp close_form(socket) do
    assign(socket,
      form_mode: nil,
      form_error: nil,
      form: to_form(%{}, as: :stage)
    )
  end

  defp assign_form_defaults(socket) do
    drivers =
      Admin.drivers_with_vehicles(100)
      |> Enum.filter(fn {driver, vehicle} ->
        vehicle && driver.pochi_phone_number && driver.kyc_status == :verified
      end)
      |> Enum.map(fn {driver, vehicle} ->
        {"#{driver.full_name} · #{vehicle.make_model} · #{vehicle.license_plate}", driver.id}
      end)

    vehicle_drivers =
      Admin.drivers_with_vehicles(100)
      |> Enum.filter(fn {_driver, vehicle} -> is_nil(vehicle) end)
      |> Enum.map(fn {driver, _vehicle} ->
        {driver.full_name <> " · " <> driver.phone_number, driver.id}
      end)

    stages = RouteCatalog.stage_names() |> Enum.map(&{&1, &1})

    assign(socket,
      stage_drivers: drivers,
      vehicle_drivers: vehicle_drivers,
      stage_names: stages,
      form_mode: Map.get(socket.assigns, :form_mode),
      form_error: Map.get(socket.assigns, :form_error),
      form: Map.get(socket.assigns, :form) || to_form(%{}, as: :stage)
    )
  end

  defp assign_form(socket, mode, params) do
    assign(socket, form_mode: mode, form_error: nil, form: to_form(params, as: :stage))
  end

  defp default_stage_params(socket) do
    first_driver =
      case socket.assigns.stage_drivers do
        [{_label, id} | _] -> id
        [] -> ""
      end

    %{
      "driver_id" => first_driver,
      "origin_name" => "Ruiru Stage",
      "destination_name" => "Afya Centre CBD",
      "departure_time" =>
        Date.add(Date.utc_today(), 1) |> Date.to_string() |> Kernel.<>("T07:00"),
      "fuel_share_price_kes" => "150",
      "open_seats" => "3",
      "women_only" => "false"
    }
  end

  defp form_error_message(:invalid_phone), do: "Enter a valid Kenyan phone number."
  defp form_error_message(:phone_taken), do: "That phone number already has an account."
  defp form_error_message(:invalid_departure), do: "Choose a valid departure date and time."
  defp form_error_message(:invalid_price), do: "Enter a valid fuel share price."
  defp form_error_message(:invalid_seats), do: "Choose between 1 and 7 open seats."
  defp form_error_message(:too_many_seats), do: "That vehicle does not have that many seats."
  defp form_error_message(:same_stage), do: "Pick two different stages."
  defp form_error_message(:unknown_stage), do: "Choose a valid stage."
  defp form_error_message(:unknown_driver), do: "Choose a valid driver."
  defp form_error_message(:no_vehicle), do: "That driver has no vehicle yet."
  defp form_error_message(:driver_required), do: "Choose a driver."
  defp form_error_message(:kyc_required), do: "That driver's KYC is not verified."
  defp form_error_message(:pochi_required), do: "That driver has no Pochi number yet."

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
          <div class="flex flex-wrap items-center gap-2">
            <h2 class="font-display text-base font-bold text-brand-slate">Drivers</h2>
            <button
              type="button"
              id="add-driver-button"
              phx-click="new_driver"
              class="inline-flex min-h-8 items-center gap-1.5 rounded-xl bg-brand-slate px-3 text-[11px] font-semibold text-white shadow-sm transition hover:bg-brand-slate/90"
            >
              <.icon name="hero-plus" class="size-3.5" /> Add driver
            </button>

            <AdminComponents.table_search
              query={@trip_query}
              placeholder="Search driver, vehicle, route or status…"
              id="driving-table-search"
            />
          </div>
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

      <%= cond do %>
        <% @form_mode == :driver -> %>
          <AdminComponents.crud_modal
            id="driver-form-modal"
            title="Add driver"
            subtitle="Create only the verified driver profile. Link a vehicle with Add vehicle."
            wide
          >
            <.form for={@form} id="driver-form" phx-submit="create_driver" class="space-y-3">
              <p
                :if={@form_error}
                class="rounded-xl bg-rose-50 px-3 py-2 text-[11px] font-medium text-rose-700"
              >
                {@form_error}
              </p>
              <AdminComponents.driver_form_fields form={@form} />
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
                  phx-disable-with="Adding…"
                  class="min-h-10 rounded-xl bg-brand-slate px-4 text-xs font-semibold text-white"
                >
                  Add driver
                </button>
              </div>
            </.form>
          </AdminComponents.crud_modal>
        <% @form_mode == :vehicle -> %>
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
        <% @form_mode == :stage -> %>
          <AdminComponents.crud_modal
            id="stage-form-modal"
            title="Add stage"
            subtitle="Publish a new stage listing for a verified driver."
            wide
          >
            <.form for={@form} id="stage-form" phx-submit="create_stage" class="space-y-3">
              <p
                :if={@form_error}
                class="rounded-xl bg-rose-50 px-3 py-2 text-[11px] font-medium text-rose-700"
              >
                {@form_error}
              </p>
              <p
                :if={@stage_drivers == []}
                class="rounded-xl bg-amber-50 px-3 py-2 text-[11px] font-medium text-amber-700"
              >
                Add a verified driver with a vehicle and Pochi number before publishing a stage.
              </p>
              <AdminComponents.stage_form_fields
                form={@form}
                drivers={@stage_drivers}
                stages={@stage_names}
              />
              <p class="text-[11px] text-muted">
                The selected driver's vehicle and stage corridor are linked automatically.
              </p>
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
                  phx-disable-with="Publishing…"
                  disabled={@stage_drivers == []}
                  class="min-h-10 rounded-xl bg-brand-slate px-4 text-xs font-semibold text-white disabled:opacity-50"
                >
                  Publish stage
                </button>
              </div>
            </.form>
          </AdminComponents.crud_modal>
        <% true -> %>
      <% end %>
    </AdminComponents.shell>
    """
  end
end
