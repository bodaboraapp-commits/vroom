defmodule VirtualStageWeb.AdminLive.Stages do
  @moduledoc """
  Admin stage board: every scheduled stage listing on the platform, with
  creation, status filters, search, ten-row paging and links back to the route
  board and driver records.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights, RouteCatalog}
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
     |> assign(:page_title, "Stages")
     |> assign(:stats, Admin.stage_stats())
     |> assign(:filter, :all)
     |> assign(:filters, @filters)
     |> assign(:query, "")
     |> assign(:page, 1)
     |> assign(:all_stages, Admin.stages(300, :all))
     |> assign_form_defaults()
     |> assign_stages_page()
     |> assign(:analytics, Insights.platform_analytics())}
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:query, query)
     |> assign(:page, 1)
     |> assign_stages_page()}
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
     |> assign(:all_stages, Admin.stages(300, filter))
     |> assign_stages_page()}
  end

  def handle_event("page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:page, page) |> assign_stages_page()}
  end

  def handle_event("new_stage", _params, socket) do
    {:noreply, assign_form(socket, default_stage_params(socket))}
  end

  def handle_event("create_stage", %{"stage" => params}, socket) do
    case Admin.create_stage(params) do
      {:ok, trip} ->
        {:noreply,
         socket
         |> assign(:all_stages, Admin.stages(300, :all))
         |> assign(:stats, Admin.stage_stats())
         |> assign(:filter, :all)
         |> assign(:page, 1)
         |> assign(:form_mode, nil)
         |> assign(:form_error, nil)
         |> assign(:form, to_form(%{}, as: :stage))
         |> assign_form_defaults()
         |> assign_stages_page()
         |> assign(:analytics, Insights.platform_analytics())
         |> put_flash(:info, "Stage #{trip.origin_name} → #{trip.destination_name} published.")}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:form, to_form(params, as: :stage))
         |> assign(:form_error, form_error_message(reason))}
    end
  end

  def handle_event("close_form", _params, socket) do
    {:noreply,
     socket
     |> assign(:form_mode, nil)
     |> assign(:form_error, nil)
     |> assign(:form, to_form(%{}, as: :stage))}
  end

  def handle_event("noop", _params, socket), do: {:noreply, socket}

  defp assign_stages_page(socket) do
    query = socket.assigns.query

    rows =
      socket.assigns.all_stages
      |> Enum.filter(fn stage ->
        socket.assigns.filter == :all or stage.status == socket.assigns.filter
      end)
      |> Enum.filter(fn stage ->
        AdminComponents.table_match?(query, [
          stage.driver && stage.driver.full_name,
          stage.origin_name,
          stage.destination_name,
          AdminComponents.status_label(stage.status),
          stage.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.page)

    assign(socket,
      stages: visible,
      page: page,
      total_pages: total_pages,
      total_stages: total,
      from: from,
      to: to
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

    stages = RouteCatalog.stage_names() |> Enum.map(&{&1, &1})

    assign(socket,
      stage_drivers: drivers,
      stage_names: stages,
      form_mode: Map.get(socket.assigns, :form_mode),
      form_error: Map.get(socket.assigns, :form_error),
      form: Map.get(socket.assigns, :form) || to_form(%{}, as: :stage)
    )
  end

  defp assign_form(socket, params) do
    assign(socket, form_mode: :stage, form_error: nil, form: to_form(params, as: :stage))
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
  defp form_error_message(_reason), do: "Check the fields and try again."

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:stages}
      kicker="Admin · Stage"
      title="Stages"
      subtitle="Every scheduled stage on the platform: who is driving, where it is going and how many seats are open."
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
          <h2 class="font-display text-base font-bold text-brand-slate">Stage schedule</h2>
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

        <div class="mt-2 flex flex-wrap items-center justify-between gap-2">
          <AdminComponents.table_search
            query={@query}
            placeholder="Search driver, stage or status…"
            id="stages-table-search"
          />
          <div class="flex items-center gap-2">
            <p class="text-[11px] font-semibold text-muted">{@total_stages} stage(s)</p>
            <a
              href="/admin/routes"
              class="inline-flex min-h-9 items-center gap-1.5 rounded-xl bg-app-mist px-3 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200 transition hover:bg-brand-cyan-soft"
            >
              Route board
            </a>
            <button
              type="button"
              id="add-stage-button"
              phx-click="new_stage"
              class="inline-flex min-h-9 items-center gap-1.5 rounded-xl bg-brand-slate px-3 text-[11px] font-semibold text-white shadow-sm transition hover:bg-brand-slate/90"
            >
              <.icon name="hero-plus" class="size-3.5" /> Add stage
            </button>
          </div>
        </div>

        <div id="stages-table" class="mt-3 overflow-x-auto rounded-2xl ring-1 ring-slate-100">
          <table class="w-full min-w-[860px] text-left text-xs">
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
              <tr :if={@stages == []}>
                <td colspan="8" class="px-3 py-6 text-center text-muted">
                  {cond do
                    @query != "" -> "No stages match your search."
                    @filter != :all -> "No stages match this filter."
                    true -> "No stages yet. Add the first stage."
                  end}
                </td>
              </tr>
              <tr :for={stage <- @stages} id={"admin-stage-#{stage.id}"}>
                <td class="px-3 py-2 font-semibold text-brand-slate">
                  {stage.driver && stage.driver.full_name}
                </td>
                <td class="px-3 py-2 text-muted">
                  {stage.origin_name} → {stage.destination_name}
                </td>
                <td class="px-3 py-2 whitespace-nowrap text-muted">
                  {AdminComponents.short_time(stage.departure_time)}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {stage.available_seats}/{stage.total_seats}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {AdminComponents.money(stage.fuel_share_price_kes)}
                </td>
                <td class="px-3 py-2">
                  <span
                    :if={stage.women_only}
                    class="rounded-full bg-violet-50 px-2 py-0.5 text-[10px] font-bold text-violet-700"
                  >
                    Women only
                  </span>
                  <span :if={!stage.women_only} class="text-[10px] text-muted">—</span>
                </td>
                <td class="px-3 py-2">
                  <span class={AdminComponents.status_class(stage.status)}>
                    {AdminComponents.status_label(stage.status)}
                  </span>
                </td>
                <td class="px-3 py-2 text-right">
                  <a
                    href={~p"/trip/#{stage.id}"}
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
          total={@total_stages}
        />
      </section>

      <%= if @form_mode == :stage do %>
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
              The selected driver's vehicle and existing stages are linked automatically.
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
      <% end %>
    </AdminComponents.shell>
    """
  end
end
