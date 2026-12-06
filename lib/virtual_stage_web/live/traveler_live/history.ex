defmodule VirtualStageWeb.TravelerLive.History do
  @moduledoc """
  Rider ride history and receipt index.

  Shows active requests, completed receipts and cancelled/declined rides for the
  signed-in traveller. Every row links back to the ride screen so completed
  receipts and ratings can be reopened.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.Transit
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user
    bookings = Transit.list_bookings_for_traveler(user)

    {:ok,
     socket
     |> assign(:page_title, "Ride history")
     |> assign(:user, user)
     |> assign(:bookings, bookings)
     |> assign(:active_bookings, Enum.filter(bookings, &active_status?/1))
     |> assign(:completed_bookings, Enum.filter(bookings, &(&1.status == :completed)))
     |> assign(:closed_bookings, Enum.filter(bookings, &closed_status?/1))}
  end

  defp active_status?(booking),
    do: booking.status in [:pending_payment, :pending_driver, :accepted, :in_transit]

  defp closed_status?(booking), do: booking.status in [:declined, :cancelled]

  defp status_label(:pending_payment), do: "Awaiting payment"
  defp status_label(:pending_driver), do: "Waiting for driver"
  defp status_label(:accepted), do: "Driver confirmed"
  defp status_label(:in_transit), do: "On the road"
  defp status_label(:completed), do: "Completed"
  defp status_label(:declined), do: "Declined"
  defp status_label(:cancelled), do: "Cancelled"
  defp status_label(status), do: to_string(status)

  defp status_class(status) when status in [:accepted, :in_transit, :completed],
    do: "bg-emerald-50 text-emerald-700 ring-emerald-200"

  defp status_class(status) when status in [:pending_payment, :pending_driver],
    do: "bg-amber-50 text-amber-700 ring-amber-200"

  defp status_class(_status), do: "bg-slate-100 text-slate-600 ring-slate-200"

  defp action_label(%{status: :completed}), do: "View receipt"
  defp action_label(%{status: status}) when status in [:accepted, :in_transit], do: "Open ride"
  defp action_label(%{status: :pending_driver}), do: "View request"
  defp action_label(%{status: :pending_payment}), do: "Complete payment"
  defp action_label(_booking), do: "View details"

  defp money(value), do: VirtualStageWeb.ViewModels.money(value)

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />

      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-7 pb-9 text-brand-slate shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="flex items-start justify-between gap-3">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-slate/60 uppercase">
              Your rides
            </p>

            <h1 class="mt-1 font-display text-2xl leading-tight font-extrabold">
              Ride history
            </h1>

            <p class="mt-1.5 max-w-[290px] text-sm leading-snug text-brand-slate/75">
              Reopen an active ride, find a completed receipt, or review a cancelled request.
            </p>
          </div>

          <PC.avatar
            initials={VirtualStageWeb.ViewModels.initials(@user.full_name)}
            tone={VirtualStageWeb.ViewModels.tone_for(@user.id)}
            size="md"
            ring
          />
        </div>

        <div class="mt-5 grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/20 px-3 py-2.5">
            <p class="text-[10px] text-brand-slate/60">Completed</p>
            <p class="font-display text-lg font-bold tabular-nums">{length(@completed_bookings)}</p>
          </div>
          <div class="rounded-2xl bg-white/20 px-3 py-2.5">
            <p class="text-[10px] text-brand-slate/60">Active</p>
            <p class="font-display text-lg font-bold tabular-nums">{length(@active_bookings)}</p>
          </div>
          <div class="rounded-2xl bg-white/20 px-3 py-2.5">
            <p class="text-[10px] text-brand-slate/60">Closed</p>
            <p class="font-display text-lg font-bold tabular-nums">{length(@closed_bookings)}</p>
          </div>
        </div>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <div
          :if={@bookings == []}
          class="rounded-3xl bg-app-mist p-8 text-center ring-1 ring-slate-100"
        >
          <span class="mx-auto grid size-14 place-items-center rounded-2xl bg-white text-brand-cyan-deep shadow-sm">
            <.icon name="hero-clock" class="size-7" />
          </span>

          <p class="mt-4 font-display text-base font-bold text-brand-slate">No rides yet</p>

          <p class="mt-1 text-sm leading-relaxed text-muted">
            Your stage requests, completed receipts and cancelled rides will appear here.
          </p>

          <.link
            navigate="/explore"
            class="mt-4 inline-flex min-h-11 items-center rounded-full bg-brand-slate px-5 text-sm font-semibold text-white"
          >
            Find your first stage
          </.link>
        </div>

        <section :if={@active_bookings != []}>
          <div class="flex items-center justify-between">
            <h2 class="font-display text-base font-bold text-brand-slate">Active & pending</h2>
            <span class="rounded-full bg-app-mist px-2.5 py-1 text-[10px] font-semibold text-muted">
              {length(@active_bookings)}
            </span>
          </div>

          <div class="mt-3 space-y-3">
            <.ride_row :for={booking <- @active_bookings} booking={booking} />
          </div>
        </section>

        <section :if={@completed_bookings != []} class={[@active_bookings != [] && "mt-6"]}>
          <div class="flex items-center justify-between">
            <h2 class="font-display text-base font-bold text-brand-slate">Completed receipts</h2>
            <span class="rounded-full bg-emerald-50 px-2.5 py-1 text-[10px] font-semibold text-emerald-700">
              {length(@completed_bookings)}
            </span>
          </div>

          <div class="mt-3 space-y-3">
            <.ride_row :for={booking <- @completed_bookings} booking={booking} />
          </div>
        </section>

        <section :if={@closed_bookings != []} class="mt-6">
          <div class="flex items-center justify-between">
            <h2 class="font-display text-base font-bold text-brand-slate">Cancelled & declined</h2>
            <span class="rounded-full bg-app-mist px-2.5 py-1 text-[10px] font-semibold text-muted">
              {length(@closed_bookings)}
            </span>
          </div>

          <div class="mt-3 space-y-3">
            <.ride_row :for={booking <- @closed_bookings} booking={booking} />
          </div>
        </section>

        <div class="mt-6 flex items-center justify-between rounded-2xl bg-app-mist px-4 py-3 text-xs">
          <span class="text-muted">Wallet and receipts are always available here.</span>

          <.link
            href={~p"/wallet"}
            class="font-semibold text-brand-slate underline underline-offset-2"
          >
            Wallet
          </.link>
        </div>
      </div>

      <PC.bottom_nav active={:history} role={@role} />
    </div>
    """
  end

  attr :booking, :map, required: true

  defp ride_row(assigns) do
    trip = assigns.booking.trip
    departure = trip && trip.departure_time

    assigns =
      assigns
      |> assign(:trip, trip)
      |> assign(:departure, departure)

    ~H"""
    <article class="rounded-3xl bg-white p-4 shadow-sm ring-1 ring-slate-100 transition hover:-translate-y-0.5 hover:shadow-md">
      <div class="flex items-start justify-between gap-3">
        <div class="min-w-0">
          <p class="text-[10px] font-semibold tracking-[0.12em] text-muted uppercase">
            {if @departure, do: VirtualStageWeb.ViewModels.date_label(@departure), else: "Stage"}
          </p>

          <h3 class="mt-0.5 truncate font-display text-base font-bold text-brand-slate">
            {@trip && @trip.origin_name}
            <span class="text-brand-cyan-deep">→</span>
            {@trip && @trip.destination_name}
          </h3>

          <p class="mt-1 text-[11px] text-muted">
            {if @departure, do: VirtualStageWeb.ViewModels.time_hhmm(@departure), else: ""} · {@booking.seats_booked} seat(s)
            <span :if={@trip && @trip.driver}>· {@trip.driver.full_name}</span>
          </p>
        </div>

        <span class={[
          "shrink-0 rounded-full px-2.5 py-1 text-[10px] font-bold ring-1",
          status_class(@booking.status)
        ]}>
          {status_label(@booking.status)}
        </span>
      </div>

      <div class="mt-3 flex items-center justify-between gap-3 border-t border-slate-100 pt-3">
        <div class="min-w-0">
          <p class="text-[10px] text-muted">Matchmaking fee</p>
          <p class="font-display text-sm font-bold text-brand-slate">
            {money(@booking.traveler_fee_paid_kes || 0)} KES
          </p>
        </div>

        <.link
          navigate={~p"/rides/#{@booking.id}"}
          class="min-h-9 shrink-0 rounded-full bg-brand-slate px-4 text-[11px] font-bold text-white"
        >
          {action_label(@booking)}
          <.icon name="hero-arrow-right" class="ml-1 inline size-3.5" />
        </.link>
      </div>
    </article>
    """
  end
end
