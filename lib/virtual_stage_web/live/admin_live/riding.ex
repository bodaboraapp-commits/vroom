defmodule VirtualStageWeb.AdminLive.Riding do
  @moduledoc "Admin riding side: riders, bookings and the PIN handshake status."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights}
  alias VirtualStageWeb.AdminComponents

  @booking_filters [
    {:all, "All"},
    {:pending_payment, "Awaiting payment"},
    {:pending_driver, "Awaiting driver"},
    {:accepted, "Accepted"},
    {:in_transit, "In transit"},
    {:completed, "Completed"},
    {:declined, "Declined"},
    {:cancelled, "Cancelled"}
  ]

  def mount(_params, _session, socket) do
    riders = Admin.riders(100)
    bookings = Admin.recent_bookings(300)

    {:ok,
     socket
     |> assign(:page_title, "Riding")
     |> assign(:booking_query, "")
     |> assign(:booking_filter, :all)
     |> assign(:booking_filters, @booking_filters)
     |> assign(:stats, Admin.booking_stats())
     |> assign(:booking_page, 1)
     |> assign(:all_riding_rows, build_riding_rows(riders, bookings))
     |> assign_riding_page()
     |> assign_traveller_form()
     |> assign(:analytics, Insights.platform_analytics())}
  end

  def handle_event("new_traveller", _params, socket) do
    {:noreply,
     assign(socket,
       form_mode: :traveller,
       form_error: nil,
       form:
         to_form(
           %{"full_name" => "", "phone_number" => "", "gender" => "male"},
           as: :traveller
         )
     )}
  end

  def handle_event("create_traveller", %{"traveller" => params}, socket) do
    case Admin.create_traveller(params) do
      {:ok, user} ->
        {:noreply,
         socket
         |> refresh_riding()
         |> assign(form_mode: nil, form_error: nil, form: to_form(%{}, as: :traveller))
         |> put_flash(:info, "#{user.full_name} added as a traveller.")}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:form, to_form(params, as: :traveller))
         |> assign(:form_error, form_error_message(reason))}
    end
  end

  def handle_event("close_form", _params, socket) do
    {:noreply,
     assign(socket,
       form_mode: nil,
       form_error: nil,
       form: to_form(%{}, as: :traveller)
     )}
  end

  def handle_event("noop", _params, socket), do: {:noreply, socket}

  def handle_event("filter", %{"status" => status}, socket) do
    filter =
      case Enum.find(@booking_filters, fn {key, _label} -> Atom.to_string(key) == status end) do
        {key, _label} -> key
        nil -> :all
      end

    {:noreply,
     socket
     |> assign(:booking_filter, filter)
     |> assign(:booking_page, 1)
     |> assign_riding_page()}
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:booking_query, query)
     |> assign(:booking_page, 1)
     |> assign_riding_page()}
  end

  def handle_event("page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:booking_page, page) |> assign_riding_page()}
  end

  defp assign_riding_page(socket) do
    query = socket.assigns.booking_query

    rows =
      socket.assigns.all_riding_rows
      |> Enum.filter(fn row ->
        socket.assigns.booking_filter == :all or
          (row.booking && row.booking.status == socket.assigns.booking_filter)
      end)
      |> Enum.filter(fn row ->
        AdminComponents.table_match?(query, [
          row.rider.full_name,
          row.rider.phone_number,
          row.booking && row.booking.trip && row.booking.trip.origin_name,
          row.booking && row.booking.trip && row.booking.trip.destination_name,
          row.booking && AdminComponents.status_label(row.booking.status),
          row.booking && row.booking.id,
          row.rider.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.booking_page)

    assign(socket,
      riding_rows: visible,
      booking_page: page,
      booking_total_pages: total_pages,
      booking_total: total,
      booking_from: from,
      booking_to: to
    )
  end

  defp build_riding_rows(riders, bookings) do
    bookings_by_traveler = Enum.group_by(bookings, & &1.traveler_id)

    riders
    |> Enum.map(fn rider ->
      %{rider: rider, booking: List.first(Map.get(bookings_by_traveler, rider.id, []))}
    end)
    |> Enum.sort_by(
      fn row -> if row.booking, do: DateTime.to_unix(row.booking.inserted_at), else: 0 end,
      :desc
    )
  end

  defp refresh_riding(socket) do
    riders = Admin.riders(100)
    bookings = Admin.recent_bookings(300)

    socket
    |> assign(:all_riding_rows, build_riding_rows(riders, bookings))
    |> assign(:stats, Admin.booking_stats())
    |> assign(:booking_page, 1)
    |> assign_riding_page()
    |> assign_traveller_form()
    |> assign(:analytics, Insights.platform_analytics())
  end

  defp assign_traveller_form(socket) do
    assign(socket,
      form_mode: Map.get(socket.assigns, :form_mode),
      form_error: Map.get(socket.assigns, :form_error),
      form: Map.get(socket.assigns, :form) || to_form(%{}, as: :traveller)
    )
  end

  defp form_error_message(:invalid_phone), do: "Enter a valid Kenyan phone number."
  defp form_error_message(:phone_taken), do: "That phone number already has an account."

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
      active={:riding}
      kicker="Admin · Riding"
      title="Riding"
      subtitle="Rider demand: who is booking, the seat funnel and every 4-digit handshake that needs a review."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Riders</p>
            <p class="font-display text-lg font-bold tabular-nums">
              {@analytics.users.total - @analytics.users.admins}
            </p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Bookings</p>
            <p class="font-display text-lg font-bold tabular-nums">{@analytics.bookings.total}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Flagged</p>
            <p class="font-display text-lg font-bold tabular-nums">{@analytics.safety.flagged}</p>
          </div>
        </div>
      </:aside>

      <section class="grid grid-cols-2 gap-2.5 sm:grid-cols-5">
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Total bookings</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
            {@stats.total}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Awaiting driver</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-amber-600">
            {@stats.pending_driver}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Accepted</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-emerald-600">
            {@stats.accepted}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">In transit</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-cyan-deep">
            {@stats.in_transit}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Completed</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-emerald-700">
            {@stats.completed}
          </p>
        </div>
      </section>

      <section>
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="font-display text-base font-bold text-brand-slate">Riders &amp; bookings</h2>
          <div class="flex flex-wrap gap-1.5">
            <button
              :for={{key, label} <- @booking_filters}
              type="button"
              phx-click="filter"
              phx-value-status={key}
              class={[
                "min-h-8 rounded-full px-3 text-[11px] font-semibold transition",
                @booking_filter == key && "bg-brand-slate text-white",
                @booking_filter != key &&
                  "bg-app-mist text-brand-slate ring-1 ring-slate-200 hover:bg-brand-cyan-soft"
              ]}
            >
              {label}
            </button>
          </div>
        </div>
        <div class="mt-2 flex flex-wrap items-center justify-between gap-2">
          <AdminComponents.table_search
            query={@booking_query}
            placeholder="Search rider, phone, route or status…"
            id="riding-table-search"
          />
          <div class="flex items-center gap-2">
            <p class="text-[11px] font-semibold text-muted">{@booking_total} rider(s)</p>
            <button
              type="button"
              id="add-traveller-button"
              phx-click="new_traveller"
              class="inline-flex min-h-9 items-center gap-1.5 rounded-xl bg-brand-slate px-3 text-[11px] font-semibold text-white shadow-sm transition hover:bg-brand-slate/90"
            >
              <.icon name="hero-plus" class="size-3.5" /> Add traveller
            </button>
          </div>
        </div>
        <div class="mt-3 overflow-x-auto rounded-2xl ring-1 ring-slate-100">
          <table class="w-full min-w-[900px] text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th scope="col" class="px-3 py-2 font-semibold">Rider</th>
                <th scope="col" class="px-3 py-2 font-semibold">Wallet</th>
                <th scope="col" class="px-3 py-2 font-semibold">Route</th>
                <th scope="col" class="px-3 py-2 font-semibold">Seats</th>
                <th scope="col" class="px-3 py-2 font-semibold">Fee</th>
                <th scope="col" class="px-3 py-2 font-semibold">PIN</th>
                <th scope="col" class="px-3 py-2 font-semibold">Status</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@riding_rows == []}>
                <td colspan="7" class="px-3 py-4 text-center text-muted">
                  {cond do
                    @booking_query != "" -> "No riders match your search."
                    @booking_filter != :all -> "No riders match this filter."
                    true -> "No riders have signed up yet."
                  end}
                </td>
              </tr>
              <tr :for={row <- @riding_rows} id={"admin-rider-#{row.rider.id}"}>
                <td class="px-3 py-2">
                  <p class="font-semibold text-brand-slate">{row.rider.full_name}</p>
                  <p class="text-[10px] text-muted">{row.rider.phone_number}</p>
                </td>
                <td class="px-3 py-2 text-brand-slate">
                  <p class="tabular-nums">{AdminComponents.money(row.rider.wallet_balance_kes)}</p>
                  <p class="text-[10px] text-muted">{row.rider.free_traveler_credits} free swipes</p>
                </td>
                <td class="px-3 py-2 text-muted">
                  {if row.booking && row.booking.trip do
                    "#{row.booking.trip.origin_name} → #{row.booking.trip.destination_name}"
                  else
                    "—"
                  end}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {if row.booking, do: row.booking.seats_booked, else: "—"}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {if row.booking,
                    do: AdminComponents.money(row.booking.traveler_fee_paid_kes),
                    else: "—"}
                </td>
                <td class="px-3 py-2 text-muted">
                  {if row.booking do
                    if row.booking.pin_verified_at,
                      do: "verified",
                      else: "#{row.booking.pin_attempts} tries"
                  else
                    "—"
                  end}
                </td>
                <td class="px-3 py-2">
                  <span :if={row.booking} class={AdminComponents.status_class(row.booking.status)}>
                    {AdminComponents.status_label(row.booking.status)}
                  </span>
                  <span
                    :if={!row.booking}
                    class="rounded-full bg-slate-100 px-2 py-0.5 text-[10px] font-bold text-slate-500"
                  >
                    No booking
                  </span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <AdminComponents.table_pagination
          page={@booking_page}
          total_pages={@booking_total_pages}
          total={@booking_total}
        />
      </section>

      <%= if @form_mode == :traveller do %>
        <AdminComponents.crud_modal
          id="traveller-form-modal"
          title="Add traveller"
          subtitle="Create a rider account by phone number."
        >
          <.form for={@form} id="traveller-form" phx-submit="create_traveller" class="space-y-3">
            <p
              :if={@form_error}
              class="rounded-xl bg-rose-50 px-3 py-2 text-[11px] font-medium text-rose-700"
            >
              {@form_error}
            </p>
            <AdminComponents.traveller_form_fields form={@form} />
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
                Add traveller
              </button>
            </div>
          </.form>
        </AdminComponents.crud_modal>
      <% end %>
    </AdminComponents.shell>
    """
  end
end
