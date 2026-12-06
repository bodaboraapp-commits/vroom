defmodule VirtualStageWeb.DriverLive.CreateTrip do
  @moduledoc """
  Publish or edit a "Virtual Bus Stop".

  The AI safe-stage & fuel-split advisor runs asynchronously (`assign_async/3`)
  so route selection never waits on an external provider, and the WhatsApp copy
  generator runs after creation.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Billing, Integrations, RouteCatalog, Transit}
  alias VirtualStage.Transit.Trip
  alias VirtualStageWeb.PreviewComponents, as: PC

  @seat_options [
    {"front_left", "Front left"},
    {"rear_right", "Rear right"},
    {"rear_middle", "Rear middle"},
    {"rear_left", "Rear left"}
  ]

  @editable_statuses [:pending_activation, :open, :full, :closed]

  def mount(params, _session, socket) do
    if connected?(socket), do: Transit.subscribe_driver(socket.assigns.current_user.id)

    cond do
      socket.assigns[:live_action] == :edit -> mount_edit(params, socket)
      socket.assigns[:live_action] == :activate -> mount_activate(params, socket)
      true -> mount_new(socket)
    end
  end

  defp mount_new(socket) do
    user = socket.assigns.current_user
    vehicle = Transit.get_vehicle_for(user)
    ready? = Accounts.driver_ready?(user)
    origin = "Ruiru Stage"
    destination = "Afya Centre CBD"
    ai_enabled = VirtualStage.Services.AI.enabled?()
    departure = default_departure()

    {:ok,
     socket
     |> assign(:page_title, "Offer a stage")
     |> assign(:user, user)
     |> assign(:ai_enabled, ai_enabled)
     |> assign(:vehicle, vehicle)
     |> assign(:ready?, ready?)
     |> assign(:seat_options, @seat_options)
     |> assign(:origin, origin)
     |> assign(:destination, destination)
     |> assign(:departure_time, departure)
     |> assign(:fuel_share, fuel_share_default(vehicle))
     |> assign(:open_seats, ["front_left", "rear_right", "rear_left"])
     |> assign(:women_only, false)
     |> assign(:editing, false)
     |> assign(:edit_trip_id, nil)
     |> assign(:created_trip, nil)
     |> assign(:share_copy, nil)
     |> assign(:stage_fee, Billing.stage_fee())
     |> assign(:stage_phone, user.phone_number)
     |> assign(:wallet_balance, user.wallet_balance_kes)
     |> assign(:driver_credits, user.free_driver_credits)
     |> assign(
       :payments_available?,
       Integrations.payment_configured?() or
         Application.get_env(:virtual_stage, :environment) == :test
     )
     |> assign(:stage_payment_pending?, false)
     |> assign(:payment_step, 1)
     |> assign(:payment_step_timers, [])
     |> assign(:payment_check_message, nil)
     |> assign(:error, nil)
     |> assign(:stages, RouteCatalog.stages())
     |> assign_advice(origin, destination, ai_enabled)}
  end

  defp mount_activate(%{"id" => id}, socket) do
    user = socket.assigns.current_user

    case Transit.get_trip_for_driver(user, id) do
      %Trip{status: :pending_activation} = trip ->
        {:ok, fresh_socket} = mount_new(socket)
        pending? = is_binary(trip.stage_fee_checkout_id)

        fresh_socket =
          fresh_socket
          |> assign(:created_trip, Transit.get_public_trip!(trip.id))
          |> assign(:stage_payment_pending?, pending?)
          |> assign(:payment_check_message, nil)

        fresh_socket =
          if connected?(socket) and pending? do
            schedule_payment_steps(fresh_socket)
          else
            fresh_socket
          end

        {:ok, fresh_socket}

      %Trip{status: :open} = trip ->
        {:ok,
         socket
         |> put_flash(:info, "That stage is already active.")
         |> push_navigate(to: "/driver/trips/#{trip.id}/edit")}

      _ ->
        {:ok,
         socket
         |> put_flash(:error, "That stage is not waiting for activation.")
         |> push_navigate(to: "/driver")}
    end
  end

  defp mount_edit(%{"id" => id}, socket) do
    user = socket.assigns.current_user
    vehicle = Transit.get_vehicle_for(user)
    ready? = Accounts.driver_ready?(user)
    ai_enabled = VirtualStage.Services.AI.enabled?()

    case Transit.get_trip_for_driver(user, id) do
      %Trip{} = trip when trip.status in @editable_statuses ->
        origin = trip.origin_name
        destination = trip.destination_name

        departure =
          trip.departure_time
          |> DateTime.add(3 * 3600, :second)
          |> Calendar.strftime("%Y-%m-%dT%H:%M")

        {:ok,
         socket
         |> assign(:page_title, "Edit stage")
         |> assign(:user, user)
         |> assign(:ai_enabled, ai_enabled)
         |> assign(:vehicle, vehicle)
         |> assign(:ready?, ready?)
         |> assign(:seat_options, @seat_options)
         |> assign(:origin, origin)
         |> assign(:destination, destination)
         |> assign(:departure_time, departure)
         |> assign(:fuel_share, trip.fuel_share_price_kes)
         |> assign(:open_seats, trip.open_seat_positions)
         |> assign(:women_only, trip.women_only)
         |> assign(:editing, true)
         |> assign(:edit_trip_id, trip.id)
         |> assign(:created_trip, nil)
         |> assign(:share_copy, nil)
         |> assign(:stage_fee, Billing.stage_fee())
         |> assign(:stage_phone, user.phone_number)
         |> assign(:wallet_balance, user.wallet_balance_kes)
         |> assign(:driver_credits, user.free_driver_credits)
         |> assign(:payments_available?, true)
         |> assign(:stage_payment_pending?, false)
         |> assign(:payment_step, 1)
         |> assign(:payment_step_timers, [])
         |> assign(:payment_check_message, nil)
         |> assign(:error, nil)
         |> assign(:stages, RouteCatalog.stages())
         |> assign_advice(origin, destination, ai_enabled)}

      _ ->
        {:ok,
         socket
         |> put_flash(:error, "That stage cannot be edited.")
         |> push_navigate(to: "/driver")}
    end
  end

  defp mount_edit(_params, socket) do
    {:ok, socket |> put_flash(:error, "Stage not found.") |> push_navigate(to: "/driver")}
  end

  defp assign_advice(socket, origin, destination, ai_enabled) do
    assign_async(socket, :advice, fn ->
      case advise({origin, destination}, ai_enabled) do
        {:ok, result} -> {:ok, %{advice: result}}
        {:error, reason} -> {:error, reason}
      end
    end)
  end

  def handle_info(:maybe_advise, socket), do: {:noreply, socket}

  def handle_info({:payment_step, step}, socket) do
    if socket.assigns[:stage_payment_pending?] and is_nil(socket.assigns[:payment_check_message]) and
         socket.assigns.payment_step < step do
      {:noreply, assign(socket, :payment_step, step)}
    else
      {:noreply, socket}
    end
  end

  def handle_info({:stage_payment_failed, request}, socket) do
    trip = socket.assigns.created_trip

    if trip && request.trip_id == trip.id do
      reason = request.error_message || "The M-Pesa request was not completed."

      {:noreply,
       socket
       |> cancel_payment_step_timers()
       |> assign(:stage_payment_pending?, true)
       |> assign(
         :payment_check_message,
         "M-Pesa could not complete: #{reason}. Check the number and resend the STK push."
       )}
    else
      {:noreply, socket}
    end
  end

  def handle_info({:trip_activated, trip}, socket) do
    if socket.assigns.created_trip && socket.assigns.created_trip.id == trip.id do
      {:noreply,
       socket
       |> cancel_payment_step_timers()
       |> assign(:created_trip, Transit.get_public_trip!(trip.id))
       |> assign(:stage_payment_pending?, false)
       |> assign(:payment_check_message, nil)
       |> assign(:payment_step, 4)
       |> put_flash(:info, "Stage activated. It is now in the matching pool.")}
    else
      {:noreply, socket}
    end
  end

  defp schedule_payment_steps(socket) do
    socket = cancel_payment_step_timers(socket)

    timers =
      for {step, delay_ms} <- [{2, 900}, {3, 1_800}, {4, 2_700}] do
        Process.send_after(self(), {:payment_step, step}, delay_ms)
      end

    socket
    |> assign(:payment_step, 1)
    |> assign(:payment_step_timers, timers)
  end

  defp cancel_payment_step_timers(socket) do
    Enum.each(socket.assigns[:payment_step_timers] || [], &Process.cancel_timer/1)
    assign(socket, :payment_step_timers, [])
  end

  defp step_state(step, current) when current > step, do: :done
  defp step_state(step, current) when current == step, do: :active
  defp step_state(_step, _current), do: :pending

  def handle_event("update_route", params, socket) do
    origin = Map.get(params, "origin", socket.assigns.origin)
    destination = Map.get(params, "destination", socket.assigns.destination)
    ai_enabled = socket.assigns.ai_enabled

    if origin == destination do
      {:noreply, assign(socket, :error, "Origin and destination must be different stages.")}
    else
      socket =
        socket
        |> assign(:origin, origin)
        |> assign(:destination, destination)
        |> assign(:error, nil)
        |> assign_advice(origin, destination, ai_enabled)

      {:noreply, socket}
    end
  end

  def handle_event("toggle_seat", %{"seat" => seat}, socket) do
    seats =
      if seat in socket.assigns.open_seats do
        List.delete(socket.assigns.open_seats, seat)
      else
        socket.assigns.open_seats ++ [seat]
      end

    {:noreply, assign(socket, :open_seats, seats)}
  end

  def handle_event("toggle_women_only", _params, socket) do
    {:noreply, assign(socket, :women_only, !socket.assigns.women_only)}
  end

  def handle_event("create_trip", params, socket) do
    case Transit.create_trip(socket.assigns.user, stage_attrs(socket, params)) do
      {:ok, trip} ->
        trip = Transit.get_public_trip!(trip.id)
        share_copy = share_copy(trip, socket.assigns.user)

        {:noreply,
         socket
         |> assign(:created_trip, trip)
         |> assign(:share_copy, share_copy)
         |> put_flash(
           :info,
           "Stage saved. Pay the non-refundable virtual-stage fee to activate it."
         )}

      {:error, :kyc_required} ->
        {:noreply, put_flash(socket, :error, "Verify your identity before listing a stage.")}

      {:error, :pochi_required} ->
        {:noreply,
         put_flash(socket, :error, "Add your Lipa na Pochi number in onboarding first.")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :error, error_text(changeset))}

      {:error, reason} ->
        {:noreply, assign(socket, :error, "Could not publish the stage: #{inspect(reason)}")}
    end
  end

  def handle_event("update_stage", params, socket) do
    case Transit.update_stage(
           socket.assigns.user,
           socket.assigns.edit_trip_id,
           stage_attrs(socket, params)
         ) do
      {:ok, _trip} ->
        {:noreply,
         socket
         |> put_flash(:info, "Stage updated.")
         |> push_navigate(to: "/driver")}

      {:error, {:changeset, %Ecto.Changeset{} = changeset}} ->
        {:noreply, assign(socket, :error, error_text(changeset))}

      {:error, :has_bookings} ->
        {:noreply,
         assign(
           socket,
           :error,
           "This stage has riders waiting or on board, so it cannot be edited."
         )}

      {:error, :invalid_status} ->
        {:noreply, assign(socket, :error, "This stage can no longer be edited.")}

      {:error, :not_found} ->
        {:noreply,
         socket |> put_flash(:error, "Stage not found.") |> push_navigate(to: "/driver")}

      {:error, reason} ->
        {:noreply, assign(socket, :error, "Could not update the stage: #{inspect(reason)}")}
    end
  end

  def handle_event("stage_phone", %{"value" => phone}, socket) when is_binary(phone) do
    {:noreply, assign(socket, :stage_phone, phone)}
  end

  def handle_event("stage_phone", %{"phone" => phone}, socket) when is_binary(phone) do
    {:noreply, assign(socket, :stage_phone, phone)}
  end

  def handle_event("stage_phone", _params, socket), do: {:noreply, socket}

  def handle_event("activate_stage", %{"source" => source}, socket) do
    trip = socket.assigns.created_trip
    phone = VirtualStage.Accounts.normalize_phone(socket.assigns.stage_phone)

    cond do
      is_nil(trip) ->
        {:noreply, socket}

      source in ["mpesa", "mpesa_stk"] and not VirtualStage.Accounts.valid_phone?(phone) ->
        {:noreply, put_flash(socket, :error, "Enter a valid M-Pesa number.")}

      true ->
        case Transit.activate_trip(socket.assigns.user, trip.id, source, phone) do
          {:ok, {:active, active_trip}} ->
            {:noreply,
             socket
             |> assign(:created_trip, Transit.get_public_trip!(active_trip.id))
             |> assign(:stage_payment_pending?, false)
             |> put_flash(:info, "Stage activated. It is now in the matching pool.")}

          {:ok, {:pending_payment, pending_trip, _checkout}} ->
            {:noreply,
             socket
             |> assign(:created_trip, Transit.get_public_trip!(pending_trip.id))
             |> assign(:stage_phone, phone)
             |> assign(:stage_payment_pending?, true)
             |> assign(:payment_step, 1)
             |> assign(:payment_check_message, nil)
             |> schedule_payment_steps()
             |> put_flash(:info, "STK push sent. Enter your M-Pesa PIN to activate the stage.")}

          {:error, :insufficient_credits} ->
            {:noreply,
             put_flash(
               socket,
               :error,
               "No driver credit available. Pay from your wallet or M-Pesa."
             )}

          {:error, :insufficient_funds} ->
            {:noreply,
             put_flash(
               socket,
               :error,
               "Your wallet does not cover the stage fee. Top up or use M-Pesa."
             )}

          {:error, :payments_not_configured} ->
            {:noreply,
             put_flash(
               socket,
               :error,
               "M-Pesa is not configured on this deployment. Use a driver credit or wallet."
             )}

          {:error, reason} ->
            {:noreply, put_flash(socket, :error, payment_error_message(reason))}
        end
    end
  end

  def handle_event("stage_resend_stk", %{"phone" => phone}, socket) do
    trip = socket.assigns.created_trip
    phone = Accounts.normalize_phone(phone) || socket.assigns.stage_phone

    cond do
      is_nil(trip) ->
        {:noreply, socket}

      not Accounts.valid_phone?(phone) ->
        {:noreply, assign(socket, :payment_check_message, "Enter a valid M-Pesa number.")}

      true ->
        case Transit.activate_trip(socket.assigns.user, trip.id, "mpesa", phone) do
          {:ok, {:pending_payment, pending_trip, _checkout}} ->
            {:noreply,
             socket
             |> assign(:created_trip, Transit.get_public_trip!(pending_trip.id))
             |> assign(:stage_phone, phone)
             |> assign(:stage_payment_pending?, true)
             |> assign(:payment_check_message, nil)
             |> schedule_payment_steps()
             |> put_flash(:info, "New STK push sent. Enter your M-Pesa PIN.")}

          {:error, reason} ->
            {:noreply, assign(socket, :payment_check_message, payment_error_message(reason))}
        end
    end
  end

  def handle_event("check_stage_payment", _params, socket) do
    trip = socket.assigns.created_trip

    with %Trip{} <- trip && Transit.get_trip_for_driver(socket.assigns.user, trip.id),
         %Trip{stage_fee_checkout_id: checkout_id} when is_binary(checkout_id) <- trip,
         {:ok, _result} <- Billing.reconcile_checkout(checkout_id) do
      {:noreply,
       socket
       |> cancel_payment_step_timers()
       |> assign(:created_trip, Transit.get_public_trip!(trip.id))
       |> assign(:stage_payment_pending?, false)
       |> assign(:payment_check_message, nil)
       |> put_flash(:info, "Stage activated. It is now in the matching pool.")}
    else
      {:error, {:mpesa_result, code, description}} ->
        {:noreply,
         assign(
           socket,
           :payment_check_message,
           "M-Pesa reported: #{description} (#{code}). Try again."
         )}

      {:error, {:checkout_failed, _request}} ->
        {:noreply,
         assign(
           socket,
           :payment_check_message,
           "That M-Pesa payment failed. Resend the STK to retry."
         )}

      _ ->
        {:noreply,
         assign(
           socket,
           :payment_check_message,
           "No confirmation yet. Check your phone and try again."
         )}
    end
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  defp payment_error_message({:stk_rejected, %{error_message: message}}),
    do: "M-Pesa rejected the request: #{message}"

  defp payment_error_message({:stk_failed, %{error_message: message}}),
    do: "M-Pesa could not send the STK: #{message}"

  defp payment_error_message(:invalid_phone), do: "Enter a valid M-Pesa number."

  defp payment_error_message(reason),
    do: "Could not activate the stage: #{inspect(reason)}"

  defp stage_attrs(socket, params) do
    %{
      vehicle_id: socket.assigns.vehicle && socket.assigns.vehicle.id,
      origin_name: socket.assigns.origin,
      origin_point: stage_point(socket.assigns.origin),
      destination_name: socket.assigns.destination,
      destination_point: stage_point(socket.assigns.destination),
      departure_time:
        parse_departure(Map.get(params, "departure_time", socket.assigns.departure_time)),
      fuel_share_price_kes: Map.get(params, "fuel_share", socket.assigns.fuel_share),
      open_seat_positions: socket.assigns.open_seats,
      women_only: socket.assigns.women_only
    }
  end

  defp share_copy(trip, user) do
    copy =
      VirtualStage.Services.AI.generate_whatsapp_copy(%{
        origin_name: trip.origin_name,
        destination_name: trip.destination_name,
        departure_time: VirtualStageWeb.ViewModels.time_hhmm(trip.departure_time),
        seats: length(trip.open_seat_positions),
        fuel_share_price_kes: trip.fuel_share_price_kes,
        driver_name: user.full_name,
        car: "#{trip.vehicle.color} #{trip.vehicle.make_model}",
        vibe_tags: user.vibe_tags,
        link: url(~p"/trip/#{trip.id}")
      })

    case copy do
      {:ok, %{"whatsapp_message" => message}} -> message
      _ -> "Seats open on my stage: #{url(~p"/trip/#{trip.id}")}"
    end
  end

  defp default_departure do
    DateTime.add(DateTime.utc_now(), 18 * 3600, :second)
    |> DateTime.add(3 * 3600, :second)
    |> Calendar.strftime("%Y-%m-%dT%H:%M")
  end

  defp nav_path("drive", _), do: "/driver"
  defp nav_path("wallet", _), do: "/wallet"

  defp nav_path("ride", user) do
    case Transit.current_booking_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path(_, _), do: "/explore"

  defp advise({origin, destination}, ai_enabled) do
    distance = RouteCatalog.distance_km(stage_point(origin), stage_point(destination))

    VirtualStage.Services.AI.suggest_stage_and_fuel(origin, destination, distance,
      enabled: ai_enabled
    )
  end

  defp fuel_share_default(%{default_fuel_share_kes: %Decimal{} = value}) do
    Decimal.to_integer(value)
  end

  defp fuel_share_default(%{default_fuel_share_kes: value}) when is_number(value), do: value
  defp fuel_share_default(_vehicle), do: 150

  defp stage_point(name) do
    name
    |> RouteCatalog.find_stage()
    |> case do
      nil -> RouteCatalog.stages() |> hd() |> RouteCatalog.to_point()
      stage -> RouteCatalog.to_point(stage)
    end
  end

  defp parse_departure(value) do
    case DateTime.from_iso8601(value <> ":00Z") do
      {:ok, datetime, _offset} -> datetime
      _ -> DateTime.add(DateTime.utc_now(), 3600, :second)
    end
  end

  defp error_text(%Ecto.Changeset{} = changeset) do
    changeset.errors
    |> Enum.map(fn {_field, {message, _opts}} -> message end)
    |> Enum.join(", ")
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-white/70 uppercase">Driver</p>

            <h1 class="mt-1 font-display text-2xl leading-tight font-extrabold">
              {if @editing, do: "Edit virtual stage", else: "Open a virtual stage"}
            </h1>
          </div>

          <.link
            navigate="/driver"
            class="rounded-full bg-white/20 px-3 py-2 text-xs font-semibold"
          >
            Dashboard
          </.link>
        </div>

        <p class="mt-2 text-sm text-white/80">
          {if @editing,
            do: "Change the route, departure, seats, women-only setting or fuel share.",
            else: "Choose the route, departure, seats and fuel share. Publish when ready."}
        </p>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-6 pt-7 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <div :if={!@ready?} class="rounded-3xl bg-amber-50 p-5 ring-1 ring-amber-200">
          <p class="flex items-center gap-2 font-display text-base font-bold text-amber-800">
            <.icon name="hero-shield-check" class="size-5" /> Driver setup not complete
          </p>

          <p class="mt-1 text-sm text-amber-800/80">
            A verified selfie, a vehicle and a Lipa na Pochi number are required
            before you can publish a stage.
          </p>

          <.link
            navigate="/onboarding"
            class="mt-3 inline-flex min-h-11 items-center rounded-full bg-amber-800 px-4 text-sm font-semibold text-white"
          >
            Complete setup
          </.link>
        </div>

        <div :if={@created_trip} class="space-y-4">
          <%= if @created_trip.status == :pending_activation do %>
            <div class="rounded-3xl bg-amber-50 p-5 ring-1 ring-amber-200">
              <p class="flex items-center gap-2 font-display text-base font-bold text-amber-900">
                <.icon name="hero-bolt" class="size-5" /> Stage saved - activate to go live
              </p>

              <p class="mt-1 text-sm text-amber-900/80">
                {@created_trip.origin_name} -> {@created_trip.destination_name} - {VirtualStageWeb.ViewModels.time_hhmm(
                  @created_trip.departure_time
                )}
              </p>

              <div class="mt-4 rounded-2xl bg-white p-4 ring-1 ring-amber-200">
                <p class="text-xs font-semibold tracking-[0.12em] text-muted uppercase">
                  Non-refundable virtual-stage fee
                </p>

                <p class="mt-1 font-display text-2xl font-extrabold text-brand-slate">
                  KES {VirtualStageWeb.ViewModels.money(@stage_fee)}
                </p>

                <p class="mt-1 text-[11px] text-muted">
                  The stage is not matchable until this fee is settled. Fuel share is separately paid to your Pochi.
                </p>

                <div
                  :if={@payments_available? and not @stage_payment_pending?}
                  class="mt-4"
                >
                  <label
                    for="stage-mpesa-phone"
                    class="block text-[11px] font-semibold text-brand-slate"
                  >
                    M-Pesa number for this STK push
                  </label>

                  <input
                    id="stage-mpesa-phone"
                    name="phone"
                    type="tel"
                    inputmode="tel"
                    autocomplete="tel"
                    value={@stage_phone}
                    phx-change="stage_phone"
                    placeholder="+254 7XX XXX XXX"
                    class="mt-1 min-h-11 w-full rounded-2xl border border-slate-200 bg-white px-3 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
                  />
                  <p class="mt-1 text-[11px] text-muted">
                    Use the number that can receive the Safaricom prompt. You can edit it and resend if the first push does not arrive.
                  </p>
                </div>

                <div
                  :if={@stage_payment_pending?}
                  class="mt-4 overflow-hidden rounded-3xl bg-brand-cyan-soft ring-1 ring-brand-cyan/30"
                  role="status"
                  aria-live="polite"
                >
                  <div class="p-4">
                    <div class="relative mx-auto grid size-20 place-items-center">
                      <span class="absolute size-20 animate-ping rounded-full bg-brand-cyan/25"></span>
                      <span class="relative grid size-14 place-items-center rounded-full bg-brand-cyan text-white">
                        <.icon name="hero-device-phone-mobile" class="size-6" />
                      </span>
                    </div>

                    <p class="mt-3 text-center font-display text-lg font-extrabold text-slate-900">
                      Complete your M-Pesa payment
                    </p>

                    <p class="mt-1 text-center text-xs leading-relaxed text-brand-slate">
                      Safaricom sent an STK push to <span class="font-bold text-slate-900">{@stage_phone}</span>.
                      Enter your M-Pesa PIN to confirm the
                      <span class="font-bold text-slate-900">KES {VirtualStageWeb.ViewModels.money(
                        @stage_fee
                      )}</span>
                      stage activation fee.
                    </p>

                    <ol id="mpesa-progress" class="mt-4 space-y-2 text-left" aria-live="polite">
                      <%= for {step, title, hint} <- [
                        {1, "Processing", "Checkout created"},
                        {2, "STK Push Sent To Your Phone", @stage_phone},
                        {3, "Enter Your MPESA PIN", "Check your phone now"},
                        {4, "Waiting Payment Confirmation", "Safaricom is confirming your payment"}
                      ] do %>
                        <% state = step_state(step, @payment_step) %>
                        <li class={[
                          "flex items-start gap-3 rounded-2xl px-3 py-2.5 ring-1 transition-all duration-500",
                          state == :done && "bg-white/70 ring-brand-cyan/20",
                          state == :active && "bg-white ring-brand-cyan/40",
                          state == :pending && "bg-white/50 ring-slate-200"
                        ]}>
                          <span class={[
                            "grid size-6 shrink-0 place-items-center rounded-full transition-colors duration-500",
                            state in [:done, :active] && "bg-brand-cyan text-white",
                            state == :pending && "bg-slate-200 text-slate-500"
                          ]}>
                            <%= case state do %>
                              <% :done -> %>
                                <.icon name="hero-check" class="size-3.5" />
                              <% :active -> %>
                                <span class="size-2.5 animate-pulse rounded-full bg-white"></span>
                              <% :pending -> %>
                                <span class="size-2 rounded-full bg-slate-300"></span>
                            <% end %>
                          </span>

                          <span class="min-w-0">
                            <span class={[
                              "block text-xs font-bold transition-colors duration-500",
                              state == :pending && "text-slate-500",
                              state != :pending && "text-slate-900"
                            ]}>
                              {title}
                            </span>
                            <span class="block truncate text-[10px] text-slate-500">{hint}</span>
                          </span>
                        </li>
                      <% end %>

                      <li class={[
                        "flex items-start gap-3 rounded-2xl px-3 py-2.5 ring-1",
                        @payment_check_message && "bg-rose-50 ring-rose-200",
                        !@payment_check_message && "bg-white/50 ring-slate-200"
                      ]}>
                        <span class={[
                          "mt-0.5 grid size-6 shrink-0 place-items-center rounded-full",
                          @payment_check_message && "bg-rose-600 text-white",
                          !@payment_check_message && "bg-slate-300 text-white"
                        ]}>
                          <.icon
                            name={if @payment_check_message, do: "hero-x-mark", else: "hero-clock"}
                            class="size-3.5"
                          />
                        </span>

                        <span class="min-w-0">
                          <span class={[
                            "block text-xs font-bold",
                            @payment_check_message && "text-rose-700",
                            !@payment_check_message && "text-slate-500"
                          ]}>
                            {if @payment_check_message,
                              do: "Payment not completed",
                              else: "Payment Completed"}
                          </span>

                          <span
                            :if={@payment_check_message}
                            class="mt-0.5 block text-[10px] text-rose-600"
                          >
                            {@payment_check_message}
                          </span>

                          <span
                            :if={!@payment_check_message}
                            class="mt-0.5 block text-[10px] text-slate-500"
                          >
                            We'll update this page automatically
                          </span>

                          <button
                            :if={@payment_check_message}
                            type="button"
                            phx-click="check_stage_payment"
                            class="mt-1.5 rounded-full bg-rose-600 px-3 py-1 text-[10px] font-bold text-white"
                          >
                            Try again
                          </button>
                        </span>
                      </li>
                    </ol>

                    <form
                      id="stage-stk-resend-form"
                      phx-submit="stage_resend_stk"
                      phx-change="stage_phone"
                      class="mt-3 space-y-2"
                    >
                      <label
                        for="stage-stk-phone"
                        class="block text-[11px] font-semibold text-brand-slate"
                      >
                        M-Pesa number for this STK push
                      </label>

                      <p class="text-[10px] text-muted">
                        Defaults to your number - edit it if someone else is paying.
                      </p>

                      <input
                        id="stage-stk-phone"
                        type="tel"
                        name="phone"
                        value={@stage_phone}
                        autocomplete="tel"
                        inputmode="tel"
                        class="min-h-11 w-full rounded-xl border border-slate-200 bg-white px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                      />
                      <button
                        type="submit"
                        phx-disable-with="Sending STK..."
                        class="min-h-11 w-full rounded-full bg-brand-cyan py-2.5 text-xs font-bold text-white"
                      >
                        Resend STK to this number
                      </button>
                    </form>

                    <p class="mt-1.5 text-center text-[10px] text-muted">
                      This page updates when Safaricom confirms the STK push.
                    </p>
                  </div>
                </div>

                <div :if={!@stage_payment_pending?} class="mt-4 space-y-2">
                  <button
                    :if={@driver_credits > 0}
                    type="button"
                    id="activate-stage-credit"
                    phx-click="activate_stage"
                    phx-value-source="free_credit"
                    phx-disable-with="Activating..."
                    class="min-h-11 w-full rounded-full bg-brand-slate px-4 text-sm font-bold text-white"
                  >
                    Use 1 driver credit
                  </button>

                  <button
                    :if={Decimal.compare(@wallet_balance, @stage_fee) != :lt}
                    type="button"
                    id="activate-stage-wallet"
                    phx-click="activate_stage"
                    phx-value-source="wallet"
                    phx-disable-with="Activating..."
                    class="min-h-11 w-full rounded-full bg-brand-cyan px-4 text-sm font-bold text-white"
                  >
                    Pay KES {VirtualStageWeb.ViewModels.money(@stage_fee)} from wallet
                  </button>

                  <button
                    :if={@payments_available?}
                    type="button"
                    id="activate-stage-mpesa"
                    phx-click="activate_stage"
                    phx-value-source="mpesa"
                    phx-disable-with="Sending STK..."
                    class="min-h-11 w-full rounded-full bg-white px-4 text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
                  >
                    Pay with M-Pesa
                  </button>
                </div>

                <p
                  :if={
                    !@stage_payment_pending? && @driver_credits == 0 &&
                      Decimal.compare(@wallet_balance, @stage_fee) == :lt && !@payments_available?
                  }
                  class="mt-3 text-xs font-semibold text-rose-600"
                >
                  No payment method is available.
                  <.link navigate="/wallet" class="underline underline-offset-2">Top up your wallet</.link>
                  or ask an admin to configure M-Pesa.
                </p>
              </div>
            </div>
          <% else %>
            <div class="rounded-3xl bg-emerald-50 p-5 ring-1 ring-emerald-200">
              <p class="flex items-center gap-2 font-display text-base font-bold text-emerald-700">
                <.icon name="hero-check-badge" class="size-5" /> Stage is live
              </p>

              <p class="mt-1 text-sm text-emerald-800/80">
                {@created_trip.origin_name} -> {@created_trip.destination_name} - {VirtualStageWeb.ViewModels.time_hhmm(
                  @created_trip.departure_time
                )}
              </p>
            </div>

            <div class="rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100">
              <p class="flex items-center gap-2 text-xs font-semibold tracking-[0.12em] text-brand-cyan-deep uppercase">
                <.icon name="hero-sparkles" class="size-4" /> AI WhatsApp copy
              </p>

              <p class="mt-2 whitespace-pre-line text-sm leading-relaxed text-brand-slate">
                {@share_copy}
              </p>

              <div class="mt-3 flex gap-2">
                <a
                  href={"https://wa.me/?text=#{URI.encode_www_form(@share_copy)}"}
                  target="_blank"
                  rel="noopener"
                  class="min-h-11 flex-1 rounded-full bg-emerald-600 py-2.5 text-center text-sm font-semibold text-white"
                >
                  Share on WhatsApp
                </a>

                <a
                  href={~p"/trip/#{@created_trip.id}"}
                  class="min-h-11 flex-1 rounded-full bg-white py-2.5 text-center text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
                >
                  Preview
                </a>
              </div>
            </div>
          <% end %>

          <.link
            navigate="/driver"
            class="block min-h-12 rounded-full bg-brand-slate py-3 text-center text-sm font-semibold text-white"
          >
            Back to dashboard
          </.link>
        </div>

        <form
          :if={!@created_trip}
          id="trip-form"
          phx-submit={if @editing, do: "update_stage", else: "create_trip"}
          class="space-y-4"
        >
          <div id="route-fields" phx-change="update_route">
            <div class="grid grid-cols-2 gap-2">
              <label class="block">
                <span class="mb-1.5 block text-xs font-semibold text-brand-slate">From</span>
                <select
                  name="origin"
                  class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                >
                  <option :for={stage <- @stages} value={stage.name} selected={stage.name == @origin}>
                    {stage.name}
                  </option>
                </select>
              </label>

              <label class="block">
                <span class="mb-1.5 block text-xs font-semibold text-brand-slate">To</span>
                <select
                  name="destination"
                  class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                >
                  <option
                    :for={stage <- @stages}
                    value={stage.name}
                    selected={stage.name == @destination}
                  >
                    {stage.name}
                  </option>
                </select>
              </label>
            </div>

            <details
              :if={@advice && @advice.ok?}
              id="ai-fuel-advisor"
              phx-hook=".AdvisorAutoExpand"
              class="group mt-3 rounded-2xl bg-brand-cyan-soft p-3 text-xs text-brand-slate ring-1 ring-brand-cyan/25"
            >
              <summary class="flex cursor-pointer list-none items-center justify-between gap-2 [&::-webkit-details-marker]:hidden">
                <span class="flex items-center gap-1.5 font-semibold text-brand-cyan-deep">
                  <.icon name="hero-sparkles" class="size-3.5" /> AI fuel advisor
                </span>

                <span class="flex items-center gap-1 text-[11px] font-semibold text-brand-cyan-deep/80">
                  <span class="group-open:hidden">Expand</span>
                  <.icon name="hero-chevron-down" class="size-3.5 transition group-open:rotate-180" />
                </span>
              </summary>

              <div class="mt-2">
                <p>
                  Suggested split: KES {@advice.result["recommended_fuel_min_kes"]} - {@advice.result[
                    "recommended_fuel_max_kes"
                  ]} per seat
                </p>

                <div class="mt-2 flex flex-wrap gap-1.5">
                  <span
                    :for={landmark <- @advice.result["safe_landmarks"]}
                    class="rounded-full bg-white px-2 py-1 text-[11px] font-medium text-brand-slate ring-1 ring-brand-cyan/20"
                  >
                    {landmark}
                  </span>
                </div>
              </div>

              <script :type={Phoenix.LiveView.ColocatedHook} name=".AdvisorAutoExpand">
                export default {
                  mounted() {
                    this.expandTimer = setTimeout(() => {
                      this.el.open = true
                    }, 5000)
                  },
                  destroyed() {
                    clearTimeout(this.expandTimer)
                  }
                }
              </script>
            </details>
          </div>

          <div class="grid grid-cols-2 gap-3">
            <label class="block">
              <span class="mb-1.5 block text-xs font-semibold text-brand-slate">Departure</span>
              <input
                type="datetime-local"
                name="departure_time"
                value={@departure_time}
                class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                required
              />
            </label>

            <label class="block">
              <span class="mb-1.5 block text-xs font-semibold text-brand-slate">Fuel per seat (KES)</span>
              <input
                type="number"
                name="fuel_share"
                value={@fuel_share}
                min="0"
                step="10"
                class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                required
              />
            </label>
          </div>

          <div>
            <p class="mb-2 text-xs font-semibold text-brand-slate">Open seat positions (RHD)</p>

            <div class="grid grid-cols-2 gap-2">
              <button
                :for={{value, label} <- @seat_options}
                type="button"
                phx-click="toggle_seat"
                phx-value-seat={value}
                class={[
                  "min-h-12 rounded-2xl px-3 text-sm font-semibold ring-1 transition",
                  if(value in @open_seats,
                    do: "bg-brand-cyan text-white ring-brand-cyan",
                    else: "bg-app-mist text-brand-slate ring-slate-200"
                  )
                ]}
              >
                {label}
              </button>
            </div>
          </div>

          <button
            type="button"
            phx-click="toggle_women_only"
            class={[
              "flex min-h-12 w-full items-center justify-between rounded-2xl px-4 text-sm font-semibold ring-1",
              if(@women_only,
                do: "bg-violet-50 text-violet-700 ring-violet-200",
                else: "bg-app-mist text-brand-slate ring-slate-200"
              )
            ]}
          >
            Women only ride
            <span class="text-xs font-medium">{if @women_only, do: "On", else: "Off"}</span>
          </button>

          <p :if={@error} class="rounded-2xl bg-rose-50 px-3 py-2 text-sm font-medium text-rose-600">
            {@error}
          </p>

          <button
            type="submit"
            phx-disable-with="Publishing..."
            class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98]"
          >
            Publish virtual stage
          </button>
        </form>
      </div>
      <PC.bottom_nav active={:stage} role={@role} badges={Transit.driver_nav_badges(@user)} />
    </div>
    """
  end
end
