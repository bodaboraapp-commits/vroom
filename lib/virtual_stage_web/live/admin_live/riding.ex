defmodule VirtualStageWeb.AdminLive.Riding do
  @moduledoc "Admin riding side: riders, bookings and the PIN handshake status."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights}
  alias VirtualStageWeb.{AdminComponents, ViewModels}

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
    {:ok,
     socket
     |> assign(:page_title, "Riding")
     |> assign(:riders, Admin.riders(15))
     |> assign(:booking_query, "")
     |> assign(:booking_filter, :all)
     |> assign(:booking_filters, @booking_filters)
     |> assign(:stats, Admin.booking_stats())
     |> assign(:booking_page, 1)
     |> assign(:all_bookings, Admin.recent_bookings(50))
     |> assign_bookings_page()
     |> assign(:analytics, Insights.platform_analytics())}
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

  defp assign_bookings_page(socket) do
    query = socket.assigns.booking_query

    rows =
      socket.assigns.all_bookings
      |> Enum.filter(fn booking ->
        socket.assigns.booking_filter == :all or
          booking.status == socket.assigns.booking_filter
      end)
      |> Enum.filter(fn booking ->
        AdminComponents.table_match?(query, [
          booking.traveler && booking.traveler.full_name,
          booking.trip && booking.trip.origin_name,
          booking.trip && booking.trip.destination_name,
          AdminComponents.status_label(booking.status),
          booking.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.booking_page)

    assign(socket,
      bookings: visible,
      booking_page: page,
      booking_total_pages: total_pages,
      booking_total: total,
      booking_from: from,
      booking_to: to
    )
  end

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

      <section>
        <div class="flex items-center justify-between">
          <h2 class="font-display text-base font-bold text-brand-slate">Riders</h2>
          <span class="text-[11px] font-semibold text-muted">Latest {length(@riders)}</span>
        </div>

        <p :if={@riders == []} class="mt-3 rounded-2xl bg-app-mist px-4 py-3 text-sm text-muted">
          No riders have signed up yet.
        </p>

        <div class="mt-3 grid gap-2 sm:grid-cols-2">
          <article
            :for={rider <- @riders}
            class="flex items-center justify-between gap-3 rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100"
          >
            <div class="flex min-w-0 items-center gap-2.5">
              <span class="grid size-9 shrink-0 place-items-center rounded-full bg-brand-cyan font-display text-xs font-bold text-brand-slate">
                {ViewModels.initials(rider.full_name)}
              </span>
              <div class="min-w-0">
                <p class="truncate text-sm font-bold text-brand-slate">{rider.full_name}</p>
                <p class="truncate text-[11px] text-muted">{rider.phone_number}</p>
              </div>
            </div>
            <div class="shrink-0 text-right text-[11px]">
              <p class="font-semibold text-brand-slate tabular-nums">
                {AdminComponents.money(rider.wallet_balance_kes)}
              </p>
              <p class="text-muted">{rider.free_traveler_credits} free swipes</p>
            </div>
          </article>
        </div>
      </section>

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
          <h2 class="font-display text-base font-bold text-brand-slate">Latest bookings</h2>
          <AdminComponents.table_search
            query={@booking_query}
            placeholder="Search rider, route or status…"
            id="riding-table-search"
          />
        </div>
        <div class="mt-2 flex flex-wrap gap-1.5">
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
        <p class="mt-1 text-[11px] font-semibold text-muted">{@booking_total} booking(s)</p>
        <div class="mt-3 overflow-hidden rounded-2xl ring-1 ring-slate-100">
          <table class="w-full text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th scope="col" class="px-3 py-2 font-semibold">Rider</th>
                <th scope="col" class="px-3 py-2 font-semibold">Route</th>
                <th scope="col" class="px-3 py-2 font-semibold">Seats</th>
                <th scope="col" class="px-3 py-2 font-semibold">Fee</th>
                <th scope="col" class="px-3 py-2 font-semibold">PIN</th>
                <th scope="col" class="px-3 py-2 font-semibold">Status</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@bookings == []}>
                <td colspan="6" class="px-3 py-4 text-center text-muted">
                  {cond do
                    @booking_query != "" -> "No bookings match your search."
                    @booking_filter != :all -> "No bookings match this filter."
                    true -> "No bookings yet."
                  end}
                </td>
              </tr>
              <tr :for={booking <- @bookings} id={"admin-riding-booking-#{booking.id}"}>
                <td class="px-3 py-2 font-semibold text-brand-slate">
                  {booking.traveler && booking.traveler.full_name}
                </td>
                <td class="px-3 py-2 text-muted">
                  {booking.trip && "#{booking.trip.origin_name} → #{booking.trip.destination_name}"}
                </td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">{booking.seats_booked}</td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {AdminComponents.money(booking.traveler_fee_paid_kes)}
                </td>
                <td class="px-3 py-2 text-muted">
                  {if booking.pin_verified_at, do: "verified", else: "#{booking.pin_attempts} tries"}
                </td>
                <td class="px-3 py-2">
                  <span class={AdminComponents.status_class(booking.status)}>
                    {AdminComponents.status_label(booking.status)}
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
    </AdminComponents.shell>
    """
  end
end
