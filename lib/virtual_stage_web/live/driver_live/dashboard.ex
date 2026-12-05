defmodule VirtualStageWeb.DriverLive.Dashboard do
  @moduledoc """
  Driver console: incoming match requests (accept/decline with stage fee), the
  active rides list and the published virtual stages.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Billing, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user

    if connected?(socket) do
      Transit.subscribe_driver(user.id)
      Phoenix.PubSub.subscribe(VirtualStage.PubSub, "driver_verification:#{user.id}")
    end

    {:ok,
     socket
     |> assign(:page_title, "Driver dashboard")
     |> assign(:user, user)
     |> assign(:ready?, Accounts.driver_ready?(user))
     |> assign(:topup, nil)
     |> assign(:pending_accept, nil)
     |> reload()}
  end

  def handle_event("accept", %{"booking-id" => booking_id}, socket) do
    case Transit.accept_booking(socket.assigns.user, booking_id) do
      {:ok, booking} ->
        {:noreply,
         socket
         |> assign(:topup, nil)
         |> assign(:pending_accept, nil)
         |> reload()
         |> put_flash(
           :info,
           "Match confirmed. Share the handshake PIN at #{booking.trip.origin_name}."
         )
         |> push_navigate(to: "/rides/#{booking.id}")}

      {:error, {:insufficient_funds, fee, balance, :driver}} ->
        {:noreply,
         socket
         |> assign(:pending_accept, booking_id)
         |> assign(:topup, %{fee: fee, balance: balance, shortfall: Decimal.sub(fee, balance)})}

      {:error, :seat_taken} ->
        {:noreply,
         socket |> reload() |> put_flash(:error, "A seat was taken. The request is now void.")}

      {:error, reason} ->
        {:noreply,
         socket |> reload() |> put_flash(:error, "Could not accept: #{inspect(reason)}")}
    end
  end

  def handle_event("decline", %{"booking-id" => booking_id}, socket) do
    case Transit.decline_booking(socket.assigns.user, booking_id) do
      {:ok, _booking} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:info, "Declined. The traveler's stage fee was refunded automatically.")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not decline: #{inspect(reason)}")}
    end
  end

  def handle_event("topup", _params, socket) do
    case Billing.create_topup(socket.assigns.user, socket.assigns.topup.shortfall) do
      {:ok, checkout} ->
        {:noreply,
         socket
         |> assign(:topup, Map.put(socket.assigns.topup, :checkout, checkout))
         |> put_flash(:info, "STK push sent. Complete it and then retry the match.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not start the M-Pesa top up.")}
    end
  end

  def handle_event("simulate_mpesa", _params, socket) do
    case socket.assigns.topup[:checkout] do
      nil ->
        {:noreply, socket}

      checkout ->
        case Billing.simulate_checkout(checkout.checkout_request_id) do
          {:ok, _} ->
            booking_id = socket.assigns.pending_accept

            socket =
              socket
              |> assign(:topup, nil)
              |> reload()
              |> put_flash(:info, "Wallet topped up. Retrying the match…")

            if booking_id do
              handle_event("accept", %{"booking-id" => booking_id}, socket)
            else
              {:noreply, socket}
            end

          {:error, _} ->
            {:noreply, put_flash(socket, :error, "Payment confirmation failed.")}
        end
    end
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  def handle_info({:verification_status, :reset, _verification}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "Your driver verification was reset. Please submit it again.")
     |> push_navigate(to: "/driver/verify")}
  end

  def handle_info({event, _booking}, socket)
      when event in [:new_booking_request, :booking_accepted, :booking_declined] do
    {:noreply, reload(socket)}
  end

  def handle_info({:wallet_updated, _user_id}, socket) do
    {:noreply, socket}
  end

  defp reload(socket) do
    user = socket.assigns.user

    socket
    |> assign(:pending, Transit.pending_requests_for(user))
    |> assign(:active_rides, Transit.list_bookings_for_driver(user))
    |> assign(:trips, Transit.list_trips_for_driver(user))
    |> assign(:completed_count, Transit.completed_rides_for_driver(user))
    |> assign(:wallet, user.wallet_balance_kes)
    |> assign(:credits, user.free_driver_credits)
  end

  defp setup_path(user) do
    cond do
      user.kyc_status != :verified ->
        "/driver/verify"

      is_nil(Transit.get_vehicle_for(user)) or is_nil(user.pochi_phone_number) ->
        "/onboarding?role=driver"

      true ->
        "/driver/create"
    end
  end

  defp nav_path("drive", _), do: "/driver"
  defp nav_path("wallet", _), do: "/wallet"

  defp nav_path("ride", user) do
    case Transit.active_ride_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path(_, _), do: "/explore"

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-white/70 uppercase">
              Driver console
            </p>
            <h1 class="mt-1 font-display text-2xl font-extrabold">
              {first_name(@user.full_name)}'s stages
            </h1>
          </div>
          <.link
            navigate={setup_path(@user)}
            class="rounded-full bg-white px-3 py-2 text-xs font-bold text-brand-cyan-deep"
          >
            {if @ready?, do: "+ New stage", else: "Complete setup"}
          </.link>
        </div>

        <div class="mt-4 grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/15 px-3 py-2.5">
            <p class="text-xs text-white/70">Wallet</p>
            <p class="font-display text-lg font-bold tabular-nums">{@wallet} KES</p>
          </div>
          <div class="rounded-2xl bg-white/15 px-3 py-2.5">
            <p class="text-xs text-white/70">Free matches</p>
            <p class="font-display text-lg font-bold tabular-nums">{@credits}</p>
          </div>
          <div class="rounded-2xl bg-white/15 px-3 py-2.5">
            <p class="text-xs text-white/70">Completed</p>
            <p class="font-display text-lg font-bold tabular-nums">{@completed_count}</p>
          </div>
        </div>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <div
          :if={!@ready?}
          class="mb-4 rounded-2xl bg-amber-50 p-4 text-sm text-amber-800 ring-1 ring-amber-200"
        >
          Finish driver setup (selfie verification, vehicle and Pochi number) to
          accept matches.
          <.link
            navigate={
              if @user.kyc_status != :verified,
                do: "/driver/verify",
                else: "/onboarding?role=driver"
            }
            class="font-semibold underline"
          >
            Complete setup
          </.link>
        </div>

        <section>
          <div class="flex items-center justify-between">
            <h2 class="font-display text-base font-bold text-brand-slate">Match requests</h2>
            <span class="rounded-full bg-brand-cyan-soft px-2.5 py-1 text-xs font-semibold text-brand-cyan-deep">
              {length(@pending)} waiting
            </span>
          </div>

          <div
            :if={@pending == []}
            class="mt-3 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            No requests yet. Share your stage link on WhatsApp to fill seats.
          </div>

          <div :if={@pending != []} class="mt-3 space-y-3">
            <article
              :for={booking <- @pending}
              id={"request-#{booking.id}"}
              class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100"
            >
              <div class="flex items-start justify-between gap-3">
                <div class="flex items-center gap-3">
                  <PC.avatar
                    initials={VirtualStageWeb.ViewModels.initials(booking.traveler.full_name)}
                    tone={VirtualStageWeb.ViewModels.tone_for(booking.traveler.id)}
                  />
                  <div>
                    <p class="font-display text-sm font-bold text-brand-slate">
                      {booking.traveler.full_name}
                    </p>
                    <p class="text-xs text-muted">
                      {booking.seats_booked} seat(s) · {Enum.join(booking.selected_seats, ", ")}
                    </p>
                    <p class="mt-0.5 text-xs text-muted">
                      {booking.trip.origin_name} → {booking.trip.destination_name}
                    </p>
                  </div>
                </div>
                <p class="rounded-full bg-white px-2.5 py-1 text-xs font-semibold text-brand-slate ring-1 ring-slate-200">
                  {VirtualStageWeb.ViewModels.time_hhmm(booking.trip.departure_time)}
                </p>
              </div>

              <div class="mt-3 flex gap-2">
                <button
                  type="button"
                  phx-click="accept"
                  phx-value-booking-id={booking.id}
                  phx-disable-with="Accepting…"
                  class="min-h-11 flex-1 rounded-full bg-brand-slate py-2.5 text-sm font-semibold text-white"
                >
                  Accept · {Billing.driver_fee()} KES fee
                </button>
                <button
                  type="button"
                  phx-click="decline"
                  phx-value-booking-id={booking.id}
                  class="min-h-11 rounded-full bg-white px-4 py-2.5 text-sm font-semibold text-rose-600 ring-1 ring-slate-200"
                >
                  Decline
                </button>
              </div>
            </article>
          </div>
        </section>

        <section class="mt-6">
          <h2 class="font-display text-base font-bold text-brand-slate">Active rides</h2>

          <div
            :if={@active_rides == []}
            class="mt-3 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            Nothing on the road right now.
          </div>

          <div :if={@active_rides != []} class="mt-3 space-y-2">
            <a
              :for={booking <- @active_rides}
              href={"/rides/#{booking.id}"}
              class="flex items-center justify-between rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100"
            >
              <div>
                <p class="font-display text-sm font-bold text-brand-slate">
                  {booking.traveler.full_name}
                </p>
                <p class="text-xs text-muted">
                  {booking.trip.origin_name} → {booking.trip.destination_name} · {status_label(
                    booking.status
                  )}
                </p>
              </div>
              <.icon name="hero-chevron-right" class="size-4 text-slate-400" />
            </a>
          </div>
        </section>

        <section class="mt-6">
          <h2 class="font-display text-base font-bold text-brand-slate">Published stages</h2>

          <div
            :if={@trips == []}
            class="mt-3 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            You have not published a virtual stage yet. <.link
              navigate="/driver/create"
              class="font-semibold text-brand-slate underline"
            >Create one</.link>.
          </div>

          <div :if={@trips != []} class="mt-3 space-y-2">
            <article :for={trip <- @trips} class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
              <div class="flex items-start justify-between">
                <div>
                  <p class="font-display text-sm font-bold text-brand-slate">
                    {trip.origin_name} → {trip.destination_name}
                  </p>
                  <p class="text-xs text-muted">
                    {VirtualStageWeb.ViewModels.time_hhmm(trip.departure_time)} · {trip.available_seats}/{trip.total_seats} seats open
                  </p>
                </div>
                <span class="rounded-full bg-white px-2.5 py-1 text-xs font-semibold text-brand-slate ring-1 ring-slate-200">
                  {trip.status}
                </span>
              </div>

              <div class="mt-2 flex items-center gap-3 text-xs">
                <a href={"/trip/#{trip.id}"} class="font-semibold text-brand-cyan-deep">Share preview</a>
                <span class="text-muted">{trip.fuel_share_price_kes} KES / seat</span>
              </div>
            </article>
          </div>
        </section>
      </div>

      <div
        :if={@topup}
        class="fixed inset-0 z-50 flex items-end justify-center bg-slate-900/50 px-0 sm:px-4"
      >
        <div class="w-full max-w-[430px] rounded-t-[32px] bg-white px-5 pt-5 pb-8 shadow-2xl">
          <h2 class="font-display text-xl font-bold text-brand-slate">Cover the driver stage fee</h2>
          <p class="mt-1 text-sm text-muted">
            Your wallet is short by <span class="font-semibold text-brand-slate">{@topup.shortfall} KES</span>.
            Top up with M-Pesa to accept this match.
          </p>

          <button
            :if={!@topup[:checkout]}
            type="button"
            phx-click="topup"
            phx-disable-with="Sending STK push…"
            class="mt-4 min-h-12 w-full rounded-full bg-brand-cyan py-3 text-sm font-bold text-white"
          >
            Send M-Pesa STK push
          </button>

          <button
            :if={@topup[:checkout]}
            type="button"
            phx-click="simulate_mpesa"
            class="mt-4 min-h-12 w-full rounded-full bg-brand-slate py-3 text-sm font-semibold text-white"
          >
            Simulate M-Pesa confirmation
          </button>

          <button
            type="button"
            phx-click="goto"
            phx-value-screen="drive"
            class="mt-3 min-h-11 w-full rounded-full text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            Not now
          </button>
        </div>
      </div>

      <PC.bottom_nav active={:drive} role={@role} />
    </div>
    """
  end

  defp first_name(nil), do: "Driver"
  defp first_name(name), do: name |> String.split() |> List.first()

  defp status_label(:accepted), do: "meetup pending"
  defp status_label(:in_transit), do: "on the road"
  defp status_label(:completed), do: "completed"
  defp status_label(other), do: to_string(other)
end
