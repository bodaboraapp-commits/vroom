defmodule VirtualStageWeb.DriverLive.History do
  @moduledoc """
  Driver ride history: completed rides, receipts, stage-fee spend and the direct
  fuel-share amounts that were settled outside Vroom.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.Transit
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user
    bookings = Transit.completed_bookings_for_driver(user)

    {:ok,
     socket
     |> assign(:page_title, "Trips")
     |> assign(:user, user)
     |> assign(:active_rides, Transit.list_bookings_for_driver(user))
     |> assign(:bookings, bookings)
     |> assign(:completed_count, length(bookings))
     |> assign(:co2_total, sum_decimal(bookings, :co2_saved_kg))
     |> assign(:fuel_total, fuel_total(bookings))
     |> assign(:stage_fees_paid, Transit.stage_fees_paid_for_driver(user))}
  end

  defp sum_decimal(bookings, field) do
    Enum.reduce(bookings, Decimal.new("0.00"), fn booking, acc ->
      Decimal.add(acc, Map.get(booking, field) || Decimal.new("0.00"))
    end)
  end

  defp fuel_total(bookings) do
    Enum.reduce(bookings, Decimal.new("0.00"), fn booking, acc ->
      amount =
        Decimal.mult(
          booking.trip.fuel_share_price_kes || Decimal.new("0.00"),
          booking.seats_booked || 1
        )

      Decimal.add(acc, amount)
    end)
  end

  defp money(value), do: VirtualStageWeb.ViewModels.money(value)

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-callout-navy px-6 pt-7 pb-9 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="flex items-start justify-between gap-3">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
              Driver trips
            </p>

            <h1 class="mt-1 font-display text-2xl leading-tight font-extrabold">
              Trips &amp; receipts
            </h1>

            <p class="mt-1.5 max-w-[290px] text-sm leading-snug text-white/70">
              Active trips, completed rides, carbon impact and platform fees. Fuel share is paid
              directly to you and is shown for reference only.
            </p>
          </div>

          <PC.avatar
            initials={VirtualStageWeb.ViewModels.initials(@user.full_name)}
            tone={VirtualStageWeb.ViewModels.tone_for(@user.id)}
            size="md"
            ring
          />
        </div>

        <div class="mt-5 grid grid-cols-2 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-[10px] text-white/50">Completed rides</p>

            <p class="font-display text-lg font-bold tabular-nums">{@completed_count}</p>
          </div>

          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-[10px] text-white/50">CO₂ avoided</p>

            <p class="font-display text-lg font-bold tabular-nums">{@co2_total} kg</p>
          </div>

          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-[10px] text-white/50">Stage fees paid</p>

            <p class="font-display text-lg font-bold tabular-nums">{money(@stage_fees_paid)} KES</p>
          </div>

          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-[10px] text-white/50">Fuel share (direct)</p>

            <p class="font-display text-lg font-bold tabular-nums">{money(@fuel_total)} KES</p>
          </div>
        </div>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <section :if={@active_rides != []} class="mb-6">
          <h2 class="font-display text-base font-bold text-brand-slate">Active trips</h2>

          <div class="mt-4 space-y-3">
            <.link
              :for={booking <- @active_rides}
              navigate={~p"/rides/#{booking.id}"}
              class="flex items-center justify-between gap-3 rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100"
            >
              <div class="min-w-0">
                <p class="truncate text-xs font-bold text-brand-slate">
                  {booking.traveler.full_name} · {booking.trip.origin_name} → {booking.trip.destination_name}
                </p>

                <p class="mt-0.5 text-[10px] text-muted">
                  {if booking.status == :in_transit,
                    do: "On the road · open trip",
                    else: "Meetup pending · open trip"}
                </p>
              </div>
              <.icon name="hero-arrow-right" class="size-4 shrink-0 text-brand-cyan-deep" />
            </.link>
          </div>
        </section>

        <div
          :if={@bookings == [] && @active_rides == []}
          class="rounded-3xl bg-app-mist p-8 text-center ring-1 ring-slate-100"
        >
          <span class="mx-auto grid size-14 place-items-center rounded-2xl bg-white text-brand-cyan-deep shadow-sm">
            <.icon name="hero-clock" class="size-7" />
          </span>

          <p class="mt-4 font-display text-base font-bold text-brand-slate">No completed rides yet</p>

          <p class="mt-1 text-sm leading-relaxed text-muted">
            Accepted rides and their receipts will appear here after completion.
          </p>

          <.link
            navigate="/driver"
            class="mt-4 inline-flex min-h-11 items-center rounded-full bg-brand-slate px-5 text-sm font-semibold text-white"
          >
            Back to dashboard
          </.link>
        </div>

        <div :if={@bookings != []} class="space-y-4">
          <details
            :for={booking <- @bookings}
            id={"trip-#{booking.id}"}
            class="group rounded-3xl bg-white shadow-sm ring-1 ring-slate-100"
          >
            <summary class="flex cursor-pointer list-none items-start justify-between gap-3 p-4 [&::-webkit-details-marker]:hidden">
              <div class="min-w-0">
                <p class="text-[10px] font-semibold tracking-[0.12em] text-muted uppercase">
                  {VirtualStageWeb.ViewModels.date_label(booking.trip.departure_time)}
                </p>

                <h2 class="mt-0.5 truncate font-display text-base font-bold text-brand-slate">
                  {booking.trip.origin_name}
                  <span class="text-brand-cyan-deep">→</span> {booking.trip.destination_name}
                </h2>

                <p class="mt-1 text-[11px] text-muted">
                  {booking.traveler.full_name} · {booking.seats_booked} seat(s) · {booking.trip.fuel_share_price_kes} KES / seat
                </p>
              </div>

              <span class="flex shrink-0 items-center gap-2">
                <span class="rounded-full bg-emerald-50 px-2.5 py-1 text-[10px] font-bold text-emerald-700 ring-1 ring-emerald-200">
                  Completed
                </span>
                <span class="text-[10px] font-semibold text-muted">Details</span>
                <.icon
                  name="hero-chevron-down"
                  class="size-4 text-muted transition group-open:rotate-180"
                />
              </span>
            </summary>

            <div class="border-t border-slate-100 px-4 pb-4 pt-3">
              <div class="grid grid-cols-3 gap-2 text-[10px]">
                <div>
                  <p class="text-muted">CO₂</p>

                  <p class="font-semibold text-brand-slate">{booking.co2_saved_kg || 0} kg</p>
                </div>

                <div>
                  <p class="text-muted">Acceptance fee</p>

                  <p class="font-semibold text-brand-slate">
                    {if Decimal.equal?(
                          booking.driver_fee_paid_kes || Decimal.new("0.00"),
                          Decimal.new("0.00")
                        ),
                        do: "Free",
                        else: "#{money(booking.driver_fee_paid_kes)} KES"}
                  </p>
                </div>

                <div class="text-right">
                  <.link
                    navigate={~p"/rides/#{booking.id}"}
                    class="font-bold text-brand-cyan-deep underline underline-offset-2"
                  >
                    View receipt
                  </.link>
                </div>
              </div>
            </div>
          </details>
        </div>

        <p class="mt-6 rounded-2xl bg-app-mist px-4 py-3 text-[11px] leading-relaxed text-muted">
          You pay one non-refundable virtual-stage fee per published stage; accepting matches is
          free. The fuel share is paid directly to your Lipa na Pochi number and is not platform
          earnings.
        </p>
      </div>
      <PC.bottom_nav active={:trips} role={@role} badges={Transit.driver_nav_badges(@user)} />
    </div>
    """
  end
end
