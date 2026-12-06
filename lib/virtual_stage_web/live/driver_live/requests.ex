defmodule VirtualStageWeb.DriverLive.Requests do
  @moduledoc """
  Driver match-request queue.

  Matching ends when the driver accepts; this screen keeps incoming requests and
  active trips in one place so a driver never has to hunt through the dashboard.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.Transit
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user

    if connected?(socket), do: Transit.subscribe_driver(user.id)

    {:ok,
     socket
     |> assign(:page_title, "Match requests")
     |> assign(:user, user)
     |> reload()
     |> schedule_tick()}
  end

  def handle_event("accept", %{"booking-id" => booking_id}, socket) do
    case Transit.accept_booking(socket.assigns.user, booking_id) do
      {:ok, booking} ->
        {:noreply,
         socket
         |> put_flash(:info, "Match accepted. Verify the handshake PIN at the stage.")
         |> push_navigate(to: "/rides/#{booking.id}")}

      {:error, :seat_taken} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:error, "A seat was already taken. That request is no longer valid.")}

      {:error, :invalid_status} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:error, "That request is no longer available.")}

      {:error, :not_authorized} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:error, "You are not allowed to accept that request.")}

      {:error, _reason} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:error, "Could not accept this request. Refresh and try again.")}
    end
  end

  def handle_event("decline", %{"booking-id" => booking_id}, socket) do
    case Transit.decline_booking(socket.assigns.user, booking_id) do
      {:ok, _booking} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:info, "Request declined. The rider was refunded automatically.")}

      {:error, :invalid_status} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:error, "That request is no longer available.")}

      {:error, :not_authorized} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:error, "You are not allowed to decline that request.")}

      {:error, _reason} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:error, "Could not decline this request. Refresh and try again.")}
    end
  end

  def handle_info({event, _booking}, socket)
      when event in [:new_booking_request, :booking_accepted, :booking_declined] do
    {:noreply, reload(socket)}
  end

  def handle_info({:booking_cancelled, _booking}, socket), do: {:noreply, reload(socket)}

  def handle_info({event, _payload}, socket) when event in [:stage_updated, :trip_activated],
    do: {:noreply, reload(socket)}

  def handle_info(:tick, socket) do
    {:noreply, socket |> assign(:now, DateTime.utc_now()) |> schedule_tick()}
  end

  def handle_info(_message, socket), do: {:noreply, socket}

  defp schedule_tick(socket) do
    if Phoenix.LiveView.connected?(socket), do: Process.send_after(self(), :tick, 1000)
    socket
  end

  defp reload(socket) do
    user = socket.assigns.user

    socket
    |> assign(:now, DateTime.utc_now())
    |> assign(:pending, Transit.pending_requests_for(user))
    |> assign(:active_rides, Transit.list_bookings_for_driver(user))
  end

  defp time_left(booking, now) do
    deadline = DateTime.add(booking.inserted_at, 15 * 60, :second)
    max(DateTime.diff(deadline, now, :second), 0)
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-7 pb-9 text-brand-slate shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="flex items-start justify-between gap-3">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-slate/60 uppercase">
              Driver console
            </p>

            <h1 class="mt-1 font-display text-2xl leading-tight font-extrabold">Match requests</h1>

            <p class="mt-1.5 max-w-[290px] text-sm leading-snug text-brand-slate/75">
              Accept a rider to lock their seat. Matching ends the moment you accept.
            </p>
          </div>

          <span class="grid size-11 shrink-0 place-items-center rounded-full bg-white/20">
            <.icon name="hero-bolt" class="size-5" />
          </span>
        </div>

        <div class="mt-5 grid grid-cols-2 gap-3">
          <div class="rounded-2xl bg-white/20 px-3 py-2.5">
            <p class="text-[10px] text-brand-slate/60">Waiting now</p>

            <p class="font-display text-lg font-bold tabular-nums">{length(@pending)}</p>
          </div>

          <div class="rounded-2xl bg-white/20 px-3 py-2.5">
            <p class="text-[10px] text-brand-slate/60">Active trips</p>

            <p class="font-display text-lg font-bold tabular-nums">{length(@active_rides)}</p>
          </div>
        </div>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <section>
          <div class="flex items-center justify-between gap-3">
            <h2 class="font-display text-base font-bold text-brand-slate">Incoming requests</h2>

            <span class="rounded-full bg-app-mist px-2.5 py-1 text-[10px] font-semibold text-muted">
              {length(@pending)}
            </span>
          </div>

          <div
            :if={@pending == []}
            class="mt-4 rounded-3xl bg-app-mist p-7 text-center ring-1 ring-slate-100"
          >
            <span class="mx-auto grid size-12 place-items-center rounded-2xl bg-white text-brand-cyan-deep">
              <.icon name="hero-bolt" class="size-6" />
            </span>

            <p class="mt-3 font-display text-sm font-bold text-brand-slate">No requests right now</p>

            <p class="mt-1 text-xs leading-relaxed text-muted">
              Publish a stage so riders can request seats on your route.
            </p>

            <.link
              navigate="/driver/create"
              class="mt-4 inline-flex min-h-11 items-center rounded-full bg-brand-slate px-5 text-sm font-semibold text-white"
            >
              Enter a Stage
            </.link>
          </div>

          <div :if={@pending != []} class="mt-4 space-y-4">
            <article
              :for={booking <- @pending}
              id={"request-#{booking.id}"}
              class="rounded-3xl bg-white p-4 shadow-sm ring-1 ring-slate-100"
            >
              <div class="flex items-start justify-between gap-3">
                <div class="flex min-w-0 items-center gap-3">
                  <PC.avatar
                    initials={VirtualStageWeb.ViewModels.initials(booking.traveler.full_name)}
                    tone={VirtualStageWeb.ViewModels.tone_for(booking.traveler.id)}
                  />
                  <div class="min-w-0">
                    <p class="truncate font-display text-sm font-bold text-brand-slate">
                      {booking.traveler.full_name}
                    </p>

                    <p class="mt-0.5 text-[11px] text-muted">
                      {booking.seats_booked} seat(s) · {Enum.join(booking.selected_seats, ", ")}
                    </p>

                    <p class="mt-0.5 truncate text-[11px] text-muted">
                      {booking.trip.origin_name} → {booking.trip.destination_name}
                    </p>
                  </div>
                </div>

                <div class="shrink-0 text-right">
                  <p class="font-display text-xs font-bold text-brand-slate">
                    {VirtualStageWeb.ViewModels.time_hhmm(booking.trip.departure_time)}
                  </p>

                  <p class="mt-1 text-[10px] text-muted">{time_left(booking, @now)}s left</p>
                </div>
              </div>

              <div class="mt-3 flex gap-2 border-t border-slate-100 pt-3">
                <button
                  type="button"
                  phx-click="accept"
                  phx-value-booking-id={booking.id}
                  phx-disable-with="Accepting..."
                  class="min-h-11 flex-1 rounded-full bg-brand-slate py-2.5 text-sm font-semibold text-white"
                >
                  Accept
                </button>

                <button
                  type="button"
                  phx-click="decline"
                  phx-value-booking-id={booking.id}
                  phx-disable-with="Declining..."
                  class="min-h-11 rounded-full bg-white px-4 py-2.5 text-sm font-semibold text-rose-600 ring-1 ring-rose-200"
                >
                  Decline
                </button>
              </div>
            </article>
          </div>
        </section>

        <section :if={@active_rides != []} class="mt-6">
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
                  {if booking.status == :in_transit, do: "On the road", else: "Meetup pending"}
                </p>
              </div>
              <.icon name="hero-arrow-right" class="size-4 shrink-0 text-brand-cyan-deep" />
            </.link>
          </div>
        </section>
        <PC.bottom_nav active={:requests} role={@role} badges={Transit.driver_nav_badges(@user)} />
      </div>
    </div>
    """
  end
end
