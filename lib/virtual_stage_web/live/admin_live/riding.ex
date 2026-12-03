defmodule VirtualStageWeb.AdminLive.Riding do
  @moduledoc "Admin riding side: riders, bookings and the PIN handshake status."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Insights}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Riding")
     |> assign(:riders, Admin.riders(15))
     |> assign(:bookings, Admin.recent_bookings(10))
     |> assign(:analytics, Insights.platform_analytics())}
  end

  def handle_event("logout", _params, socket), do: {:noreply, redirect(socket, to: "/logout")}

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
                {initials(rider.full_name)}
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

      <section>
        <div class="flex items-center justify-between">
          <h2 class="font-display text-base font-bold text-brand-slate">Latest bookings</h2>
          <span class="text-[11px] font-semibold text-muted">{length(@bookings)} most recent</span>
        </div>
        <div class="mt-3 overflow-hidden rounded-2xl ring-1 ring-slate-100">
          <table class="w-full text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th class="px-3 py-2 font-semibold">Rider</th>
                <th class="px-3 py-2 font-semibold">Route</th>
                <th class="px-3 py-2 font-semibold">Seats</th>
                <th class="px-3 py-2 font-semibold">Fee</th>
                <th class="px-3 py-2 font-semibold">PIN</th>
                <th class="px-3 py-2 font-semibold">Status</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@bookings == []}>
                <td colspan="6" class="px-3 py-4 text-center text-muted">No bookings yet.</td>
              </tr>
              <tr :for={booking <- @bookings}>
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
