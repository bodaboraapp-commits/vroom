defmodule VirtualStageWeb.RideLive.Active do
  @moduledoc """
  The physical meetup screen.

  Security invariants enforced here:
    * the traveler's 4 digit `meetup_pin` is only assigned when the viewer is the
      traveler, never the driver;
    * the driver's `pochi_phone_number` is only loaded into the traveler socket
      after `pin_verified_at` is set.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Billing, Chat, Impact, Integrations, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(%{"id" => booking_id}, _session, socket) do
    user = socket.assigns.current_user

    case safe_booking(booking_id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "That ride could not be found.")
         |> push_navigate(to: fallback_path(socket))}

      booking ->
        mount_booking(socket, user, booking)
    end
  end

  # Both riders and drivers use this screen for their own booking; anything
  # else (stranger, missing booking) goes back to that role's home screen.
  defp fallback_path(socket) do
    if socket.assigns[:role] == "driver", do: "/driver", else: "/explore"
  end

  defp safe_booking(booking_id) do
    case Ecto.UUID.cast(booking_id) do
      {:ok, uuid} ->
        try do
          Transit.get_booking_with_trip!(uuid)
        rescue
          Ecto.NoResultsError -> nil
        end

      :error ->
        nil
    end
  end

  defp mount_booking(socket, user, booking) do
    if Transit.participant?(booking, user) do
      if connected?(socket) do
        Transit.subscribe(booking.id)
        schedule_tick(booking)
      end

      role = if Transit.is_driver?(booking, user), do: :driver, else: :traveler

      {:ok,
       socket
       |> assign(:page_title, "Your ride")
       |> assign(:user, user)
       |> assign(:role, role)
       |> assign(:booking, booking)
       |> assign(:driver_view, driver_view(booking, role))
       |> assign(:driver_contact, driver_contact(booking, role))
       |> assign(:traveler_view, traveler_anonymous_view(booking, role))
       |> assign(:receipt, receipt_for(booking, user))
       |> assign(:traveler_pin, if(role == :traveler, do: booking.meetup_pin))
       |> assign(:pochi, pochi_for(role, booking))
       |> assign(:seconds_left, seconds_left(booking))
       |> assign(:pin_buffer, "")
       |> assign(:pin_error, nil)
       |> assign(:chat_error, nil)
       |> assign(:rating, 0)
       |> assign(:rated?, false)
       |> assign(:rating_error, nil)
       |> assign(:topup, nil)
       |> assign(:payment_simulated, false)
       |> assign(
         :payment_demo,
         Application.get_env(:virtual_stage, :environment) in [:dev, :test] or
           Application.get_env(:virtual_stage, :demo_mode, false)
       )
       |> assign(:payments_live?, Integrations.payment_configured?())
       |> assign(:payment_check_message, nil)
       |> stream(:messages, Chat.list_messages(booking))}
    else
      {:ok,
       socket
       |> put_flash(:error, "That ride is not yours to view.")
       |> push_navigate(to: fallback_path(socket))}
    end
  end

  ## Timer

  defp schedule_tick(%{status: :pending_driver}) do
    Process.send_after(self(), :tick, 1_000)
  end

  defp schedule_tick(%{status: :pending_payment}) do
    Process.send_after(self(), :refresh, 3_000)
  end

  defp schedule_tick(_), do: :ok

  def handle_info(:tick, socket) do
    booking = socket.assigns.booking

    if booking.status == :pending_driver do
      seconds = seconds_left(booking)

      if seconds <= 0 do
        # Let the Oban worker transition it; poll once more shortly after.
        Process.send_after(self(), :refresh, 1_500)
      else
        Process.send_after(self(), :tick, 1_000)
      end

      {:noreply, assign(socket, :seconds_left, max(seconds, 0))}
    else
      {:noreply, socket}
    end
  end

  def handle_info(:refresh, socket) do
    socket = reload(socket)

    if socket.assigns.booking.status == :pending_payment,
      do: Process.send_after(self(), :refresh, 5_000)

    {:noreply, socket}
  end

  ## PubSub

  def handle_info({:pin_verified, _booking}, socket), do: {:noreply, reload(socket)}

  def handle_info({:booking_created, _booking}, socket), do: {:noreply, reload(socket)}

  def handle_info({:booking_payment_pending, _booking}, socket), do: {:noreply, reload(socket)}

  def handle_info({:booking_accepted, _booking}, socket), do: {:noreply, reload(socket)}

  def handle_info({:booking_declined, _booking}, socket) do
    {:noreply,
     socket
     |> reload()
     |> put_flash(:info, "This match was declined. Any stage fee was refunded automatically.")}
  end

  def handle_info({:new_message, message}, socket) do
    {:noreply, stream_insert(socket, :messages, message)}
  end

  def handle_info({:booking_completed, _booking}, socket), do: {:noreply, reload(socket)}

  ## Meetup PIN (driver keypad)

  def handle_event("driver_pin_digit", %{"digit" => digit}, socket) do
    buffer = socket.assigns.pin_buffer <> digit

    if String.length(buffer) > 4 do
      {:noreply, socket}
    else
      {:noreply, assign(socket, :pin_buffer, buffer)}
    end
  end

  def handle_event("driver_pin_clear", _params, socket) do
    {:noreply, socket |> assign(:pin_buffer, "") |> assign(:pin_error, nil)}
  end

  def handle_event("driver_pin_verify", _params, socket) do
    booking = socket.assigns.booking

    point =
      case socket.assigns[:last_location] do
        {lat, lng} -> VirtualStage.RouteCatalog.point_from_lat_lng(lat, lng)
        _ -> nil
      end

    case Transit.verify_meetup_pin(
           socket.assigns.user,
           booking.id,
           socket.assigns.pin_buffer,
           point
         ) do
      {:ok, booking} ->
        {:noreply,
         socket
         |> assign(:booking, Transit.get_booking_with_trip!(booking.id))
         |> assign(:pin_buffer, "")
         |> assign(:pin_error, nil)
         |> put_flash(:info, "PIN verified. Pochi card unlocked for the traveler.")}

      {:error, {:invalid_pin, remaining}} ->
        {:noreply,
         socket
         |> assign(:pin_buffer, "")
         |> assign(
           :pin_error,
           "Wrong PIN. #{remaining} attempt(s) left before the match is locked."
         )}

      {:error, :pin_locked} ->
        {:noreply,
         socket
         |> assign(:pin_buffer, "")
         |> assign(:pin_error, "Too many attempts. Support has been notified.")}

      {:error, :not_ready} ->
        {:noreply,
         socket
         |> assign(:pin_buffer, "")
         |> assign(:pin_error, "This ride is not at the meetup stage yet.")}

      {:error, :not_authorized} ->
        {:noreply, put_flash(socket, :error, "Only the driver can verify the PIN.")}

      {:error, _reason} ->
        {:noreply, assign(socket, :pin_error, "Could not verify that PIN. Try again.")}
    end
  end

  ## Chat

  def handle_event("send_message", %{"content" => content}, socket) do
    booking = socket.assigns.booking

    case Chat.send_message(booking, socket.assigns.user, content) do
      {:ok, message} ->
        {:noreply, socket |> assign(:chat_error, nil) |> stream_insert(:messages, message)}

      {:error, :not_authorized} ->
        {:noreply, assign(socket, :chat_error, "You are not a participant in this ride.")}

      {:error, _reason} ->
        {:noreply, assign(socket, :chat_error, "Message could not be sent.")}
    end
  end

  ## Driver accepts/declines inline

  def handle_event("accept", _params, socket) do
    case Transit.accept_booking(socket.assigns.user, socket.assigns.booking.id) do
      {:ok, _} ->
        {:noreply,
         reload(socket) |> put_flash(:info, "Match accepted. Verify the PIN at the stage.")}

      {:error, :insufficient_funds} = error ->
        {:noreply, assign(socket, :topup, error)}

      {:error, _} ->
        {:noreply, socket |> reload() |> put_flash(:error, "Could not accept this match.")}
    end
  end

  def handle_event("decline", _params, socket) do
    case Transit.decline_booking(socket.assigns.user, socket.assigns.booking.id) do
      {:ok, _} ->
        {:noreply, reload(socket) |> put_flash(:info, "Declined. The traveler was refunded.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not decline this match.")}
    end
  end

  ## Completion + rating

  def handle_event("complete", _params, socket) do
    case Transit.complete_booking(socket.assigns.user, socket.assigns.booking.id) do
      {:ok, _} -> {:noreply, reload(socket) |> put_flash(:info, "Ride completed. Asante!")}
      {:error, _} -> {:noreply, put_flash(socket, :error, "Could not complete the ride.")}
    end
  end

  def handle_event("rate_star", %{"rating" => rating}, socket) do
    {:noreply, assign(socket, :rating, String.to_integer(rating))}
  end

  def handle_event("rate", %{"comment" => comment}, socket) do
    booking = socket.assigns.booking
    rating = socket.assigns.rating

    if rating == 0 do
      {:noreply, assign(socket, :rating_error, "Pick a star rating first.")}
    else
      case Transit.rate_booking(socket.assigns.user, booking, %{rating: rating, comment: comment}) do
        {:ok, _review} ->
          {:noreply,
           socket
           |> assign(:rated?, true)
           |> assign(:rating_error, nil)
           |> put_flash(:info, "Thanks! Your rating keeps the community trustworthy.")}

        {:error, %Ecto.Changeset{}} ->
          {:noreply, assign(socket, :rating_error, "You already rated this ride.")}

        {:error, _} ->
          {:noreply, assign(socket, :rating_error, "Could not save your rating.")}
      end
    end
  end

  ## M-Pesa simulation for a pending payment

  def handle_event("check_payment", _params, socket) do
    socket = reload(socket)

    if socket.assigns.booking.status == :pending_payment do
      {:noreply, assign(socket, :payment_check_message, "No confirmation yet. Check your phone.")}
    else
      {:noreply, assign(socket, :payment_check_message, nil)}
    end
  end

  def handle_event("simulate_payment", _params, socket) do
    if socket.assigns.payment_demo do
      booking = socket.assigns.booking

      case Billing.simulate_checkout(booking.mpesa_checkout_request_id) do
        {:ok, _} ->
          {:noreply,
           socket
           |> assign(:payment_simulated, true)
           |> reload()
           |> put_flash(:info, "Payment received. The driver has been notified.")}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not confirm the M-Pesa payment.")}
      end
    else
      {:noreply, put_flash(socket, :error, "Payment simulation is disabled in production.")}
    end
  end

  ## Live GPS (driver)

  def handle_event("location", %{"lat" => lat, "lng" => lng}, socket) do
    if socket.assigns.role == :driver and
         socket.assigns.booking.status in [:accepted, :in_transit] do
      Transit.update_location(socket.assigns.booking.trip, lat, lng)
      {:noreply, assign(socket, :last_location, {lat, lng})}
    else
      {:noreply, socket}
    end
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  defp nav_path("wallet", _), do: "/wallet"
  defp nav_path("drive", _), do: "/driver"

  defp nav_path("ride", user) do
    case Transit.active_ride_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path(_, _), do: "/explore"

  defp reload(socket) do
    booking = Transit.get_booking_with_trip!(socket.assigns.booking.id)
    role = socket.assigns.role

    socket
    |> assign(:booking, booking)
    |> assign(:traveler_pin, if(role == :traveler, do: booking.meetup_pin))
    |> assign(:pochi, pochi_for(role, booking))
    |> assign(:seconds_left, seconds_left(booking))
    |> assign(:driver_view, driver_view(booking, role))
    |> assign(:driver_contact, driver_contact(booking, role))
    |> assign(:traveler_view, traveler_anonymous_view(booking, role))
    |> assign(:receipt, receipt_for(booking, socket.assigns.user))
    |> stream(:messages, Chat.list_messages(booking), reset: true)
  end

  defp receipt_for(%{status: :completed} = booking, user) do
    co2 = booking.co2_saved_kg || Decimal.new("0.00")

    if Decimal.compare(co2, Decimal.new("0")) == :gt do
      impact = Impact.humanize_impact(user)

      %{
        co2: Decimal.round(co2, 2),
        origin: booking.trip.origin_name,
        destination: booking.trip.destination_name,
        distance: booking.segment_distance_km,
        seats: booking.seats_booked,
        trees: impact.trees_equivalent,
        total_kg: impact.co2_saved_kg,
        share_text:
          Impact.share_text(booking.trip.origin_name, booking.trip.destination_name, co2)
      }
    end
  end

  defp receipt_for(_booking, _user), do: nil

  defp seconds_left(%{status: :pending_driver, inserted_at: inserted_at})
       when not is_nil(inserted_at) do
    deadline = DateTime.add(inserted_at, 15 * 60, :second)
    max(DateTime.diff(deadline, DateTime.utc_now(), :second), 0)
  end

  defp seconds_left(_), do: 0

  defp pochi_for(:traveler, %{pin_verified_at: nil}), do: nil

  defp pochi_for(:traveler, booking) do
    %{
      phone: booking.trip.driver.pochi_phone_number,
      amount:
        Decimal.to_integer(Decimal.mult(booking.trip.fuel_share_price_kes, booking.seats_booked)),
      driver_name: booking.trip.driver.full_name
    }
  end

  defp pochi_for(:driver, _booking), do: nil

  defp driver_view(booking, _role) do
    driver = booking.trip.driver

    %{
      name: driver.full_name,
      initials: VirtualStageWeb.ViewModels.initials(driver.full_name),
      tone: VirtualStageWeb.ViewModels.tone_for(driver.id),
      rating: decimal_float(driver.rating_avg),
      rides: driver.rating_count,
      verified: driver.kyc_status == :verified,
      vehicle: "#{booking.trip.vehicle.color} #{booking.trip.vehicle.make_model}",
      plate: booking.trip.vehicle.license_plate,
      avatar: driver.avatar_url
    }
  end

  # After a driver accepts, the traveler gets the driver's full contact card
  # and is encouraged to agree the fuel share directly with them. The platform
  # fee is already paid; off-platform arrangements are the users' responsibility.
  defp driver_contact(booking, :traveler)
       when booking.status in [:accepted, :in_transit, :completed] do
    driver = booking.trip.driver
    vehicle = booking.trip.vehicle

    %{
      name: driver.full_name,
      initials: VirtualStageWeb.ViewModels.initials(driver.full_name),
      tone: VirtualStageWeb.ViewModels.tone_for(driver.id),
      rating: decimal_float(driver.rating_avg),
      rides: driver.rating_count,
      verified: driver.kyc_status == :verified,
      phone: driver.phone_number,
      pochi_phone: driver.pochi_phone_number,
      vehicle: "#{vehicle.color} #{vehicle.make_model}",
      plate: vehicle.license_plate
    }
  end

  defp driver_contact(_booking, _role), do: nil

  defp traveler_anonymous_view(booking, role) do
    traveler = booking.traveler

    %{
      name: traveler.full_name,
      initials: VirtualStageWeb.ViewModels.initials(traveler.full_name),
      tone: VirtualStageWeb.ViewModels.tone_for(traveler.id),
      rating: decimal_float(traveler.rating_avg),
      rides: traveler.rating_count,
      verified: traveler.kyc_status == :verified,
      phone: if(role == :driver, do: traveler.phone_number)
    }
  end

  defp decimal_float(nil), do: 5.0
  defp decimal_float(%Decimal{} = value), do: value |> Decimal.to_float() |> Float.round(1)
  defp decimal_float(value) when is_number(value), do: value * 1.0

  defp status_chip(:pending_payment), do: {"Awaiting payment", :warning}
  defp status_chip(:pending_driver), do: {"Waiting for driver", :cyan}
  defp status_chip(:accepted), do: {"Meetup pending PIN", :cyan}
  defp status_chip(:in_transit), do: {"On the road", :success}
  defp status_chip(:completed), do: {"Completed", :success}
  defp status_chip(:declined), do: {"Declined", :warning}
  defp status_chip(_), do: {"Cancelled", :neutral}

  def render(assigns) do
    assigns = assign(assigns, :chip, status_chip(assigns.booking.status))

    assigns =
      assign(
        assigns,
        :fuel_total,
        Decimal.mult(assigns.booking.trip.fuel_share_price_kes, assigns.booking.seats_booked)
      )

    assigns =
      assign(assigns, :chat_open?, assigns.booking.status in [:accepted, :in_transit, :completed])

    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="mt-3 flex items-start justify-between">
          <.link
            navigate={if @role == :driver, do: "/driver", else: "/explore"}
            class="grid size-11 place-items-center rounded-full bg-white/20"
          >
            <.icon name="hero-arrow-left" class="size-5" />
          </.link>
          <PC.status_pill label={elem(@chip, 0)} tone={elem(@chip, 1)} dot />
        </div>

        <h1 class="mt-4 font-display text-2xl leading-tight font-extrabold">
          {if @role == :driver,
            do: "Pick up " <> @traveler_view.name,
            else: "Your ride with " <> @driver_view.name}
        </h1>
        <p class="mt-1 text-sm text-white/80">
          {@booking.trip.origin_name} → {@booking.trip.destination_name} · {VirtualStageWeb.ViewModels.time_hhmm(
            @booking.trip.departure_time
          )}
        </p>

        <div class="mt-4 flex gap-2">
          <PC.vibe_chip label={"Seat: " <> Enum.join(@booking.selected_seats, ", ")} tone={:glass} />
          <PC.vibe_chip label={"#{@booking.seats_booked} traveler(s)"} tone={:glass} />
          <PC.vibe_chip :if={@booking.trip.women_only} label="Women only" tone={:glass} />
        </div>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-8 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <div
          :if={@booking.status == :pending_payment}
          class="overflow-hidden rounded-3xl bg-brand-cyan-soft ring-1 ring-brand-cyan/30"
          role="status"
          aria-live="polite"
        >
          <div class="p-5 text-center">
            <div class="flex items-center justify-between">
              <p class="inline-flex items-center gap-1.5 rounded-full bg-white/70 px-2.5 py-1 text-[10px] font-bold tracking-[0.14em] text-brand-cyan-deep uppercase ring-1 ring-brand-cyan/20">
                <.icon name="hero-bolt" class="size-3.5" /> STK waiting quest
              </p>
              <span class="inline-flex items-center gap-1 rounded-full bg-callout-navy px-2.5 py-1 text-[10px] font-bold text-brand-cyan">
                +30 pts
              </span>
            </div>

            <div class="relative mx-auto mt-4 grid size-20 place-items-center">
              <span class="absolute size-20 animate-ping rounded-full bg-brand-cyan/25"></span>
              <span class="absolute size-16 rounded-full bg-brand-cyan/15"></span>
              <span class="relative grid size-14 place-items-center rounded-full bg-brand-cyan text-white shadow-lg shadow-brand-cyan/30">
                <.icon name="hero-device-phone-mobile" class="size-7" />
              </span>
            </div>

            <p class="mt-3 font-display text-xl font-extrabold text-slate-900">Check your phone</p>
            <p class="mt-1 text-sm leading-relaxed text-brand-slate">
              Safaricom sent an STK push to <span class="font-bold text-slate-900">{@booking.payment_phone || @user.phone_number}</span>.
              Enter your M-Pesa PIN to confirm the
              <span class="font-bold text-slate-900">{VirtualStageWeb.ViewModels.money(
                @booking.traveler_fee_paid_kes
              )}</span>
              stage fee.
            </p>

            <div class="mt-4 h-2 overflow-hidden rounded-full bg-white/70 ring-1 ring-brand-cyan/15">
              <div class="h-full w-2/3 animate-pulse rounded-full bg-gradient-to-r from-brand-cyan to-callout-navy">
              </div>
            </div>
            <div class="mt-1.5 flex items-center justify-between text-[10px] font-semibold text-brand-cyan-deep">
              <span>STK sent</span>
              <span>Confirming…</span>
            </div>

            <div class="mt-4 space-y-2 text-left">
              <div class="flex items-center justify-between gap-2 rounded-2xl bg-white/70 px-3 py-2.5 ring-1 ring-brand-cyan/20">
                <span class="flex items-center gap-2.5 text-xs font-semibold text-slate-900">
                  <span class="grid size-6 shrink-0 place-items-center rounded-full bg-brand-cyan text-white">
                    <.icon name="hero-check" class="size-3.5" />
                  </span>
                  STK push sent to your phone
                </span>
                <span class="rounded-full bg-brand-cyan/10 px-2 py-0.5 text-[10px] font-bold text-brand-cyan-deep">+10</span>
              </div>

              <div class="flex items-center justify-between gap-2 rounded-2xl bg-white px-3 py-2.5 ring-1 ring-brand-cyan/40">
                <span class="flex items-center gap-2.5 text-xs font-bold text-slate-900">
                  <span class="relative grid size-6 shrink-0 place-items-center">
                    <span class="absolute size-5 animate-ping rounded-full bg-brand-cyan/40"></span>
                    <span class="relative grid size-5 place-items-center rounded-full bg-brand-cyan text-white">
                      <.icon name="hero-lock-closed" class="size-3" />
                    </span>
                  </span>
                  Enter your M-Pesa PIN
                </span>
                <span class="animate-pulse rounded-full bg-brand-cyan px-2 py-0.5 text-[10px] font-bold text-white">+10</span>
              </div>

              <div class="flex items-center justify-between gap-2 rounded-2xl bg-white/50 px-3 py-2.5 ring-1 ring-brand-cyan/10">
                <span class="flex items-center gap-2.5 text-xs font-semibold text-slate-500">
                  <span class="grid size-6 shrink-0 place-items-center rounded-full bg-slate-200 text-slate-500">
                    <.icon name="hero-check-badge" class="size-3.5" />
                  </span>
                  Waiting for Safaricom confirmation…
                </span>
                <span class="rounded-full bg-slate-100 px-2 py-0.5 text-[10px] font-bold text-slate-500">+10</span>
              </div>
            </div>

            <div class="mt-4 flex items-center justify-center gap-2 rounded-2xl bg-callout-navy px-3 py-2.5 text-xs font-semibold text-white">
              <.icon name="hero-arrow-path" class="size-4 animate-spin text-brand-cyan" />
              Waiting for M-Pesa confirmation
            </div>
          </div>

          <div class="border-t border-brand-cyan/20 bg-white/40 px-4 py-3">
            <div class="flex gap-2">
              <button
                type="button"
                phx-click="check_payment"
                class="min-h-10 flex-1 rounded-full bg-white py-2 text-xs font-semibold text-brand-slate ring-1 ring-slate-200 transition hover:bg-app-mist"
              >
                Check status
              </button>
              <button
                :if={@payment_demo}
                type="button"
                phx-click="simulate_payment"
                class="min-h-10 flex-1 rounded-full bg-callout-navy py-2 text-xs font-semibold text-white transition hover:bg-slate-900"
              >
                Simulate confirmation
              </button>
            </div>
            <p
              :if={@payment_check_message}
              class="mt-2 text-center text-[10px] font-semibold text-amber-700"
            >
              {@payment_check_message}
            </p>
            <p :if={@payment_demo} class="mt-1.5 text-center text-[10px] text-slate-500">
              This screen polls automatically; the simulator is development-only.
            </p>
            <p :if={!@payment_demo} class="mt-1.5 text-center text-[10px] text-slate-500">
              This screen updates automatically when Safaricom confirms the payment.
            </p>
          </div>
        </div>
        <div
          :if={@booking.status == :pending_driver}
          class="rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100"
        >
          <div class="flex items-center justify-between">
            <div>
              <p class="font-display text-sm font-bold text-brand-slate">
                {if @role == :driver,
                  do: "New match request",
                  else: "Waiting for the driver to accept"}
              </p>
              <p class="text-xs text-muted">
                {if @role == :driver,
                  do: "You have 15 minutes to accept.",
                  else: "Auto-refund after 15 minutes. Your stage fee is safe."}
              </p>
            </div>
            <PC.countdown seconds={@seconds_left} />
          </div>

          <div :if={@role == :driver} class="mt-3 flex gap-2">
            <button
              type="button"
              phx-click="accept"
              phx-disable-with="Accepting…"
              class="min-h-11 flex-1 rounded-full bg-brand-slate py-2.5 text-sm font-semibold text-white"
            >
              Accept match
            </button>
            <button
              type="button"
              phx-click="decline"
              class="min-h-11 rounded-full bg-white px-4 py-2.5 text-sm font-semibold text-rose-600 ring-1 ring-slate-200"
            >
              Decline
            </button>
          </div>

          <div
            :if={@role == :traveler}
            class="mt-4 rounded-2xl bg-white p-4 ring-1 ring-slate-200"
          >
            <div class="flex items-center justify-between gap-2">
              <p class="text-xs font-semibold tracking-[0.14em] text-muted uppercase">
                Your driver &amp; car
              </p>
              <span
                :if={@driver_view.verified}
                class="inline-flex items-center gap-1 rounded-full bg-emerald-50 px-2 py-0.5 text-[10px] font-bold text-emerald-700"
              >
                <.icon name="hero-check-badge" class="size-3" /> Verified
              </span>
            </div>

            <div class="mt-3 flex items-center gap-3">
              <PC.avatar initials={@driver_view.initials} tone={@driver_view.tone} size="md" ring />
              <div class="min-w-0">
                <p class="truncate font-display text-base font-bold text-brand-slate">
                  {@driver_view.name}
                </p>
                <PC.rating rating={@driver_view.rating} rides={@driver_view.rides} />
              </div>
            </div>

            <div class="mt-3 grid grid-cols-2 gap-2">
              <div class="rounded-xl bg-app-mist px-3 py-2 ring-1 ring-slate-100">
                <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">Car</p>
                <p class="mt-0.5 text-xs font-semibold text-brand-slate">{@driver_view.vehicle}</p>
              </div>
              <div class="rounded-xl bg-app-mist px-3 py-2 ring-1 ring-slate-100">
                <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">Plate</p>
                <p class="mt-0.5 font-display text-xs font-bold tracking-wide text-brand-slate">
                  {@driver_view.plate}
                </p>
              </div>
              <div class="rounded-xl bg-app-mist px-3 py-2 ring-1 ring-slate-100">
                <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">
                  Seats booked
                </p>
                <p class="mt-0.5 text-xs font-semibold text-brand-slate">{@booking.seats_booked}</p>
              </div>
              <div class="rounded-xl bg-app-mist px-3 py-2 ring-1 ring-slate-100">
                <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">Fuel share</p>
                <p class="mt-0.5 text-xs font-semibold text-brand-slate">
                  {VirtualStageWeb.ViewModels.money(@booking.trip.fuel_share_price_kes)} KES / seat
                </p>
              </div>
            </div>

            <p class="mt-3 flex items-start gap-1.5 text-[11px] leading-relaxed text-muted">
              <.icon name="hero-lock-closed" class="mt-0.5 size-3.5 shrink-0" />
              Full contact details unlock when the driver accepts your booking.
            </p>
          </div>
        </div>

        <div :if={@booking.status == :accepted and @role == :traveler} class="mt-4">
          <div class="rounded-3xl bg-app-mist p-5 ring-1 ring-slate-100">
            <p class="text-center text-xs font-semibold tracking-[0.16em] text-muted uppercase">
              Handshake PIN
            </p>
            <PC.pin_boxes pin={@traveler_pin || "----"} class="mt-3" />
            <p class="mt-3 text-center text-xs leading-relaxed text-muted">
              Read this PIN to {@driver_view.name} at the stage. Only share it once
              you are inside the car and the plate {@driver_view.plate} matches.
            </p>
          </div>
        </div>

        <div
          :if={@driver_contact}
          class="mt-4 overflow-hidden rounded-3xl bg-callout-navy text-white shadow-sm"
        >
          <div class="p-5">
            <div class="flex items-center justify-between gap-3">
              <p class="text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
                Driver confirmed
              </p>
              <span class="rounded-full bg-emerald-400/15 px-2.5 py-1 text-[11px] font-bold text-emerald-300 ring-1 ring-emerald-400/25">
                Accepted
              </span>
            </div>

            <div class="mt-4 flex items-center gap-3">
              <PC.avatar
                initials={@driver_contact.initials}
                tone={@driver_contact.tone}
                size="lg"
                ring
              />
              <div class="min-w-0">
                <p class="truncate font-display text-lg font-bold">{@driver_contact.name}</p>
                <PC.rating
                  rating={@driver_contact.rating}
                  rides={@driver_contact.rides}
                  light
                />
              </div>
            </div>

            <div class="mt-4 grid grid-cols-2 gap-2 text-xs">
              <div class="rounded-2xl bg-white/10 px-3 py-2.5 ring-1 ring-white/10">
                <p class="text-[10px] font-semibold tracking-wide text-white/50 uppercase">Vehicle</p>
                <p class="mt-0.5 font-semibold text-white">{@driver_contact.vehicle}</p>
              </div>
              <div class="rounded-2xl bg-white/10 px-3 py-2.5 ring-1 ring-white/10">
                <p class="text-[10px] font-semibold tracking-wide text-white/50 uppercase">Plate</p>
                <p class="mt-0.5 font-display font-bold tracking-wide text-white">
                  {@driver_contact.plate}
                </p>
              </div>
            </div>

            <div class="mt-3 space-y-2">
              <a
                href={"tel:" <> @driver_contact.phone}
                class="flex min-h-11 items-center justify-between gap-3 rounded-2xl bg-white/10 px-4 text-sm font-semibold text-white ring-1 ring-white/15 transition hover:bg-white/20"
              >
                <span class="flex items-center gap-2">
                  <.icon name="hero-phone" class="size-4 text-brand-cyan" /> Call driver
                </span>
                <span class="tabular-nums text-white/75">{@driver_contact.phone}</span>
              </a>
              <a
                :if={@driver_contact.pochi_phone}
                href={"tel:" <> @driver_contact.pochi_phone}
                class="flex min-h-11 items-center justify-between gap-3 rounded-2xl bg-white/10 px-4 text-sm font-semibold text-white ring-1 ring-white/15 transition hover:bg-white/20"
              >
                <span class="flex items-center gap-2">
                  <.icon name="hero-banknotes" class="size-4 text-brand-cyan" /> Lipa na Pochi
                </span>
                <span class="tabular-nums text-white/75">{@driver_contact.pochi_phone}</span>
              </a>
            </div>

            <p class="mt-4 text-sm leading-relaxed text-white/80">
              <span class="font-semibold text-white">You're connected.</span>
              Agree the fuel share and settle directly with your driver outside the app.
              Your booking fee is already paid to Vroom; any off-platform arrangement is
              between you and the driver.
              <a
                href="/terms"
                class="font-semibold text-brand-cyan underline underline-offset-2"
              >Terms &amp; Conditions</a>
              apply.
            </p>
          </div>
        </div>

        <div :if={@booking.status == :accepted and @role == :driver} class="mt-4">
          <div class="rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100">
            <p class="text-xs font-semibold tracking-[0.16em] text-muted uppercase">Handshake PIN</p>
            <p class="mt-1 text-sm text-brand-slate">
              Ask {@traveler_view.name} for the 4 digit PIN and enter it below after
              checking the traveler's face.
            </p>
            <PC.pin_keypad pin={@pin_buffer} error={@pin_error} class="mt-3" />
          </div>
        </div>

        <div :if={@pochi} class="mt-4">
          <PC.pochi_card
            phone={@pochi.phone}
            amount={@pochi.amount}
            driver_name={@pochi.driver_name}
            tracking={@booking.status == :in_transit}
          />
          <a
            :if={@booking.status == :in_transit}
            href={"/track/#{@booking.live_share_token}"}
            class="mt-2 block min-h-11 rounded-full bg-app-mist py-2.5 text-center text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            Open live tracking
          </a>
        </div>

        <div
          :if={@receipt}
          id="green-receipt"
          class="mt-4 rounded-3xl bg-brand-cyan-soft/70 p-4 ring-1 ring-brand-cyan/30"
        >
          <div class="flex items-center gap-2.5">
            <span class="grid size-9 shrink-0 place-items-center rounded-2xl bg-brand-cyan text-base">
              🌱
            </span>
            <div>
              <p class="font-display text-sm font-bold text-brand-slate">Green receipt</p>
              <p class="text-[11px] text-muted">Your impact from this shared ride</p>
            </div>
          </div>

          <p class="mt-3 text-sm leading-relaxed text-brand-slate">
            Awesome commute! You saved
            <span class="font-bold text-brand-cyan-deep">{@receipt.co2} kg of CO₂</span>
            today—removing a solo car from
            <span class="font-semibold">{@receipt.origin} → {@receipt.destination}</span>
            traffic.
          </p>

          <div class="mt-3 grid grid-cols-3 gap-2 text-center">
            <div class="rounded-2xl bg-white px-2 py-2 ring-1 ring-brand-cyan/15">
              <p class="font-display text-base font-bold tabular-nums text-brand-slate">
                {@receipt.distance} km
              </p>
              <p class="text-[10px] text-muted">segment</p>
            </div>
            <div class="rounded-2xl bg-white px-2 py-2 ring-1 ring-brand-cyan/15">
              <p class="font-display text-base font-bold tabular-nums text-brand-slate">
                {@receipt.seats}
              </p>
              <p class="text-[10px] text-muted">seats shared</p>
            </div>
            <div class="rounded-2xl bg-white px-2 py-2 ring-1 ring-brand-cyan/15">
              <p class="font-display text-base font-bold tabular-nums text-brand-slate">
                {@receipt.trees}
              </p>
              <p class="text-[10px] text-muted">Karura tree(s)</p>
            </div>
          </div>

          <div id="eco-share" phx-hook="EcoShare" data-share-text={@receipt.share_text} class="mt-3">
            <button
              type="button"
              data-share
              class="min-h-11 w-full rounded-full bg-brand-slate py-2.5 text-sm font-semibold text-white shadow-sm transition active:scale-[0.98]"
            >
              Share my eco-impact
            </button>
          </div>

          <p class="mt-2 text-center text-[10px] leading-relaxed text-muted">
            Total lifetime: {Decimal.round(@receipt.total_kg, 1)} kg CO₂ saved · 20 kg = 1 Karura tree
          </p>
        </div>

        <div
          :if={@booking.status == :in_transit}
          class="mt-4 rounded-3xl bg-app-mist p-4 text-sm ring-1 ring-slate-100"
        >
          <p class="font-display text-sm font-bold text-brand-slate">On the road</p>
          <p class="mt-1 text-xs text-muted">
            Pay {VirtualStageWeb.ViewModels.money(@fuel_total)} KES to {@driver_view.name} with
            Lipa na Pochi. Vroom never holds the fuel money.
          </p>
          <button
            :if={@role == :driver}
            type="button"
            phx-click="complete"
            class="mt-3 min-h-11 w-full rounded-full bg-brand-slate py-2.5 text-sm font-semibold text-white"
          >
            Mark ride complete
          </button>
        </div>

        <div
          :if={@booking.status == :completed and !@rated?}
          class="mt-4 rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100"
        >
          <p class="font-display text-sm font-bold text-brand-slate">
            How was the ride with {if @role == :driver,
              do: @traveler_view.name,
              else: @driver_view.name}?
          </p>
          <form id="rating-form" phx-submit="rate" class="mt-2 space-y-3">
            <div class="flex justify-center gap-1.5">
              <button
                :for={star <- 1..5}
                type="button"
                phx-click="rate_star"
                phx-value-rating={star}
                class={[
                  "grid size-11 place-items-center rounded-full transition",
                  (star <= @rating && "bg-amber-100 text-amber-500") || "bg-white text-slate-300"
                ]}
              >
                <.icon name="hero-star" class="size-6" />
              </button>
            </div>
            <input
              type="text"
              name="comment"
              placeholder="Optional: what stood out?"
              class="min-h-11 w-full rounded-2xl border border-slate-200 bg-white px-3 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
            />
            <p :if={@rating_error} class="text-xs font-semibold text-rose-600">{@rating_error}</p>
            <button
              type="submit"
              class="min-h-11 w-full rounded-full bg-brand-slate py-2.5 text-sm font-semibold text-white"
            >
              Submit rating
            </button>
          </form>
        </div>

        <div
          :if={@booking.status == :declined}
          class="mt-4 rounded-3xl bg-rose-50 p-4 text-sm text-rose-700 ring-1 ring-rose-200"
        >
          This match was declined. Any stage fee paid has been refunded automatically.
        </div>

        <div :if={@chat_open?} class="mt-6">
          <div class="flex items-center justify-between">
            <h2 class="font-display text-base font-bold text-brand-slate">Ride chat</h2>
            <span class="rounded-full bg-brand-cyan-soft px-2 py-1 text-[11px] font-semibold text-brand-cyan-deep">
              AI guarded
            </span>
          </div>
          <p class="mt-1 text-xs text-muted">
            Phone and Pochi numbers are hidden until the PIN is verified.
          </p>

          <div
            id="messages"
            phx-update="stream"
            phx-hook="ChatScroll"
            class="mt-2 flex max-h-72 flex-col gap-2 overflow-y-auto rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100"
          >
            <div :for={{id, message} <- @streams.messages} id={id}>
              <PC.chat_bubble
                from={
                  cond do
                    message.sender_id == @user.id -> :traveler
                    String.starts_with?(message.content, "Suggested meetup") -> :ai
                    true -> :driver
                  end
                }
                text={message.content}
                at={VirtualStageWeb.ViewModels.time_hhmm(message.inserted_at)}
              />
            </div>
          </div>

          <form id="chat-form" phx-submit="send_message" class="mt-2 flex gap-2">
            <input
              type="text"
              name="content"
              placeholder={
                "Message your " <> if(@role == :driver, do: "traveler", else: "driver")
              }
              autocomplete="off"
              class="min-h-11 w-full rounded-full border border-slate-200 bg-white px-4 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
              required
            />
            <button
              type="submit"
              class="grid size-11 shrink-0 place-items-center rounded-full bg-brand-slate text-white"
              aria-label="Send"
            >
              <.icon name="hero-paper-airplane" class="size-5" />
            </button>
          </form>
          <p :if={@chat_error} class="mt-1 text-xs font-semibold text-rose-600">{@chat_error}</p>
        </div>

        <div class="mt-6 rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
          <p class="flex items-center gap-2 text-xs font-semibold text-brand-slate">
            <.icon name="hero-map-pin" class="size-4 text-brand-cyan-deep" /> Stage
          </p>
          <p class="mt-1 text-sm font-semibold text-brand-slate">{@booking.trip.origin_name}</p>
          <p class="text-xs text-muted">
            {VirtualStage.RouteCatalog.safe_landmarks(
              @booking.trip.origin_name,
              @booking.trip.destination_name
            )
            |> List.first()}
          </p>
        </div>
      </div>

      <div
        :if={@role == :driver and @booking.status in [:accepted, :in_transit]}
        id="geo-share"
        phx-hook="GeoShare"
        data-interval-ms="10000"
        class="hidden"
      >
      </div>

      <PC.bottom_nav active={:ride} role={@role} ride_href={"/rides/#{@booking.id}"} />
    </div>
    """
  end
end
