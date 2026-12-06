defmodule VirtualStageWeb.RideLive.Active do
  use VirtualStageWeb, :live_view

  alias VirtualStage.{Billing, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  defp traveler_anonymous_view(booking, role) do
    traveler = booking.traveler

    %{
      name: traveler.full_name,
      initials: VirtualStageWeb.ViewModels.initials(traveler.full_name),
      tone: VirtualStageWeb.ViewModels.tone_for(traveler.id),
      rating: decimal_float(traveler.rating_avg),
      rides: traveler.rating_count,
      verified: :erlang.==(traveler.kyc_status, :verified),
      phone:
        case :erlang.==(role, :driver) do
          false -> nil
          true -> traveler.phone_number
        end
    }
  end

  defp seconds_left(%{status: :pending_driver, inserted_at: inserted_at})
       when :erlang.not(:erlang.==(inserted_at, nil)) do
    deadline = DateTime.add(inserted_at, :erlang.*(15, 60), :second)
    :erlang.max(DateTime.diff(deadline, DateTime.utc_now(), :second), 0)
  end

  defp seconds_left(_ = _) do
    0
  end

  defp schedule_tick(%{status: :pending_driver}) do
    Process.send_after(:erlang.self(), :tick, 1000)
  end

  defp schedule_tick(%{status: :pending_payment}) do
    Process.send_after(:erlang.self(), :refresh, 3000)
  end

  defp schedule_tick(_ = _) do
    :ok
  end

  defp paid_and_matched?(%{status: status})
       when status in [:accepted, :in_transit, :completed],
       do: true

  defp paid_and_matched?(_booking), do: false

  defp chat_messages(booking) do
    if paid_and_matched?(booking), do: VirtualStage.Chat.list_messages(booking), else: []
  end

  defp safe_booking(_ = booking_id) do
    case Ecto.UUID.cast(booking_id) do
      {:ok, uuid} ->
        try do
          VirtualStage.Transit.get_booking_with_trip!(uuid)
        rescue
          _ in [Ecto.NoResultsError] -> nil
        end

      :error ->
        nil
    end
  end

  defp reload(_ = socket) do
    booking = VirtualStage.Transit.get_booking_with_trip!(socket.assigns.booking.id)
    role = socket.assigns.role

    Phoenix.LiveView.stream(
      Phoenix.Component.assign(
        Phoenix.Component.assign(
          Phoenix.Component.assign(
            Phoenix.Component.assign(
              Phoenix.Component.assign(
                Phoenix.Component.assign(
                  Phoenix.Component.assign(
                    Phoenix.Component.assign(socket, :booking, booking),
                    :traveler_pin,
                    case :erlang.==(role, :traveler) do
                      false -> nil
                      true -> booking.meetup_pin
                    end
                  ),
                  :pochi,
                  pochi_for(role, booking)
                ),
                :seconds_left,
                seconds_left(booking)
              ),
              :driver_view,
              driver_view(booking, role)
            ),
            :driver_contact,
            driver_contact(booking, role)
          ),
          :traveler_view,
          traveler_anonymous_view(booking, role)
        ),
        :receipt,
        receipt_for(booking, socket.assigns.user)
      ),
      :messages,
      chat_messages(booking),
      reset: true
    )
  end

  defp receipt_for(%{status: :completed} = booking, user) do
    co2 =
      case booking.co2_saved_kg do
        x when :erlang.orelse(:erlang."=:="(x, false), :erlang."=:="(x, nil)) ->
          Decimal.new("0.00")

        x ->
          x
      end

    case :erlang.==(Decimal.compare(co2, Decimal.new("0")), :gt) do
      false ->
        nil

      true ->
        impact = VirtualStage.Impact.humanize_impact(user)

        %{
          co2: Decimal.round(co2, 2),
          origin: booking.trip.origin_name,
          destination: booking.trip.destination_name,
          distance: booking.segment_distance_km,
          seats: booking.seats_booked,
          trees: impact.trees_equivalent,
          total_kg: impact.co2_saved_kg,
          share_text:
            VirtualStage.Impact.share_text(
              booking.trip.origin_name,
              booking.trip.destination_name,
              co2
            )
        }
    end
  end

  defp receipt_for(_booking, _user) do
    nil
  end

  attr :trip, :any, required: true
  attr :last_location, :any, default: nil
  attr :maps_key, :string, default: nil

  defp live_route_map(assigns) do
    trip = assigns.trip
    coordinates = trip.route_polyline.coordinates
    {min_lng, max_lng, min_lat, max_lat} = map_bounds(coordinates)

    {lat, lng} =
      case assigns.last_location do
        {lat, lng} when is_number(lat) and is_number(lng) ->
          {lat, lng}

        _ when is_number(trip.current_lat) and is_number(trip.current_lng) ->
          {trip.current_lat, trip.current_lng}

        _ ->
          {elem(trip.origin_point.coordinates, 1), elem(trip.origin_point.coordinates, 0)}
      end

    {origin_lng, origin_lat} = trip.origin_point.coordinates
    {dest_lng, dest_lat} = trip.destination_point.coordinates
    point = VirtualStage.RouteCatalog.point_from_lat_lng(lat, lng)

    eta =
      trip.destination_point
      |> VirtualStage.RouteCatalog.distance_km(point)
      |> then(&max(round(&1 / 25 * 60), 1))

    assigns =
      assign(assigns,
        points: map_polyline(coordinates, min_lng, max_lng, min_lat, max_lat),
        point: map_project(lng, lat, min_lng, max_lng, min_lat, max_lat),
        origin: map_project(origin_lng, origin_lat, min_lng, max_lng, min_lat, max_lat),
        destination: map_project(dest_lng, dest_lat, min_lng, max_lng, min_lat, max_lat),
        eta: eta,
        route_json:
          Jason.encode!(Enum.map(coordinates, fn {lng, lat} -> [lat * 1.0, lng * 1.0] end)),
        origin_json: Jason.encode!([origin_lat * 1.0, origin_lng * 1.0]),
        destination_json: Jason.encode!([dest_lat * 1.0, dest_lng * 1.0]),
        current_json: Jason.encode!([lat * 1.0, lng * 1.0])
      )

    ~H"""
    <div
      class="relative mt-3 overflow-hidden rounded-2xl bg-[#E8EEF5] ring-1 ring-slate-200"
      id="live-ride-map"
    >
      <div
        :if={@maps_key}
        id="google-live-ride-map"
        phx-hook="GoogleMap"
        phx-update="ignore"
        class="h-56 w-full"
        data-route={@route_json}
        data-origin={@origin_json}
        data-destination={@destination_json}
        data-current={@current_json}
        data-zoom="14"
      >
        <div
          data-google-map-fallback
          class="hidden h-56 w-full items-center justify-center text-xs font-semibold text-slate-500"
        >
          Route map unavailable - check the Google Maps key in admin.
        </div>
      </div>

      <svg
        :if={!@maps_key}
        viewBox="0 0 320 220"
        class="h-56 w-full"
        aria-label="Live ride map"
      >
        <defs>
          <linearGradient id="ride-map-bg" x1="0" y1="0" x2="0" y2="1">
            <stop stop-color="#F0F9FC" />
            <stop offset="1" stop-color="#E2E8F0" />
          </linearGradient>
        </defs>
        <rect width="320" height="220" fill="url(#ride-map-bg)" />
        <path d="M0 55 H320 M0 110 H320 M0 165 H320" stroke="#CBD5E1" stroke-width="1" opacity="0.35" />
        <path d="M80 0 V220 M160 0 V220 M240 0 V220" stroke="#CBD5E1" stroke-width="1" opacity="0.35" />
        <polyline
          points={@points}
          fill="none"
          stroke="#0284C7"
          stroke-width="9"
          stroke-linecap="round"
          stroke-linejoin="round"
          opacity="0.3"
        />
        <polyline
          points={@points}
          fill="none"
          stroke="#3E4C5E"
          stroke-width="3.5"
          stroke-dasharray="9 7"
          stroke-linecap="round"
        />
        <circle
          cx={elem(@origin, 0)}
          cy={elem(@origin, 1)}
          r="5"
          fill="#059669"
          stroke="#fff"
          stroke-width="2"
        />
        <circle
          cx={elem(@destination, 0)}
          cy={elem(@destination, 1)}
          r="5"
          fill="#E11D48"
          stroke="#fff"
          stroke-width="2"
        />
        <circle cx={elem(@point, 0)} cy={elem(@point, 1)} r="13" fill="#0284C7" opacity="0.28" />
        <circle
          cx={elem(@point, 0)}
          cy={elem(@point, 1)}
          r="6"
          fill="#0284C7"
          stroke="#fff"
          stroke-width="2.5"
        />
      </svg>

      <div class="absolute top-2.5 left-2.5 flex items-center gap-1.5 rounded-full bg-white/90 px-2.5 py-1 text-[10px] font-semibold text-brand-slate shadow-sm">
        <span class="size-1.5 animate-pulse rounded-full bg-emerald-500"></span> Live
      </div>

      <div class="absolute right-2.5 bottom-2.5 rounded-xl bg-callout-navy px-3 py-1.5 text-white shadow-lg">
        <p class="text-[9px] tracking-[0.14em] text-white/60 uppercase">ETA</p>
        <p class="font-display text-sm font-bold tabular-nums">{@eta} min</p>
      </div>

      <div class="absolute bottom-2.5 left-2.5 max-w-[60%] truncate rounded-xl bg-white/90 px-2.5 py-1.5 text-[10px] font-semibold text-brand-slate shadow-sm">
        {@trip.origin_name} -&gt; {@trip.destination_name}
      </div>
    </div>
    """
  end

  defp map_bounds(coordinates) do
    lngs = Enum.map(coordinates, &elem(&1, 0))
    lats = Enum.map(coordinates, &elem(&1, 1))
    min_lng = Enum.min(lngs)
    max_lng = Enum.max(lngs)
    min_lat = Enum.min(lats)
    max_lat = Enum.max(lats)
    pad_lng = max((max_lng - min_lng) * 0.15, 0.002)
    pad_lat = max((max_lat - min_lat) * 0.15, 0.002)
    {min_lng - pad_lng, max_lng + pad_lng, min_lat - pad_lat, max_lat + pad_lat}
  end

  defp map_project(lng, lat, min_lng, max_lng, min_lat, max_lat) do
    x = (lng - min_lng) / max(max_lng - min_lng, 0.000001) * 320
    y = (1 - (lat - min_lat) / max(max_lat - min_lat, 0.000001)) * 220
    {Float.round(x, 1), Float.round(y, 1)}
  end

  defp map_polyline(coordinates, min_lng, max_lng, min_lat, max_lat) do
    Enum.map_join(coordinates, " ", fn {lng, lat} ->
      {x, y} = map_project(lng, lat, min_lng, max_lng, min_lat, max_lat)
      "#{x},#{y}"
    end)
  end

  defp tracking_url(%{status: :in_transit, live_share_token: token})
       when is_binary(token) and token != "",
       do: "/track/#{token}"

  defp tracking_url(_booking), do: nil

  defp pochi_for(:traveler, %{pin_verified_at: nil}) do
    nil
  end

  defp pochi_for(:traveler, booking) do
    %{
      phone: booking.trip.driver.pochi_phone_number,
      amount:
        Decimal.to_integer(Decimal.mult(booking.trip.fuel_share_price_kes, booking.seats_booked)),
      driver_name: booking.trip.driver.full_name
    }
  end

  defp pochi_for(:driver, _booking) do
    nil
  end

  defp nav_path("wallet", _) do
    "/wallet"
  end

  defp nav_path("drive", _) do
    "/driver"
  end

  defp nav_path("ride", user) do
    case VirtualStage.Transit.active_ride_for(user) do
      nil -> "/explore"
      booking -> <<"/rides/", String.Chars.to_string(booking.id)::binary>>
    end
  end

  defp nav_path(_, _) do
    "/explore"
  end

  defp mount_booking(socket, user, booking) do
    case VirtualStage.Transit.participant?(booking, user) do
      x when :erlang.orelse(:erlang."=:="(x, false), :erlang."=:="(x, nil)) ->
        {:ok,
         Phoenix.LiveView.push_navigate(
           Phoenix.LiveView.put_flash(socket, :error, "That ride is not yours to view."),
           to: fallback_path(socket)
         )}

      _ ->
        case Phoenix.LiveView.connected?(socket) do
          x when :erlang.orelse(:erlang."=:="(x, false), :erlang."=:="(x, nil)) ->
            nil

          _ ->
            VirtualStage.Transit.subscribe(booking.id)
            VirtualStage.Transit.subscribe_track(booking.trip_id)
            schedule_tick(booking)
        end

        role =
          case VirtualStage.Transit.is_driver?(booking, user) do
            x when :erlang.orelse(:erlang."=:="(x, false), :erlang."=:="(x, nil)) -> :traveler
            _ -> :driver
          end

        {:ok,
         Phoenix.LiveView.stream(
           Phoenix.Component.assign(
             Phoenix.Component.assign(
               Phoenix.Component.assign(
                 Phoenix.Component.assign(
                   Phoenix.Component.assign(
                     Phoenix.Component.assign(
                       Phoenix.Component.assign(
                         Phoenix.Component.assign(
                           Phoenix.Component.assign(
                             Phoenix.Component.assign(
                               Phoenix.Component.assign(
                                 Phoenix.Component.assign(
                                   Phoenix.Component.assign(
                                     Phoenix.Component.assign(
                                       Phoenix.Component.assign(
                                         Phoenix.Component.assign(
                                           Phoenix.Component.assign(
                                             Phoenix.Component.assign(
                                               Phoenix.Component.assign(
                                                 Phoenix.Component.assign(
                                                   Phoenix.Component.assign(
                                                     Phoenix.Component.assign(
                                                       socket,
                                                       :page_title,
                                                       "Your ride"
                                                     ),
                                                     :user,
                                                     user
                                                   ),
                                                   :role,
                                                   role
                                                 ),
                                                 :booking,
                                                 booking
                                               ),
                                               :driver_view,
                                               driver_view(booking, role)
                                             ),
                                             :driver_contact,
                                             driver_contact(booking, role)
                                           ),
                                           :traveler_view,
                                           traveler_anonymous_view(booking, role)
                                         ),
                                         :receipt,
                                         receipt_for(booking, user)
                                       ),
                                       :traveler_pin,
                                       case :erlang.==(role, :traveler) do
                                         false -> nil
                                         true -> booking.meetup_pin
                                       end
                                     ),
                                     :pochi,
                                     pochi_for(role, booking)
                                   ),
                                   :seconds_left,
                                   seconds_left(booking)
                                 ),
                                 :pin_buffer,
                                 ""
                               )
                               |> Phoenix.Component.assign(:last_location, nil),
                               :pin_error,
                               nil
                             ),
                             :chat_error,
                             nil
                           ),
                           :rating,
                           0
                         ),
                         :rated?,
                         false
                       ),
                       :rating_error,
                       nil
                     ),
                     :topup,
                     nil
                   ),
                   :payment_simulated,
                   false
                 ),
                 :payment_demo,
                 case :lists.member(Application.get_env(:virtual_stage, :environment), [
                        :dev,
                        :test
                      ]) do
                   false -> Application.get_env(:virtual_stage, :demo_mode, false)
                   true -> true
                 end
               ),
               :payments_live?,
               VirtualStage.Integrations.payment_configured?()
             ),
             :payment_check_message,
             nil
           ),
           :messages,
           chat_messages(booking)
         )}
    end
  end

  def mount(%{"id" => booking_id}, _session, socket) do
    user = socket.assigns.current_user

    case safe_booking(booking_id) do
      nil ->
        {:ok,
         Phoenix.LiveView.push_navigate(
           Phoenix.LiveView.put_flash(socket, :error, "That ride could not be found."),
           to: fallback_path(socket)
         )}

      booking ->
        {:ok, mounted} = mount_booking(socket, user, booking)

        mounted =
          mounted
          |> Phoenix.Component.assign(:chip, status_chip(booking.status))
          |> Phoenix.Component.assign(
            :pending_phone,
            mounted.assigns.booking.payment_phone ||
              mounted.assigns.booking.traveler.phone_number ||
              mounted.assigns.user.phone_number
          )
          |> Phoenix.Component.assign(:payment_step, 1)
          |> Phoenix.Component.assign(
            :maps_key,
            VirtualStage.Integrations.google_maps_api_key()
          )

        mounted =
          if connected?(socket) and booking.status == :pending_payment do
            schedule_payment_steps(mounted)
          else
            Phoenix.Component.assign(mounted, :payment_step, 4)
          end

        {:ok, mounted}
    end
  end

  defp schedule_payment_steps(socket) do
    timers =
      for {step, delay_ms} <- [{2, 900}, {3, 1_800}, {4, 2_700}] do
        Process.send_after(self(), {:payment_step, step}, delay_ms)
      end

    socket
    |> Phoenix.Component.assign(:payment_step, 1)
    |> Phoenix.Component.assign(:payment_step_timers, timers)
  end

  defp cancel_payment_step_timers(socket) do
    Enum.each(socket.assigns[:payment_step_timers] || [], &Process.cancel_timer/1)
    Phoenix.Component.assign(socket, :payment_step_timers, [])
  end

  defp step_state(step, current) when current > step, do: :done
  defp step_state(step, current) when current == step, do: :active
  defp step_state(_step, _current), do: :pending

  defp status_chip(:pending_payment), do: {"Awaiting payment", :warning}
  defp status_chip(:pending_driver), do: {"Waiting for driver", :cyan}
  defp status_chip(:accepted), do: {"Matching successful", :cyan}
  defp status_chip(:in_transit), do: {"Matching complete", :success}
  defp status_chip(:completed), do: {"Ride complete", :success}
  defp status_chip(:declined), do: {"Declined", :warning}
  defp status_chip(_), do: {"Cancelled", :neutral}

  def handle_info({:payment_step, step}, socket) do
    if socket.assigns.booking.status == :pending_payment and
         is_nil(socket.assigns[:payment_check_message]) and
         socket.assigns.payment_step < step do
      {:noreply, Phoenix.Component.assign(socket, :payment_step, step)}
    else
      {:noreply, socket}
    end
  end

  def handle_info(:tick, socket) do
    booking = socket.assigns.booking

    case :erlang.==(booking.status, :pending_driver) do
      false ->
        {:noreply, socket}

      true ->
        seconds = seconds_left(booking)

        case :erlang."=<"(seconds, 0) do
          false -> Process.send_after(:erlang.self(), :tick, 1000)
          true -> Process.send_after(:erlang.self(), :refresh, 1500)
        end

        {:noreply, Phoenix.Component.assign(socket, :seconds_left, :erlang.max(seconds, 0))}
    end
  end

  def handle_info(:refresh, socket) do
    socket = reload(socket)

    case :erlang.==(socket.assigns.booking.status, :pending_payment) do
      false -> nil
      true -> Process.send_after(:erlang.self(), :refresh, 5000)
    end

    {:noreply, socket}
  end

  def handle_info({:location, lat, lng}, socket) do
    {:noreply,
     socket
     |> Phoenix.Component.assign(:last_location, {lat, lng})
     |> Phoenix.LiveView.push_event("map:update", %{current: [lat, lng]})}
  end

  def handle_info({:pin_verified, _booking}, socket) do
    {:noreply, reload(socket)}
  end

  def handle_info({:booking_created, _booking}, socket) do
    {:noreply, reload(socket)}
  end

  def handle_info({:booking_cancelled, _booking}, socket) do
    socket = reload(socket)

    {:noreply,
     put_flash(
       socket,
       :error,
       "Payment was not confirmed in time. The seat was released - please try again."
     )}
  end

  def handle_info({:booking_payment_pending, _booking}, socket) do
    {:noreply, reload(socket)}
  end

  def handle_info({:booking_accepted, _booking}, socket) do
    {:noreply, reload(socket)}
  end

  def handle_info({:booking_declined, _booking}, socket) do
    {:noreply,
     Phoenix.LiveView.put_flash(
       reload(socket),
       :info,
       "This match was declined. Any booking fee was refunded automatically."
     )}
  end

  def handle_info({:new_message, message}, socket) do
    {:noreply, Phoenix.LiveView.stream_insert(socket, :messages, message)}
  end

  def handle_info({:booking_completed, _booking}, socket) do
    {:noreply, reload(socket)}
  end

  def handle_event("driver_pin_digit", %{"digit" => digit}, socket) do
    buffer = <<socket.assigns.pin_buffer::binary, digit::binary>>

    case :erlang.>(String.length(buffer), 4) do
      false -> {:noreply, Phoenix.Component.assign(socket, :pin_buffer, buffer)}
      true -> {:noreply, socket}
    end
  end

  def handle_event("driver_pin_clear", _params, socket) do
    {:noreply,
     Phoenix.Component.assign(Phoenix.Component.assign(socket, :pin_buffer, ""), :pin_error, nil)}
  end

  def handle_event("driver_pin_verify", _params, socket) do
    booking = socket.assigns.booking

    point =
      case socket.assigns[:last_location] do
        {lat, lng} -> VirtualStage.RouteCatalog.point_from_lat_lng(lat, lng)
        _ -> nil
      end

    case VirtualStage.Transit.verify_meetup_pin(
           socket.assigns.user,
           booking.id,
           socket.assigns.pin_buffer,
           point
         ) do
      {:ok, booking} ->
        {:noreply,
         Phoenix.LiveView.put_flash(
           Phoenix.Component.assign(
             Phoenix.Component.assign(
               Phoenix.Component.assign(
                 socket,
                 :booking,
                 VirtualStage.Transit.get_booking_with_trip!(booking.id)
               ),
               :pin_buffer,
               ""
             ),
             :pin_error,
             nil
           ),
           :info,
           "PIN verified. Pochi card unlocked for the traveler."
         )}

      {:error, {:invalid_pin, remaining}} ->
        {:noreply,
         Phoenix.Component.assign(
           Phoenix.Component.assign(socket, :pin_buffer, ""),
           :pin_error,
           <<"Wrong PIN. ", String.Chars.to_string(remaining)::binary,
             " attempt(s) left before the match is locked.">>
         )}

      {:error, :pin_locked} ->
        {:noreply,
         Phoenix.Component.assign(
           Phoenix.Component.assign(socket, :pin_buffer, ""),
           :pin_error,
           "Too many attempts. Support has been notified."
         )}

      {:error, :not_ready} ->
        {:noreply,
         Phoenix.Component.assign(
           Phoenix.Component.assign(socket, :pin_buffer, ""),
           :pin_error,
           "This ride is not at the meetup stage yet."
         )}

      {:error, :not_authorized} ->
        {:noreply,
         Phoenix.LiveView.put_flash(socket, :error, "Only the driver can verify the PIN.")}

      {:error, _reason} ->
        {:noreply,
         Phoenix.Component.assign(socket, :pin_error, "Could not verify that PIN. Try again.")}
    end
  end

  def handle_event("send_message", %{"content" => content}, socket) do
    booking = socket.assigns.booking

    case VirtualStage.Chat.send_message(booking, socket.assigns.user, content) do
      {:ok, message} ->
        {:noreply,
         Phoenix.LiveView.stream_insert(
           Phoenix.Component.assign(socket, :chat_error, nil),
           :messages,
           message
         )}

      {:error, :not_authorized} ->
        {:noreply,
         Phoenix.Component.assign(socket, :chat_error, "You are not a participant in this ride.")}

      {:error, _reason} ->
        {:noreply, Phoenix.Component.assign(socket, :chat_error, "Message could not be sent.")}
    end
  end

  def handle_event("accept", _params, socket) do
    case VirtualStage.Transit.accept_booking(socket.assigns.user, socket.assigns.booking.id) do
      {:ok, _} ->
        {:noreply,
         Phoenix.LiveView.put_flash(
           reload(socket),
           :info,
           "Match accepted. Verify the PIN at the stage."
         )}

      {:error, :insufficient_funds} = error ->
        {:noreply, Phoenix.Component.assign(socket, :topup, error)}

      {:error, _} ->
        {:noreply,
         Phoenix.LiveView.put_flash(reload(socket), :error, "Could not accept this match.")}
    end
  end

  def handle_event("decline", _params, socket) do
    case VirtualStage.Transit.decline_booking(socket.assigns.user, socket.assigns.booking.id) do
      {:ok, _} ->
        {:noreply,
         Phoenix.LiveView.put_flash(reload(socket), :info, "Declined. The traveler was refunded.")}

      {:error, _} ->
        {:noreply, Phoenix.LiveView.put_flash(socket, :error, "Could not decline this match.")}
    end
  end

  def handle_event("cancel_ride", _params, socket) do
    case VirtualStage.Transit.cancel_booking(socket.assigns.user, socket.assigns.booking.id) do
      {:ok, _} ->
        {:noreply,
         socket
         |> Phoenix.LiveView.put_flash(
           :info,
           "Booking cancelled. Your booking fee was refunded and the seat was released."
         )
         |> Phoenix.LiveView.push_navigate(to: "/explore")}

      {:error, :ride_started} ->
        {:noreply,
         Phoenix.LiveView.put_flash(
           socket,
           :error,
           "The ride has already started. Use support if you need help."
         )}

      {:error, _} ->
        {:noreply, Phoenix.LiveView.put_flash(socket, :error, "Could not cancel this booking.")}
    end
  end

  def handle_event("cancel_accepted", _params, socket) do
    case VirtualStage.Transit.cancel_accepted_booking(
           socket.assigns.user,
           socket.assigns.booking.id
         ) do
      {:ok, _} ->
        {:noreply,
         Phoenix.LiveView.put_flash(
           reload(socket),
           :info,
           "Match cancelled. The traveller was refunded and the seats were released."
         )}

      {:error, _} ->
        {:noreply, Phoenix.LiveView.put_flash(socket, :error, "Could not cancel this match.")}
    end
  end

  def handle_event("traveller_no_show", _params, socket) do
    case VirtualStage.Transit.traveller_no_show(
           socket.assigns.user,
           socket.assigns.booking.id
         ) do
      {:ok, _} ->
        {:noreply,
         Phoenix.LiveView.put_flash(
           reload(socket),
           :info,
           "Traveller marked as a no-show. Their matchmaking fee was refunded and the seats were released."
         )}

      {:error, _} ->
        {:noreply, Phoenix.LiveView.put_flash(socket, :error, "Could not record the no-show.")}
    end
  end

  def handle_event("complete", _params, socket) do
    case VirtualStage.Transit.complete_booking(socket.assigns.user, socket.assigns.booking.id) do
      {:ok, _} ->
        {:noreply, Phoenix.LiveView.put_flash(reload(socket), :info, "Ride completed. Asante!")}

      {:error, _} ->
        {:noreply, Phoenix.LiveView.put_flash(socket, :error, "Could not complete the ride.")}
    end
  end

  def handle_event("rate_star", %{"rating" => rating}, socket) do
    case Integer.parse(to_string(rating)) do
      {value, ""} when value in 1..5 ->
        {:noreply, Phoenix.Component.assign(socket, :rating, value)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("rate", %{"comment" => comment}, socket) do
    booking = socket.assigns.booking
    rating = socket.assigns.rating

    case :erlang.==(rating, 0) do
      false ->
        case VirtualStage.Transit.rate_booking(socket.assigns.user, booking, %{
               rating: rating,
               comment: comment
             }) do
          {:ok, _review} ->
            socket =
              socket
              |> Phoenix.Component.assign(:rated?, true)
              |> Phoenix.Component.assign(:submitted_rating, rating)
              |> Phoenix.Component.assign(:submitted_comment, String.trim(comment))
              |> Phoenix.Component.assign(:rating_error, nil)

            {:noreply,
             Phoenix.LiveView.put_flash(
               socket,
               :info,
               "Thanks! Your rating keeps the community trustworthy."
             )}

          {:error, %Ecto.Changeset{}} ->
            {:noreply,
             Phoenix.Component.assign(socket, :rating_error, "You already rated this ride.")}

          {:error, _} ->
            {:noreply,
             Phoenix.Component.assign(socket, :rating_error, "Could not save your rating.")}
        end

      true ->
        {:noreply, Phoenix.Component.assign(socket, :rating_error, "Pick a star rating first.")}
    end
  end

  def handle_event("location", %{"lat" => lat, "lng" => lng}, socket) do
    booking = socket.assigns.booking

    if booking.status in [:accepted, :in_transit] do
      # Either participant can satisfy the destination geofence.
      VirtualStage.Transit.update_location(booking.trip, lat, lng)

      {:noreply,
       socket
       |> Phoenix.Component.assign(:last_location, {lat, lng})
       |> Phoenix.LiveView.push_event("map:update", %{current: [lat, lng]})}
    else
      {:noreply, socket}
    end
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, Phoenix.LiveView.push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  def handle_event("check_mpesa", _params, socket) do
    booking = socket.assigns.booking

    result =
      if booking.mpesa_checkout_request_id do
        Billing.reconcile_checkout(booking.mpesa_checkout_request_id)
      else
        {:error, :unknown_checkout_request}
      end

    socket = reload(socket)

    case result do
      {:ok, _request} ->
        {:noreply,
         socket
         |> cancel_payment_step_timers()
         |> Phoenix.Component.assign(:payment_check_message, nil)
         |> put_flash(:info, "Payment completed.")}

      {:error, {:mpesa_result, code, description}} ->
        {:noreply,
         socket
         |> cancel_payment_step_timers()
         |> Phoenix.Component.assign(
           :payment_check_message,
           "M-Pesa reported: #{description} (#{code}). Try again."
         )
         |> put_flash(:error, "Payment not completed.")}

      {:error, {:checkout_failed, _request}} ->
        {:noreply,
         socket
         |> cancel_payment_step_timers()
         |> Phoenix.Component.assign(
           :payment_check_message,
           "That M-Pesa payment failed. Resend the STK to retry."
         )
         |> put_flash(:error, "Payment not completed.")}

      _ ->
        if socket.assigns.booking.status == :pending_payment do
          {:noreply,
           socket
           |> cancel_payment_step_timers()
           |> Phoenix.Component.assign(
             :payment_check_message,
             "No confirmation yet. Check your phone and try again."
           )
           |> put_flash(:info, "No confirmation yet.")}
        else
          {:noreply, socket}
        end
    end
  end

  def handle_event("pending_phone", %{"phone" => phone}, socket) do
    {:noreply, Phoenix.Component.assign(socket, :pending_phone, phone)}
  end

  def handle_event("resend_stk", %{"phone" => phone}, socket) do
    phone = VirtualStage.Accounts.normalize_phone(phone)
    booking = socket.assigns.booking

    if VirtualStage.Accounts.valid_phone?(phone) do
      case Billing.create_traveler_fee_checkout(socket.assigns.user, booking, phone) do
        {:ok, checkout} ->
          case Transit.update_pending_checkout(booking, checkout.checkout_request_id, phone) do
            {:ok, _booking} ->
              {:noreply,
               socket
               |> cancel_payment_step_timers()
               |> reload()
               |> Phoenix.Component.assign(:pending_phone, phone)
               |> Phoenix.Component.assign(:payment_check_message, nil)
               |> schedule_payment_steps()
               |> put_flash(:info, "New STK push sent to #{phone}.")}

            {:error, _} ->
              {:noreply, put_flash(socket, :error, "Could not update the M-Pesa checkout.")}
          end

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not start a new STK push.")}
      end
    else
      {:noreply, put_flash(socket, :error, "Enter a valid M-Pesa number.")}
    end
  end

  defp fallback_path(_ = socket) do
    case :erlang.==(socket.assigns[:role], "driver") do
      false -> "/explore"
      true -> "/driver"
    end
  end

  defp driver_view(booking, _role) do
    driver = booking.trip.driver

    %{
      name: driver.full_name,
      initials: VirtualStageWeb.ViewModels.initials(driver.full_name),
      tone: VirtualStageWeb.ViewModels.tone_for(driver.id),
      rating: decimal_float(driver.rating_avg),
      rides: driver.rating_count,
      verified: :erlang.==(driver.kyc_status, :verified),
      vehicle:
        <<String.Chars.to_string(booking.trip.vehicle.color)::binary, " ",
          String.Chars.to_string(booking.trip.vehicle.make_model)::binary>>,
      plate: booking.trip.vehicle.license_plate,
      avatar: driver.avatar_url
    }
  end

  defp driver_contact(%{pin_verified_at: nil}, _role), do: nil

  defp driver_contact(booking, :traveler)
       when :erlang.orelse(
              :erlang.orelse(
                :erlang.orelse(
                  :erlang."=:="(booking.status, :pending_driver),
                  :erlang."=:="(booking.status, :accepted)
                ),
                :erlang."=:="(booking.status, :in_transit)
              ),
              :erlang."=:="(booking.status, :completed)
            ) do
    driver = booking.trip.driver
    vehicle = booking.trip.vehicle

    %{
      name: driver.full_name,
      initials: VirtualStageWeb.ViewModels.initials(driver.full_name),
      tone: VirtualStageWeb.ViewModels.tone_for(driver.id),
      rating: decimal_float(driver.rating_avg),
      rides: driver.rating_count,
      verified: :erlang.==(driver.kyc_status, :verified),
      phone: driver.phone_number,
      vehicle:
        <<String.Chars.to_string(vehicle.color)::binary, " ",
          String.Chars.to_string(vehicle.make_model)::binary>>,
      plate: vehicle.license_plate
    }
  end

  defp driver_contact(_booking, _role) do
    nil
  end

  defp decimal_float(nil) do
    5.0
  end

  defp decimal_float(%Decimal{} = value) do
    Float.round(Decimal.to_float(value), 1)
  end

  defp decimal_float(_ = value) when :erlang.is_number(value) do
    :erlang.*(value, 1.0)
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div
        :if={@booking.status in [:accepted, :in_transit]}
        id="geo-share"
        phx-hook="GeoShare"
        data-interval-ms="10000"
        class="hidden"
        aria-hidden="true"
      />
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
          {@booking.trip.origin_name} -> {@booking.trip.destination_name} - {VirtualStageWeb.ViewModels.time_hhmm(
            @booking.trip.departure_time
          )}
        </p>

        <div class="mt-4 flex flex-wrap gap-2">
          <PC.vibe_chip label={"Seat: " <> Enum.join(@booking.selected_seats, ", ")} tone={:glass} />
          <PC.vibe_chip label={"#{@booking.seats_booked} traveler(s)"} tone={:glass} />
          <PC.vibe_chip :if={@booking.trip.women_only} label="Women only" tone={:glass} />
        </div>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <div
          :if={@booking.status in [:pending_payment, :pending_driver]}
          id="privacy-lock"
          class="mb-4 flex items-start gap-3 rounded-3xl bg-app-mist p-4 ring-1 ring-slate-200"
        >
          <span class="grid size-10 shrink-0 place-items-center rounded-2xl bg-white text-brand-slate ring-1 ring-slate-200">
            <.icon name="hero-lock-closed" class="size-5" />
          </span>
          <div class="min-w-0">
            <p class="font-display text-sm font-bold text-brand-slate">
              Contact and chat stay private
            </p>
            <p class="mt-1 text-[11px] leading-relaxed text-muted">
              Phone numbers, in-app chat and the Lipa na Pochi collection number stay private
              while you wait. Chat opens once payment and a match are confirmed; phone and Pochi
              unlock at the handshake PIN.
            </p>
          </div>
        </div>

        <div
          :if={@booking.status == :pending_payment}
          class="overflow-hidden rounded-3xl bg-brand-cyan-soft ring-1 ring-brand-cyan/30"
          role="status"
          aria-live="polite"
        >
          <div class="p-5">
            <div class="relative mx-auto grid size-20 place-items-center">
              <span class="absolute size-20 animate-ping rounded-full bg-brand-cyan/25"></span>
              <span class="relative grid size-14 place-items-center rounded-full bg-brand-cyan text-white">
                <.icon name="hero-device-phone-mobile" class="size-7" />
              </span>
            </div>

            <p class="mt-3 text-center font-display text-xl font-extrabold text-slate-900">
              Complete your M-Pesa payment
            </p>

            <p class="mt-1 text-center text-sm leading-relaxed text-brand-slate">
              Safaricom sent an STK push to <span class="font-bold text-slate-900">{@pending_phone}</span>.
              Enter your M-Pesa PIN to confirm the
              <span class="font-bold text-slate-900">{VirtualStageWeb.ViewModels.money(
                @booking.traveler_fee_paid_kes
              )}</span>
              booking fee.
            </p>

            <ol id="mpesa-progress" class="mt-4 space-y-2 text-left" aria-live="polite">
              <%= for {step, title, hint} <- [
                {1, "Processing", "Checkout created"},
                {2, "STK Push Sent To Your Phone", @pending_phone},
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
                    {if @payment_check_message, do: "Payment not completed", else: "Payment Completed"}
                  </span>

                  <span :if={@payment_check_message} class="mt-0.5 block text-[10px] text-rose-600">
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
                    phx-click="check_mpesa"
                    class="mt-1.5 rounded-full bg-rose-600 px-3 py-1 text-[10px] font-bold text-white"
                  >
                    Try again
                  </button>
                </span>
              </li>
            </ol>

            <form
              id="stk-resend-form"
              phx-submit="resend_stk"
              phx-change="pending_phone"
              class="mt-3 space-y-2"
            >
              <label for="stk-phone" class="block text-[11px] font-semibold text-brand-slate">
                M-Pesa number for this STK push
              </label>

              <p class="text-[10px] text-muted">
                Defaults to the traveler's number - edit it if someone else is paying.
              </p>

              <input
                id="stk-phone"
                type="tel"
                name="phone"
                value={@pending_phone}
                autocomplete="tel"
                inputmode="tel"
                class="min-h-11 w-full rounded-xl border border-slate-200 bg-white px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
              />
              <button
                type="submit"
                phx-disable-with="Sending STK…"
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

        <div
          :if={@booking.status == :cancelled}
          class="rounded-3xl bg-rose-50 p-5 text-center ring-1 ring-rose-200"
          role="status"
        >
          <p class="font-display text-lg font-extrabold text-rose-800">Payment not completed</p>

          <p class="mt-1 text-sm text-rose-700">
            The M-Pesa confirmation did not arrive, so the seat was released and no booking fee was taken.
          </p>

          <.link
            navigate="/explore"
            class="mt-4 inline-flex min-h-11 items-center justify-center rounded-full bg-brand-slate px-5 text-sm font-semibold text-white"
          >
            Find another stage
          </.link>
        </div>

        <div
          :if={
            @role == :traveler and @booking.status in [:pending_payment, :pending_driver, :accepted]
          }
          class="mt-4 rounded-3xl bg-white p-4 ring-1 ring-slate-200"
        >
          <button
            type="button"
            id="cancel-ride"
            phx-click="cancel_ride"
            data-confirm="Cancel this booking? Your booking fee will be refunded to your wallet."
            class="min-h-11 w-full rounded-full bg-white py-2.5 text-sm font-semibold text-rose-600 ring-1 ring-rose-200"
          >
            Cancel booking
          </button>

          <p class="mt-2 text-center text-[10px] text-muted">
            Free cancellation before the handshake PIN. Your booking fee is refunded to your wallet.
          </p>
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
                  else: "Auto-refund after 15 minutes. Your booking fee is safe."}
              </p>
            </div>
            <PC.countdown seconds={@seconds_left} />
          </div>

          <div :if={@role == :driver} class="mt-3 flex gap-2">
            <button
              type="button"
              phx-click="accept"
              phx-disable-with="Accepting..."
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

          <div :if={@role == :traveler} class="mt-4 border-t border-slate-200 pt-4">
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
              <div class="rounded-xl bg-white px-3 py-2 ring-1 ring-slate-200">
                <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">Car</p>

                <p class="mt-0.5 text-xs font-semibold text-brand-slate">{@driver_view.vehicle}</p>
              </div>

              <div class="rounded-xl bg-white px-3 py-2 ring-1 ring-slate-200">
                <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">Plate</p>

                <p class="mt-0.5 font-display text-xs font-bold tracking-wide text-brand-slate">
                  {@driver_view.plate}
                </p>
              </div>
            </div>

            <p class="mt-3 flex items-start gap-1.5 text-[11px] leading-relaxed text-emerald-700">
              <.icon name="hero-check-circle" class="mt-0.5 size-3.5 shrink-0" />
              Booking fee received. Contact the driver to agree your pickup while you wait.
            </p>

            <div :if={@driver_contact} class="mt-3 space-y-2">
              <a
                href={"tel:" <> @driver_contact.phone}
                class="flex min-h-11 items-center justify-between gap-3 rounded-xl bg-white px-3 text-xs font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                <span class="flex items-center gap-2">
                  <.icon name="hero-phone" class="size-4 text-brand-cyan" /> Call driver
                </span>
                <span class="tabular-nums text-muted">{@driver_contact.phone}</span>
              </a>
            </div>
          </div>
        </div>

        <div
          :if={@booking.status in [:accepted, :in_transit]}
          class="mt-4 rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100"
        >
          <div class="flex items-center justify-between">
            <p class="font-display text-sm font-bold text-brand-slate">
              {if @booking.pin_verified_at, do: "Live ride map", else: "Handshake PIN"}
            </p>
            <PC.status_pill label={elem(@chip, 0)} tone={elem(@chip, 1)} dot />
          </div>

          <div :if={@booking.pin_verified_at} class="mt-3">
            <.live_route_map
              trip={@booking.trip}
              last_location={@last_location}
              maps_key={@maps_key}
            />

            <p class="mt-2 text-center text-[11px] leading-relaxed text-muted">
              Meetup confirmed. Follow the live position as you head to the destination stage.
            </p>
          </div>

          <div :if={@role == :traveler && is_nil(@booking.pin_verified_at)} class="mt-3">
            <PC.pin_boxes pin={@traveler_pin || "----"} />
            <p class="mt-3 text-center text-xs leading-relaxed text-muted">
              Read this PIN to {@driver_view.name} at the stage. Only share it once
              you are inside the car and the plate {@driver_view.plate} matches.
            </p>
          </div>

          <div :if={@role == :driver && is_nil(@booking.pin_verified_at)} class="mt-2">
            <p class="text-xs font-semibold text-brand-slate">
              Ask {@traveler_view.name} for their 4 digit PIN.
            </p>
            <PC.pin_boxes pin={@pin_buffer || "----"} class="mt-3" />
            <p :if={@pin_error} class="mt-2 text-xs font-semibold text-rose-600">{@pin_error}</p>

            <div class="mt-3 grid grid-cols-3 gap-2">
              <button
                :for={digit <- ~w(1 2 3 4 5 6 7 8 9 0)}
                type="button"
                phx-click="driver_pin_digit"
                phx-value-digit={digit}
                class="min-h-11 rounded-xl bg-white text-sm font-bold text-brand-slate ring-1 ring-slate-200"
              >
                {digit}
              </button>
            </div>

            <div class="mt-2 flex gap-2">
              <button
                type="button"
                phx-click="driver_pin_clear"
                class="min-h-10 flex-1 rounded-full bg-white text-xs font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                Clear
              </button>

              <button
                type="button"
                phx-click="driver_pin_verify"
                class="min-h-10 flex-1 rounded-full bg-brand-slate text-xs font-bold text-white"
              >
                Verify
              </button>
            </div>
          </div>

          <div
            :if={@role == :driver && @booking.status == :accepted}
            class="mt-4 rounded-2xl bg-rose-50 p-3 ring-1 ring-rose-200"
          >
            <p class="text-xs font-bold text-rose-900">Post-accept safety</p>

            <p class="mt-1 text-[11px] leading-relaxed text-rose-800">
              If you cannot make it, or the traveller does not show up, release the match.
              The traveller's matchmaking fee is refunded and the seats reopen.
            </p>

            <div class="mt-2 flex gap-2">
              <button
                type="button"
                id="cancel-accepted-match"
                phx-click="cancel_accepted"
                data-confirm="Cancel this accepted match? The traveller's matchmaking fee will be refunded."
                class="min-h-10 flex-1 rounded-full bg-rose-600 px-3 text-xs font-bold text-white"
              >
                Cancel match
              </button>

              <button
                type="button"
                id="traveller-no-show"
                phx-click="traveller_no_show"
                data-confirm="Mark the traveller as a no-show? Their matchmaking fee will be refunded."
                class="min-h-10 flex-1 rounded-full bg-white px-3 text-xs font-bold text-rose-700 ring-1 ring-rose-300"
              >
                Traveller no-show
              </button>
            </div>
          </div>
        </div>

        <div
          :if={@booking.status in [:accepted, :in_transit, :completed]}
          id="ride-trip-meta"
          class="mt-4 overflow-hidden rounded-3xl bg-callout-navy p-5 text-white shadow-sm"
        >
          <div class="flex items-start justify-between gap-3">
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
              {if @role == :traveler, do: "Driver confirmed", else: "Rider confirmed"}
            </p>

            <span
              :if={@booking.status == :in_transit}
              class="shrink-0 rounded-full bg-brand-cyan/20 px-2.5 py-1 text-[10px] font-bold text-brand-cyan"
            >
              Live
            </span>
          </div>

          <div class="mt-3 flex items-center gap-3">
            <PC.avatar
              initials={
                if @role == :traveler, do: @driver_view.initials, else: @traveler_view.initials
              }
              tone={if @role == :traveler, do: @driver_view.tone, else: @traveler_view.tone}
              size="lg"
              ring
            />
            <div class="min-w-0">
              <p class="truncate font-display text-lg font-bold">
                {if @role == :traveler, do: @driver_view.name, else: @traveler_view.name}
              </p>
              <PC.rating
                rating={if @role == :traveler, do: @driver_view.rating, else: @traveler_view.rating}
                rides={if @role == :traveler, do: @driver_view.rides, else: @traveler_view.rides}
                light
              />
            </div>
          </div>

          <div class="mt-3 flex items-start gap-2 rounded-2xl bg-white/10 px-3 py-2.5">
            <span class="mt-0.5 grid size-7 shrink-0 place-items-center rounded-lg bg-white/10 text-brand-cyan">
              <.icon name="hero-map-pin" class="size-3.5" />
            </span>
            <div class="min-w-0">
              <p class="truncate text-xs font-semibold">
                {@booking.trip.origin_name} -&gt; {@booking.trip.destination_name}
              </p>
              <p class="mt-0.5 text-[10px] text-white/55">
                Departure {VirtualStageWeb.ViewModels.time_hhmm(@booking.trip.departure_time)}
              </p>
            </div>
          </div>

          <div class="mt-2 grid grid-cols-2 gap-2 text-xs">
            <div class="rounded-2xl bg-white/10 px-3 py-2.5">
              <p class="text-[10px] uppercase text-white/50">Vehicle</p>
              <p class="mt-0.5 font-semibold">{@driver_view.vehicle}</p>
            </div>

            <div class="rounded-2xl bg-white/10 px-3 py-2.5">
              <p class="text-[10px] uppercase text-white/50">Plate</p>
              <p class="mt-0.5 font-bold">{@driver_view.plate}</p>
            </div>
          </div>

          <div class="mt-2 grid grid-cols-2 gap-2 text-xs">
            <div class="rounded-2xl bg-white/10 px-3 py-2.5">
              <p class="text-[10px] uppercase text-white/50">Driver</p>
              <p class="mt-0.5 truncate font-semibold">{@driver_view.name}</p>
            </div>

            <div class="rounded-2xl bg-white/10 px-3 py-2.5">
              <p class="text-[10px] uppercase text-white/50">Rider</p>
              <p class="mt-0.5 truncate font-semibold">{@traveler_view.name}</p>
            </div>
          </div>

          <a
            :if={@role == :traveler && @driver_contact}
            href={"tel:" <> @driver_contact.phone}
            class="mt-2 flex min-h-11 items-center justify-between rounded-2xl bg-white/10 px-4 text-sm font-semibold"
          >
            <span><.icon name="hero-phone" class="mr-2 inline size-4 text-brand-cyan" /> Call driver</span>
            <span class="tabular-nums text-white/75">{@driver_contact.phone}</span>
          </a>

          <div :if={@pochi} class="mt-2 rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-[10px] font-semibold tracking-wide text-brand-cyan uppercase">
              Lipa na Pochi
            </p>
            <a
              href={"tel:" <> @pochi.phone}
              class="mt-0.5 block font-display text-base font-bold tabular-nums"
            >
              {@pochi.phone}
            </a>
            <p class="mt-0.5 text-[10px] text-white/60">
              Pay {@pochi.amount} KES fuel share directly to {@pochi.driver_name}.
            </p>
          </div>

          <div :if={tracking_url(@booking)} class="mt-2">
            <p class="text-[10px] font-semibold tracking-wide text-brand-cyan uppercase">
              Live tracking
            </p>
            <p class="mt-0.5 text-[10px] leading-relaxed text-white/55">
              Private link with this trip, car and driver details for someone you trust.
            </p>

            <div class="mt-2 flex flex-col gap-2 sm:flex-row">
              <a
                id="ride-tracking-open"
                href={tracking_url(@booking)}
                target="_blank"
                rel="noopener"
                class="inline-flex min-h-10 flex-1 items-center justify-center gap-2 rounded-full bg-white/10 px-4 text-xs font-semibold text-white ring-1 ring-white/15"
              >
                <.icon name="hero-arrow-top-right-on-square" class="size-4 text-brand-cyan" />
                Open live map
              </a>

              <div
                id="ride-tracking-share"
                phx-hook="TrackingShare"
                data-track-url={tracking_url(@booking)}
                class="flex-1"
              >
                <button
                  type="button"
                  data-share
                  class="min-h-10 w-full rounded-full bg-brand-cyan px-4 text-xs font-bold text-brand-slate"
                >
                  Share tracking link
                </button>
              </div>
            </div>
          </div>

          <div :if={@role == :driver && @booking.status == :in_transit} class="mt-3">
            <p class="text-[11px] leading-relaxed text-white/60">
              The ride completes automatically when GPS reaches the destination stage. Use the fallback only if
              needed.
            </p>
            <button
              type="button"
              id="complete-ride"
              phx-click="complete"
              phx-disable-with="Completing..."
              class="mt-2 min-h-11 w-full rounded-full bg-brand-cyan px-4 text-sm font-bold text-brand-slate"
            >
              Complete ride
            </button>
          </div>

          <p class="mt-3 text-[10px] leading-relaxed text-white/45">
            Your booking fee is already paid to Vroom. Fuel share is paid directly to the driver.
          </p>
        </div>

        <div
          :if={@booking.status == :completed && @role == :driver}
          id="driver-receipt"
          class="mt-4 rounded-3xl bg-app-mist p-5 ring-1 ring-slate-200"
        >
          <p class="flex items-center gap-2 font-display text-lg font-extrabold text-brand-slate">
            <.icon name="hero-document-text" class="size-5 text-brand-cyan-deep" /> Ride receipt
          </p>

          <p class="mt-1 text-sm text-muted">
            {@booking.trip.origin_name} -> {@booking.trip.destination_name} - {VirtualStageWeb.ViewModels.time_hhmm(
              @booking.trip.departure_time
            )}
          </p>

          <div class="mt-3 space-y-2 text-sm">
            <div class="flex items-center justify-between gap-3 rounded-xl bg-white px-3 py-2 ring-1 ring-slate-100">
              <span class="text-muted">Seats matched</span>
              <span class="font-semibold text-brand-slate">{@booking.seats_booked}</span>
            </div>

            <div class="flex items-center justify-between gap-3 rounded-xl bg-white px-3 py-2 ring-1 ring-slate-100">
              <span class="text-muted">Virtual-stage fee</span>
              <span class="font-semibold text-brand-slate">KES {VirtualStageWeb.ViewModels.money(
                @booking.trip.stage_fee_paid_kes
              )}</span>
            </div>

            <div class="flex items-center justify-between gap-3 rounded-xl bg-white px-3 py-2 ring-1 ring-slate-100">
              <span class="text-muted">Fuel share per seat</span>
              <span class="font-semibold text-brand-slate">KES {VirtualStageWeb.ViewModels.money(
                @booking.trip.fuel_share_price_kes
              )}</span>
            </div>

            <div class="flex items-center justify-between gap-3 rounded-xl bg-white px-3 py-2 ring-1 ring-slate-100">
              <span class="text-muted">CO2 saved</span>
              <span class="font-semibold text-emerald-700">{@booking.co2_saved_kg} kg</span>
            </div>
          </div>

          <p class="mt-3 text-[11px] leading-relaxed text-muted">
            Fuel is paid to you directly by the traveler via Lipa na Pochi. Vroom only keeps the flat stage fee.
          </p>
        </div>

        <div
          :if={@receipt && @role == :traveler}
          id="green-receipt"
          class="mt-4 rounded-3xl bg-emerald-50 p-5 ring-1 ring-emerald-200"
        >
          <p class="flex items-center gap-2 font-display text-lg font-extrabold text-emerald-800">
            <.icon name="hero-check-badge" class="size-5" /> Green receipt
          </p>

          <p class="mt-1 font-display text-base font-bold text-emerald-900">Awesome commute!</p>

          <p class="mt-2 text-sm text-emerald-800">
            You saved <span class="font-bold">{@receipt.co2} kg of CO2</span>
            on {@receipt.origin} -> {@receipt.destination}.
          </p>

          <div id="eco-share" phx-hook="EcoShare" data-share-text={@receipt.share_text} class="mt-3">
            <button
              type="button"
              class="min-h-11 w-full rounded-full bg-emerald-600 text-sm font-bold text-white"
            >
              Share my eco-impact
            </button>
          </div>
        </div>

        <div
          :if={@booking.status == :completed && !@rated?}
          class="mt-4 rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100"
        >
          <p class="font-display text-sm font-bold text-brand-slate">
            <%= if @role == :driver do %>
              How was your rider {@traveler_view.name}?
            <% else %>
              How was the ride with {@driver_view.name}?
            <% end %>
          </p>

          <form id="rating-form" phx-submit="rate" class="mt-2 space-y-3">
            <div class="mt-3">
              <PC.star_rating rating={@rating} id="rating-stars" />

              <p class="mt-2 text-center text-xs text-muted">
                {if @rating > 0,
                  do: "#{@rating} of 5 stars selected",
                  else: "Tap a star to rate"}
              </p>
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
              disabled={@rating == 0}
              class={[
                "min-h-11 w-full rounded-full py-2.5 text-sm font-semibold text-white transition",
                if(@rating == 0,
                  do: "cursor-not-allowed bg-slate-300",
                  else: "bg-brand-slate active:scale-[0.99]"
                )
              ]}
            >
              Submit rating
            </button>
          </form>
        </div>

        <div
          :if={@booking.status == :completed && @rated?}
          class="mt-4 rounded-3xl bg-emerald-50 p-4 ring-1 ring-emerald-200"
        >
          <p class="font-display text-sm font-bold text-emerald-900">Thanks for your rating!</p>

          <PC.star_rating
            rating={@submitted_rating || 0}
            interactive={false}
            id="submitted-rating"
            class="mt-3"
          />

          <p
            :if={@submitted_comment not in [nil, ""]}
            class="mt-2 text-center text-xs text-emerald-800"
          >
            {@submitted_comment}
          </p>
        </div>

        <div :if={@booking.status in [:accepted, :in_transit, :completed]} class="mt-6">
          <h2 class="font-display text-base font-bold text-brand-slate">Ride chat</h2>

          <p class="mt-1 text-xs text-muted">
            Phone and Pochi numbers are hidden until the PIN is verified.
          </p>

          <div
            id="messages"
            phx-update="stream"
            phx-hook="ChatScroll"
            class="mt-2 flex max-h-72 flex-col gap-2 overflow-y-auto rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100"
          >
            <div
              :for={{id, message} <- @streams.messages}
              id={id}
              class="rounded-2xl bg-white px-3 py-2 text-xs text-brand-slate ring-1 ring-slate-100"
            >
              <p class="text-[10px] font-semibold text-muted">{message.sender_id}</p>

              <p class="mt-0.5">{message.content}</p>
            </div>
          </div>

          <form id="chat-form" phx-submit="send_message" class="mt-2 flex gap-2">
            <input
              type="text"
              name="content"
              placeholder={"Message #{if @role == :driver, do: @traveler_view.name, else: @driver_view.name}"}
              autocomplete="off"
              required
              class="min-h-11 w-full rounded-full border border-slate-200 bg-white px-4 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
            />
            <button
              type="submit"
              class="grid size-11 shrink-0 place-items-center rounded-full bg-brand-slate text-white"
              aria-label="Send"
            >
              <.icon name="hero-paper-airplane" class="size-5" />
            </button>
          </form>
        </div>
      </div>
      <PC.bottom_nav active={:ride} role={@role} ride_href={"/rides/#{@booking.id}"} />
    </div>
    """
  end
end
