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

  @rider_filters [
    {:all, "All"},
    {:verified, "Verified"},
    {:pending, "Pending"}
  ]
  def mount(_params, _session, socket) do
    riders = Admin.riders(100)
    bookings = Admin.recent_bookings(300)

    {:ok,
     socket
     |> assign(:page_title, "Riding")
     |> assign(:rider_query, "")
     |> assign(:rider_filter, :all)
     |> assign(:rider_filters, @rider_filters)
     |> assign(:rider_page, 1)
     |> assign(:all_riders, riders)
     |> assign(:booking_query, "")
     |> assign(:booking_filter, :all)
     |> assign(:booking_filters, @booking_filters)
     |> assign(:stats, Admin.booking_stats())
     |> assign(:booking_page, 1)
     |> assign(:all_bookings, bookings)
     |> assign_riders_page()
     |> assign_bookings_page()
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

  def handle_event("rider_search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:rider_query, query)
     |> assign(:rider_page, 1)
     |> assign_riders_page()}
  end

  def handle_event("rider_filter", %{"status" => status}, socket) do
    filter =
      case Enum.find(@rider_filters, fn {key, _label} -> Atom.to_string(key) == status end) do
        {key, _label} -> key
        nil -> :all
      end

    {:noreply,
     socket
     |> assign(:rider_filter, filter)
     |> assign(:rider_page, 1)
     |> assign_riders_page()}
  end

  def handle_event("rider_page", %{"page" => page}, socket) do
    page = parse_page(page)
    {:noreply, socket |> assign(:rider_page, page) |> assign_riders_page()}
  end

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
     |> assign_bookings_page()}
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:booking_query, query)
     |> assign(:booking_page, 1)
     |> assign_bookings_page()}
  end

  def handle_event("page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:booking_page, page) |> assign_bookings_page()}
  end

  defp parse_page(page) do
    case Integer.parse(to_string(page)) do
      {value, _} -> value
      :error -> 1
    end
  end

  defp assign_riders_page(socket) do
    query = socket.assigns.rider_query

    rows =
      socket.assigns.all_riders
      |> Enum.filter(fn rider ->
        socket.assigns.rider_filter == :all or rider.kyc_status == socket.assigns.rider_filter
      end)
      |> Enum.filter(fn rider ->
        AdminComponents.table_match?(query, [
          rider.full_name,
          rider.phone_number,
          rider.kyc_status,
          rider.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.rider_page)

    assign(socket,
      rider_rows: visible,
      rider_page: page,
      rider_total_pages: total_pages,
      rider_total: total,
      rider_from: from,
      rider_to: to
    )
  end

  defp assign_bookings_page(socket) do
    query = socket.assigns.booking_query

    rows =
      Enum.filter(socket.assigns.all_bookings, fn booking ->
        socket.assigns.booking_filter == :all or booking.status == socket.assigns.booking_filter
      end)
      |> Enum.filter(fn booking ->
        AdminComponents.table_match?(query, [
          booking.traveler && booking.traveler.full_name,
          booking.traveler && booking.traveler.phone_number,
          booking.trip && booking.trip.origin_name,
          booking.trip && booking.trip.destination_name,
          booking.trip && booking.trip.driver && booking.trip.driver.full_name,
          AdminComponents.status_label(booking.status),
          booking.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.booking_page)

    assign(socket,
      booking_rows: visible,
      booking_page: page,
      booking_total_pages: total_pages,
      booking_total: total,
      booking_from: from,
      booking_to: to
    )
  end

  defp refresh_riding(socket) do
    riders = Admin.riders(100)
    bookings = Admin.recent_bookings(300)

    socket
    |> assign(:all_riders, riders)
    |> assign(:all_bookings, bookings)
    |> assign(:rider_page, 1)
    |> assign(:booking_page, 1)
    |> assign_riders_page()
    |> assign_bookings_page()
    |> assign(:stats, Admin.booking_stats())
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
      subtitle="Rider accounts: wallets, credits, ratings and identity verification."
    >
      <:aside>
        <div class="grid grid-cols-2 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Riders</p>
            <p class="font-display text-lg font-bold tabular-nums">
              {@analytics.users.total - @analytics.users.admins}
            </p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Flagged</p>
            <p class="font-display text-lg font-bold tabular-nums">{@analytics.safety.flagged}</p>
          </div>
        </div>
      </:aside>

      <section>
        <div class="grid grid-cols-2 gap-2.5 sm:grid-cols-4">
          <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
            <p class="text-[11px] font-semibold text-muted">Riders</p>
            <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
              {@rider_total}
            </p>
          </div>
          <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
            <p class="text-[11px] font-semibold text-muted">Active rides</p>
            <p class="font-display text-xl font-extrabold tabular-nums text-brand-cyan-deep">
              {@stats.accepted + @stats.in_transit}
            </p>
          </div>
          <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
            <p class="text-[11px] font-semibold text-muted">Completed rides</p>
            <p class="font-display text-xl font-extrabold tabular-nums text-emerald-600">
              {@stats.completed}
            </p>
          </div>
          <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
            <p class="text-[11px] font-semibold text-muted">Awaiting driver</p>
            <p class="font-display text-xl font-extrabold tabular-nums text-amber-600">
              {@stats.pending_driver}
            </p>
          </div>
        </div>

        <div class="mt-3 flex flex-wrap items-center justify-between gap-2">
          <div class="flex flex-wrap items-center gap-2">
            <h2 class="font-display text-base font-bold text-brand-slate">Riders</h2>
            <button
              type="button"
              id="add-traveller-button"
              phx-click="new_traveller"
              class="inline-flex min-h-8 items-center gap-1.5 rounded-xl bg-brand-slate px-3 text-[11px] font-semibold text-white shadow-sm transition hover:bg-brand-slate/90"
            >
              <.icon name="hero-plus" class="size-3.5" /> Add traveller
            </button>
            <AdminComponents.table_search
              query={@rider_query}
              placeholder="Search rider, phone or status…"
              id="riders-table-search"
              event="rider_search"
            />
          </div>
          <div class="flex flex-wrap gap-1.5">
            <button
              :for={{key, label} <- @rider_filters}
              type="button"
              phx-click="rider_filter"
              phx-value-status={key}
              class={[
                "min-h-8 rounded-full px-3 text-[11px] font-semibold transition",
                @rider_filter == key && "bg-brand-slate text-white",
                @rider_filter != key &&
                  "bg-app-mist text-brand-slate ring-1 ring-slate-200 hover:bg-brand-cyan-soft"
              ]}
            >
              {label}
            </button>
          </div>
        </div>

        <div class="mt-3 overflow-x-auto rounded-2xl ring-1 ring-slate-100">
          <table id="admin-riders-table" class="w-full min-w-[720px] text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th scope="col" class="px-3 py-2 font-semibold">Rider</th>
                <th scope="col" class="px-3 py-2 font-semibold">Wallet</th>
                <th scope="col" class="px-3 py-2 font-semibold">Credits</th>
                <th scope="col" class="px-3 py-2 font-semibold">Rating</th>
                <th scope="col" class="px-3 py-2 font-semibold">Member since</th>
                <th scope="col" class="px-3 py-2 font-semibold">KYC</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@rider_rows == []}>
                <td colspan="6" class="px-3 py-4 text-center text-muted">
                  {if @rider_query == "",
                    do: "No riders have signed up yet.",
                    else: "No riders match your search."}
                </td>
              </tr>
              <tr :for={rider <- @rider_rows} id={"admin-rider-#{rider.id}"}>
                <td class="px-3 py-2">
                  <p class="font-semibold text-brand-slate">{rider.full_name}</p>
                  <p class="text-[10px] text-muted">{rider.phone_number}</p>
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {AdminComponents.money(rider.wallet_balance_kes)}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {rider.free_traveler_credits}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  ★ {rider.rating_avg} ({rider.rating_count})
                </td>
                <td class="px-3 py-2 text-muted">
                  {Calendar.strftime(rider.inserted_at, "%b %Y")}
                </td>
                <td class="px-3 py-2">
                  <span class={[
                    "rounded-full px-2 py-0.5 text-[10px] font-bold",
                    (rider.kyc_status == :verified && "bg-emerald-50 text-emerald-700") ||
                      "bg-amber-50 text-amber-700"
                  ]}>
                    {rider.kyc_status}
                  </span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <AdminComponents.table_pagination
          page={@rider_page}
          total_pages={@rider_total_pages}
          total={@rider_total}
          id="riders-table-pagination"
          event="rider_page"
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
