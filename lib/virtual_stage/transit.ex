defmodule VirtualStage.Transit do
  @moduledoc """
  Vroom lifecycle: trips, PostGIS matching, seat-locked bookings, stage
  fee charging, the 4 digit handshake PIN and live tracking.

  Concurrency rules:
    * `request_booking/3` and `accept_booking/2` run inside `Ecto.Multi` and take
      row locks (`FOR UPDATE`) on the trip before touching seats.
    * a driver declines or the Oban timeout fires -> the traveler fee is refunded
      atomically to the wallet or restored as a promo credit.
    * the driver never receives `meetup_pin` in assigns and the traveler never
      sees `pochi_phone_number` before `pin_verified_at` is set.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.{Accounts, Billing, Impact, Repo, RouteCatalog}
  alias VirtualStage.Accounts.User
  alias VirtualStage.Transit.{Booking, Review, RouteAlert, Trip, Vehicle}

  alias VirtualStage.Workers.{
    ExpireBookingWorker,
    GenerateDisputeDossierWorker,
    PendingPaymentExpiryWorker,
    PushNotifyWorker
  }

  alias VirtualStage.Chat

  @booking_expiry_minutes 15
  @pin_max_attempts 5
  # Arrival radius for automatic destination-geofence ride completion.
  @destination_geofence_m 200

  # Compile-time SQL: pickup must be located before dropoff along the polyline.
  @line_locate_sql "ST_LineLocatePoint(?::geometry, ST_SetSRID(ST_MakePoint(?, ?), 4326)) < ST_LineLocatePoint(?::geometry, ST_SetSRID(ST_MakePoint(?, ?), 4326))"

  ## Trips

  def get_trip(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> Repo.get(Trip, uuid)
      :error -> nil
    end
  end

  def get_trip!(id) do
    Repo.one!(
      from t in Trip,
        where: t.id == ^id,
        preload: [:driver, :vehicle]
    )
  end

  def get_public_trip!(id) do
    Repo.one!(
      from t in Trip,
        where: t.id == ^id,
        preload: [:driver, :vehicle]
    )
  end

  def create_trip(%User{} = driver, attrs) do
    vehicle = get_vehicle!(driver, attrs[:vehicle_id] || attrs["vehicle_id"])

    origin = attrs[:origin_point] || attrs["origin_point"]
    destination = attrs[:destination_point] || attrs["destination_point"]

    with true <- Accounts.verified_driver?(driver) || {:error, :kyc_required},
         true <- not is_nil(driver.pochi_phone_number) || {:error, :pochi_required},
         {:ok, origin} <- ensure_point(origin),
         {:ok, destination} <- ensure_point(destination),
         {:ok, polyline} <- route_polyline(origin, destination) do
      attrs =
        attrs
        |> Map.new(fn {key, value} -> {to_string(key), value} end)
        |> Map.merge(%{
          "driver_id" => driver.id,
          "vehicle_id" => vehicle.id,
          "origin_point" => origin,
          "destination_point" => destination,
          "route_polyline" => polyline
        })

      %Trip{}
      |> Trip.changeset(attrs)
      |> Repo.insert()
      |> case do
        {:ok, trip} ->
          notify_matching_route_alerts(trip)
          {:ok, trip}

        error ->
          error
      end
    end
  end

  @doc """
  Fulfils unfulfilled "Notify Me" route alerts that match a newly published stage
  and pushes an in-app notification to each waiting traveler.

  This closes the demand loop behind the admin AI digest: an unmatched search on
  Juja → CBD is flagged `fulfilled` the moment a driver opens that stage.
  """
  def notify_matching_route_alerts(%Trip{} = trip) do
    alerts =
      Repo.all(
        from a in RouteAlert,
          where: a.fulfilled == false,
          where: a.origin_name == ^trip.origin_name,
          where: a.destination_name == ^trip.destination_name
      )

    for alert <- alerts do
      Repo.update_all(from(a in RouteAlert, where: a.id == ^alert.id), set: [fulfilled: true])

      enqueue_push(alert.traveler_id, %{
        title: "A stage just opened on your route",
        body:
          "#{trip.origin_name} → #{trip.destination_name} at " <>
            "#{VirtualStageWeb.ViewModels.time_hhmm(trip.departure_time)} now has " <>
            "#{trip.available_seats} seat(s).",
        url: "/trip/#{trip.id}"
      })
    end

    {:ok, length(alerts)}
  end

  defp get_vehicle!(driver, vehicle_id) do
    Repo.one!(
      from v in Vehicle,
        where: v.id == ^vehicle_id and v.driver_id == ^driver.id
    )
  end

  defp ensure_point(%Geo.Point{} = point), do: {:ok, point}

  defp ensure_point(%{"lat" => lat, "lng" => lng}) when is_number(lat) and is_number(lng),
    do: {:ok, RouteCatalog.point_from_lat_lng(lat, lng)}

  defp ensure_point(_), do: {:error, :invalid_point}

  defp route_polyline(origin, destination) do
    VirtualStage.Services.Routing.route(origin, destination)
  end

  @doc """
  PostGIS matching: pickup within 1,500m of the route, dropoff within 1,500m and
  further along the line, enough open seats, and the corridor preferences.
  """
  def match_trips(%{} = params) do
    pickup = params[:pickup]
    dropoff = params[:dropoff]
    date = params[:date] || Date.utc_today()
    seats_needed = params[:seats_needed] || 1
    traveler = params[:traveler]

    {pickup_lng, pickup_lat} = pickup.coordinates
    {dropoff_lng, dropoff_lat} = dropoff.coordinates

    {start_dt, end_dt} = day_window(date)

    query =
      from t in Trip,
        join: d in assoc(t, :driver),
        join: v in assoc(t, :vehicle),
        where: t.status == :open,
        where: t.available_seats >= ^seats_needed,
        where: t.departure_time >= ^start_dt,
        where: t.departure_time < ^end_dt,
        where:
          fragment(
            "ST_DWithin(?, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography, 1500)",
            t.route_polyline,
            ^pickup_lng,
            ^pickup_lat
          ),
        where:
          fragment(
            "ST_DWithin(?, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography, 1500)",
            t.route_polyline,
            ^dropoff_lng,
            ^dropoff_lat
          ),
        where:
          fragment(
            @line_locate_sql,
            t.route_polyline,
            ^pickup_lng,
            ^pickup_lat,
            t.route_polyline,
            ^dropoff_lng,
            ^dropoff_lat
          ),
        order_by: [asc: t.departure_time],
        limit: 30,
        preload: [driver: d, vehicle: v]

    query =
      if params[:women_only] do
        where(query, [t], t.women_only == true)
      else
        query
      end

    query =
      case traveler do
        %User{gender: :female} ->
          query

        %User{} ->
          where(query, [t], t.women_only == false)

        nil ->
          query
      end

    query =
      case params[:vibe_tags] do
        tags when is_list(tags) and tags != [] ->
          where(query, [t, d], fragment("? && ?", d.vibe_tags, ^tags))

        _ ->
          query
      end

    Repo.all(query)
  end

  @doc """
  Lifetime carbon impact per vehicle from completed rides on the platform.

  Returns a map keyed by vehicle id with `%{co2_kg: Decimal, rides: integer}`.
  """
  def vehicle_impact_stats(vehicle_ids) when is_list(vehicle_ids) do
    ids = vehicle_ids |> Enum.reject(&is_nil/1) |> Enum.uniq()

    if ids == [] do
      %{}
    else
      Repo.all(
        from b in Booking,
          join: t in assoc(b, :trip),
          where: t.vehicle_id in ^ids and b.status == :completed,
          group_by: t.vehicle_id,
          select: {t.vehicle_id, coalesce(sum(b.co2_saved_kg), 0), count(b.id)}
      )
      |> Map.new(fn {vehicle_id, co2, rides} ->
        {vehicle_id, %{co2_kg: to_co2_decimal(co2), rides: rides}}
      end)
    end
  end

  defp to_co2_decimal(%Decimal{} = value), do: Decimal.round(value, 2)
  defp to_co2_decimal(value) when is_integer(value), do: Decimal.new(value)
  defp to_co2_decimal(value) when is_float(value), do: Decimal.from_float(value)
  defp to_co2_decimal(_), do: Decimal.new("0.00")

  defp day_window(%Date{} = date) do
    start_dt = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
    end_dt = DateTime.add(start_dt, 1, :day)
    now = DateTime.utc_now()

    # Today's search only returns stages that have not already departed.
    start_dt =
      if Date.compare(date, DateTime.to_date(now)) == :eq and
           DateTime.compare(start_dt, now) == :lt do
        now
      else
        start_dt
      end

    {start_dt, end_dt}
  end

  def list_trips_for_driver(%User{id: driver_id}) do
    Repo.all(
      from t in Trip,
        where: t.driver_id == ^driver_id,
        order_by: [desc: t.departure_time],
        preload: [:vehicle, :bookings]
    )
  end

  def list_open_trips do
    Repo.all(
      from t in Trip,
        where: t.status == :open,
        order_by: [asc: t.departure_time],
        limit: 20,
        preload: [:driver, :vehicle]
    )
  end

  def seats_state(%Trip{} = trip) do
    case Map.get(seats_state_for([trip]), trip.id) do
      nil -> %{open: MapSet.new(trip.open_seat_positions), booked: MapSet.new()}
      state -> state
    end
  end

  @doc """
  Batch seat state for a whole deck.

  One bookings query for every trip instead of one query per card — this is the
  hot path when the rider opens/refreshes Explore.
  """
  def seats_state_for([]), do: %{}

  def seats_state_for(trips) when is_list(trips) do
    trip_ids = Enum.map(trips, & &1.id)

    booked =
      Repo.all(
        from b in Booking,
          where: b.trip_id in ^trip_ids and b.status in [:accepted, :in_transit, :completed],
          select: {b.trip_id, b.selected_seats}
      )
      |> Enum.reduce(%{}, fn {trip_id, seats}, acc ->
        Map.update(acc, trip_id, MapSet.new(seats || []), fn existing ->
          MapSet.union(existing, MapSet.new(seats || []))
        end)
      end)

    Map.new(trips, fn trip ->
      {trip.id,
       %{
         open: MapSet.new(trip.open_seat_positions),
         booked: Map.get(booked, trip.id, MapSet.new())
       }}
    end)
  end

  ## Route alerts ("Notify Me")

  def create_route_alert(%User{} = traveler, attrs) do
    %RouteAlert{}
    |> RouteAlert.changeset(%{
      traveler_id: traveler.id,
      origin_name: attrs[:origin_name],
      origin_point: attrs[:origin_point],
      destination_name: attrs[:destination_name],
      destination_point: attrs[:destination_point],
      desired_time: attrs[:desired_time] || DateTime.add(DateTime.utc_now(), 86_400, :second)
    })
    |> Repo.insert()
  end

  def count_open_alerts do
    Repo.aggregate(from(a in RouteAlert, where: a.fulfilled == false), :count)
  end

  ## Booking request + stage fee

  @doc """
  Creates (or revives) a booking and charges the traveler stage fee in strict
  order: promo credit, wallet, then M-Pesa STK.

  Returns:
    * `{:ok, {:pending_driver, booking}}` when the fee was covered instantly
    * `{:ok, {:awaiting_payment, booking, checkout}}` when an STK push was sent
    * `{:error, {:insufficient_funds, fee, balance, :traveler}}`
    * `{:error, :seat_taken}` / `{:error, :not_found}` / `{:error, :already_booked}`
  """
  def request_booking(%User{} = traveler, trip_id, params) do
    seats = params[:selected_seats] || []
    seats_booked = length(seats)
    fee = Billing.traveler_fee(seats_booked)
    payment = params[:payment] || :auto

    existing =
      Repo.one(
        from b in Booking,
          where: b.trip_id == ^trip_id and b.traveler_id == ^traveler.id,
          lock: "FOR UPDATE"
      )

    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.run(:trip, fn repo, _changes -> lock_trip(repo, trip_id) end)
      |> Ecto.Multi.run(:validate, fn _repo, %{trip: trip} ->
        validate_request(trip, traveler, seats, existing)
      end)
      |> Ecto.Multi.run(:booking, fn _repo, %{trip: trip} ->
        upsert_booking(existing, trip, traveler, seats, fee, params)
      end)
      |> Ecto.Multi.run(:payment, fn repo, %{booking: booking} ->
        Billing.charge_traveler(repo, traveler, fee, booking, payment)
      end)
      |> Ecto.Multi.run(:final_booking, fn repo, %{booking: booking, payment: payment} ->
        status = if payment.source == :mpesa_stk, do: :pending_payment, else: :pending_driver

        booking
        |> Booking.changeset(%{
          status: status,
          payment_source: payment.source,
          traveler_fee_paid_kes: payment.paid
        })
        |> repo.update()
      end)

    case Repo.transaction(multi) do
      {:ok, %{final_booking: booking, payment: %{source: :mpesa_stk}}} ->
        phone = params[:payment_phone] || traveler.phone_number

        case Billing.create_traveler_fee_checkout(traveler, booking, phone) do
          {:ok, checkout} ->
            booking =
              booking
              |> Booking.changeset(%{
                mpesa_checkout_request_id: checkout.checkout_request_id,
                payment_phone: phone,
                status: :pending_payment
              })
              |> Repo.update!()

            schedule_pending_payment_expiry(booking)
            broadcast_booking(booking.id, {:booking_payment_pending, booking})
            {:ok, {:awaiting_payment, booking, checkout}}

          {:error, reason} ->
            # The seat reservation is committed before the STK call. If the
            # checkout cannot start, release it immediately instead of leaving
            # a ghost pending-payment booking that never reaches the driver.
            _ = cancel_unpaid_booking(booking.id)
            {:error, {:payment_start_failed, reason}}
        end

      {:ok, %{final_booking: booking}} ->
        booking = schedule_expiry(booking)
        notify_driver(booking)
        broadcast_booking(booking.id, {:booking_created, booking})
        {:ok, {:pending_driver, booking}}

      {:error, step, reason, _changes} ->
        {:error, normalize_error(step, reason)}
    end
  end

  defp lock_trip(repo, trip_id) do
    case repo.one(
           from t in Trip,
             where: t.id == ^trip_id,
             lock: "FOR UPDATE",
             preload: [:driver, :vehicle]
         ) do
      nil -> {:error, :not_found}
      trip -> {:ok, trip}
    end
  end

  defp validate_request(trip, traveler, seats, existing) do
    cond do
      trip.status != :open ->
        {:error, :trip_closed}

      not Enum.all?(seats, &(&1 in trip.open_seat_positions)) or seats == [] ->
        {:error, :seat_taken}

      length(seats) > trip.available_seats ->
        {:error, :not_enough_seats}

      trip.women_only and traveler.gender not in [:female] ->
        {:error, :women_only}

      existing && existing.status in [:pending_driver, :accepted, :in_transit] ->
        {:error, :already_booked}

      true ->
        {:ok, :validated}
    end
  end

  defp upsert_booking(nil, trip, traveler, seats, fee, params) do
    %Booking{}
    |> Booking.changeset(%{
      trip_id: trip.id,
      traveler_id: traveler.id,
      seats_booked: length(seats),
      selected_seats: seats,
      pickup_point: params[:pickup_point],
      dropoff_point: params[:dropoff_point],
      traveler_fee_paid_kes: fee,
      payment_phone: params[:payment_phone] || traveler.phone_number,
      status: :pending_payment,
      live_share_token: Ecto.UUID.generate()
    })
    |> Repo.insert()
  end

  defp upsert_booking(%Booking{} = booking, trip, traveler, seats, fee, params) do
    booking
    |> Booking.changeset(%{
      trip_id: trip.id,
      traveler_id: traveler.id,
      seats_booked: length(seats),
      selected_seats: seats,
      pickup_point: params[:pickup_point],
      dropoff_point: params[:dropoff_point],
      traveler_fee_paid_kes: fee,
      payment_phone: params[:payment_phone] || traveler.phone_number,
      status: :pending_payment,
      pin_attempts: 0,
      pin_verified_at: nil,
      meetup_pin: nil
    })
    |> Repo.update()
  end

  defp normalize_error(_step, %Ecto.Changeset{} = changeset) do
    {:changeset, changeset}
  end

  # Public errors are plain reasons: UI code matches on :seat_taken,
  # :already_booked, {:insufficient_funds, amount, balance, role}, ...
  defp normalize_error(_step, reason), do: reason

  @doc """
  Confirms a traveler stage fee paid through M-Pesa STK. Idempotent: a booking
  that already moved past `pending_payment` is returned unchanged.
  """
  def confirm_stk_booking(booking_id, amount_paid) do
    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.run(:booking, fn repo, _ ->
        case repo.one(from b in Booking, where: b.id == ^booking_id, lock: "FOR UPDATE") do
          nil -> {:error, :booking_not_found}
          booking -> {:ok, booking}
        end
      end)
      |> Ecto.Multi.run(:confirmed, fn repo, %{booking: booking} ->
        if booking.status == :pending_payment do
          booking
          |> Booking.changeset(%{
            status: :pending_driver,
            payment_source: :mpesa_stk,
            traveler_fee_paid_kes: amount_paid || booking.traveler_fee_paid_kes
          })
          |> repo.update()
        else
          {:ok, booking}
        end
      end)

    case Repo.transaction(multi) do
      {:ok, %{confirmed: booking}} ->
        booking = schedule_expiry(booking)
        notify_driver(booking)
        broadcast_booking(booking.id, {:booking_created, booking})
        {:ok, booking}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  @pending_payment_expiry_minutes 10

  @doc "Cancels a booking that never received M-Pesa confirmation."
  def cancel_unpaid_booking(booking_id) do
    case Repo.get(Booking, booking_id) do
      %Booking{status: :pending_payment} = booking ->
        booking
        |> Booking.changeset(%{status: :cancelled, expiry_job_id: nil})
        |> Repo.update()
        |> case do
          {:ok, cancelled} ->
            broadcast_booking(cancelled.id, {:booking_cancelled, cancelled})
            {:ok, cancelled}

          {:error, changeset} ->
            {:error, changeset}
        end

      %Booking{} ->
        {:error, :invalid_status}

      nil ->
        {:error, :not_found}
    end
  end

  defp schedule_pending_payment_expiry(booking) do
    scheduled_at =
      DateTime.add(DateTime.utc_now(), @pending_payment_expiry_minutes * 60, :second)

    %{"booking_id" => booking.id}
    |> PendingPaymentExpiryWorker.new(scheduled_at: scheduled_at)
    |> Oban.insert()
  end

  defp schedule_expiry(booking) do
    if booking.status == :pending_driver do
      scheduled_at =
        DateTime.add(DateTime.utc_now(), @booking_expiry_minutes * 60, :second)

      {:ok, job} =
        %{"booking_id" => booking.id}
        |> ExpireBookingWorker.new(scheduled_at: scheduled_at)
        |> Oban.insert()

      booking
      |> Booking.changeset(%{expiry_job_id: job.id})
      |> Repo.update!()
    else
      booking
    end
  end

  defp cancel_expiry(%Booking{expiry_job_id: nil}), do: :ok

  defp cancel_expiry(%Booking{expiry_job_id: job_id}) do
    Oban.cancel_job(job_id)
    :ok
  rescue
    _ -> :ok
  end

  defp notify_driver(booking) do
    booking = Repo.preload(booking, [:trip, :traveler], force: true)
    broadcast_driver(booking.trip.driver_id, {:new_booking_request, booking})

    enqueue_push(booking.trip.driver_id, %{
      title: "New match request",
      body:
        "#{booking.traveler.full_name} wants #{booking.seats_booked} seat(s) on your #{booking.trip.origin_name} stage",
      url: "/driver"
    })

    :ok
  end

  ## Driver acceptance

  def accept_booking(%User{} = driver, booking_id) do
    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.run(:booking, fn repo, _ -> lock_booking(repo, booking_id) end)
      |> Ecto.Multi.run(:authorize, fn repo, %{booking: booking} ->
        trip = repo.one!(from t in Trip, where: t.id == ^booking.trip_id, lock: "FOR UPDATE")

        cond do
          trip.driver_id != driver.id -> {:error, :not_authorized}
          booking.status != :pending_driver -> {:error, :invalid_status}
          true -> {:ok, trip}
        end
      end)
      |> Ecto.Multi.run(:seats, fn _repo, %{booking: booking, authorize: trip} ->
        remaining = trip.open_seat_positions -- booking.selected_seats

        if length(remaining) == length(trip.open_seat_positions) - booking.seats_booked do
          {:ok, remaining}
        else
          {:error, :seat_taken}
        end
      end)
      |> Ecto.Multi.run(:driver_payment, fn repo, %{booking: booking} ->
        Billing.charge_driver(repo, driver, booking)
      end)
      |> Ecto.Multi.run(:accepted, fn repo, %{booking: booking, driver_payment: payment} ->
        booking
        |> Booking.accept_changeset(%{
          status: :accepted,
          meetup_pin: generate_pin(),
          pin_attempts: 0,
          driver_fee_paid_kes: payment.paid,
          expiry_job_id: nil
        })
        |> repo.update()
      end)
      |> Ecto.Multi.run(:trip_update, fn repo,
                                         %{authorize: trip, seats: remaining, accepted: booking} ->
        trip
        |> Trip.changeset(%{
          open_seat_positions: remaining,
          available_seats: length(remaining),
          status: if(remaining == [], do: :full, else: :open)
        })
        |> repo.update()
        |> case do
          {:ok, trip} -> {:ok, %{trip: trip, booking: booking}}
          {:error, changeset} -> {:error, changeset}
        end
      end)

    case Repo.transaction(multi) do
      {:ok, %{accepted: booking, trip_update: %{trip: trip}}} ->
        cancel_expiry(booking)
        booking = Repo.preload(booking, [:traveler, :trip], force: true)
        broadcast_booking(booking.id, {:booking_accepted, booking})
        broadcast_driver(booking.trip.driver_id, {:booking_accepted, booking})

        enqueue_push(booking.traveler_id, %{
          title: "Matching successful",
          body:
            "#{driver.full_name} accepted your seat. Show the handshake PIN at #{trip.origin_name}.",
          url: "/rides/#{booking.id}"
        })

        Chat.post_meetup_tip(booking, trip)

        {:ok, booking}

      {:error, step, reason, _changes} ->
        {:error, normalize_error(step, reason)}
    end
  end

  defp lock_booking(repo, booking_id) do
    case repo.one(from b in Booking, where: b.id == ^booking_id, lock: "FOR UPDATE") do
      nil -> {:error, :not_found}
      booking -> {:ok, booking}
    end
  end

  defp generate_pin do
    pin = 1000 + rem(:crypto.bytes_to_integer(:crypto.strong_rand_bytes(4)), 9000)
    Integer.to_string(pin)
  end

  ## Decline / timeout / refunds

  def decline_booking(%User{} = driver, booking_id, reason \\ :declined) do
    do_decline(booking_id, {:driver, driver.id}, reason)
  end

  def expire_booking(booking_id) do
    do_decline(booking_id, :system, :timeout)
  end

  defp do_decline(booking_id, actor, reason) do
    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.run(:booking, fn repo, _ -> lock_booking(repo, booking_id) end)
      |> Ecto.Multi.run(:authorize, fn repo, %{booking: booking} ->
        trip = repo.one!(from t in Trip, where: t.id == ^booking.trip_id)

        cond do
          actor == :system -> {:ok, trip}
          match?({:driver, _}, actor) and trip.driver_id == elem(actor, 1) -> {:ok, trip}
          true -> {:error, :not_authorized}
        end
      end)
      |> Ecto.Multi.run(:valid_status, fn _repo, %{booking: booking} ->
        if booking.status == :pending_driver, do: {:ok, :ok}, else: {:error, :invalid_status}
      end)
      |> Ecto.Multi.run(:refund, fn repo, %{booking: booking} ->
        Billing.refund_traveler(repo, booking)
      end)
      |> Ecto.Multi.run(:declined, fn repo, %{booking: booking} ->
        booking
        |> Booking.changeset(%{status: :declined, expiry_job_id: nil})
        |> repo.update()
      end)

    case Repo.transaction(multi) do
      {:ok, %{declined: booking, refund: refund}} ->
        cancel_expiry(booking)
        booking = Repo.preload(booking, [:traveler, :trip], force: true)

        broadcast_booking(booking.id, {:booking_declined, booking})
        broadcast_driver(booking.trip.driver_id, {:booking_declined, booking})

        enqueue_push(booking.traveler_id, %{
          title: "Booking update",
          body:
            case {reason, refund[:refunded_to]} do
              {:timeout, :free_credit} ->
                "Driver didn't respond in time. Your free swipe has been restored."

              {:timeout, :wallet} ->
                "Driver didn't respond in time. Your stage fee is back in your wallet."

              {_, :free_credit} ->
                "Driver declined this match. Your free swipe has been restored."

              {_, _} ->
                "Driver declined this match. Your stage fee has been refunded to your wallet."
            end,
          url: "/wallet"
        })

        {:ok, booking}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  ## PIN handshake

  @doc """
  Verifies the 4 digit meetup PIN. Only the driver can submit it. On mismatch the
  attempt counter is persisted (up to 5) and the 5th failure enqueues the AI
  dispute dossier worker.
  """
  def verify_meetup_pin(%User{} = driver, booking_id, pin, point \\ nil) do
    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.run(:booking, fn repo, _ -> lock_booking(repo, booking_id) end)
      |> Ecto.Multi.run(:outcome, fn repo, %{booking: booking} ->
        trip = repo.one!(from t in Trip, where: t.id == ^booking.trip_id)

        cond do
          trip.driver_id != driver.id ->
            {:error, :not_authorized}

          booking.status != :accepted ->
            {:error, :not_ready}

          booking.pin_attempts >= @pin_max_attempts ->
            {:error, :pin_locked}

          to_string(pin) == booking.meetup_pin ->
            booking
            |> Booking.changeset(%{
              status: :in_transit,
              pin_verified_at: DateTime.utc_now(),
              meetup_verified_point: point
            })
            |> repo.update()
            |> case do
              {:ok, booking} -> {:ok, {:verified, booking}}
              {:error, changeset} -> {:error, changeset}
            end

          true ->
            attempts = booking.pin_attempts + 1

            booking
            |> Booking.changeset(%{pin_attempts: attempts})
            |> repo.update!()

            {:ok, {:invalid_pin, @pin_max_attempts - attempts, attempts}}
        end
      end)

    case Repo.transaction(multi) do
      {:ok, %{outcome: {:verified, booking}}} ->
        booking = Repo.preload(booking, [:traveler, :trip], force: true)
        broadcast_booking(booking.id, {:pin_verified, booking})

        enqueue_push(booking.traveler_id, %{
          title: "Matching complete",
          body: "Meetup confirmed. Your Lipa na Pochi payment card is now unlocked.",
          url: "/rides/#{booking.id}"
        })

        {:ok, booking}

      {:ok, %{outcome: {:invalid_pin, remaining, attempts}}} ->
        maybe_enqueue_dispute(booking_id, attempts)
        {:error, {:invalid_pin, remaining}}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  defp maybe_enqueue_dispute(booking_id, attempts) when attempts >= @pin_max_attempts do
    %{"booking_id" => booking_id}
    |> GenerateDisputeDossierWorker.new()
    |> Oban.insert()

    broadcast_booking(booking_id, {:pin_locked, booking_id})
    :ok
  end

  defp maybe_enqueue_dispute(_booking_id, _attempts), do: :ok

  ## Live tracking

  def update_location(%Trip{} = trip, lat, lng) do
    trip
    |> Trip.changeset(%{current_lat: lat * 1.0, current_lng: lng * 1.0})
    |> Repo.update()
    |> case do
      {:ok, trip} ->
        broadcast_track(trip.id, {:location, lat * 1.0, lng * 1.0})
        # The destination stage is the authoritative ride-completion signal.
        _ = check_destination_geofence(trip, lat, lng)
        {:ok, trip}

      error ->
        error
    end
  end

  @doc """
  Completes every in-transit booking on the trip once the shared location is
  inside the destination stage geofence. Returns the completion results.
  """
  def check_destination_geofence(
        %Trip{destination_point: %Geo.Point{coordinates: {dest_lng, dest_lat}}} = trip,
        lat,
        lng
      ) do
    distance_m = RouteCatalog.haversine({lat * 1.0, lng * 1.0}, {dest_lat, dest_lng})

    if distance_m <= @destination_geofence_m do
      Repo.all(
        from b in Booking,
          where: b.trip_id == ^trip.id and b.status == :in_transit
      )
      |> Enum.map(&complete_booking_from_geofence/1)
    else
      []
    end
  end

  def check_destination_geofence(_trip, _lat, _lng), do: []

  def destination_geofence_m, do: @destination_geofence_m

  def get_booking_by_track_token(token) do
    case Ecto.UUID.cast(token) do
      {:ok, uuid} ->
        Repo.one(
          from b in Booking,
            where: b.live_share_token == ^uuid,
            preload: [traveler: [], trip: [:driver, :vehicle]]
        )

      :error ->
        nil
    end
  end

  ## Completion and ratings

  @doc """
  Completes an `:in_transit` booking and credits the carbon impact atomically.

  The booking's `segment_distance_km` / `co2_saved_kg` receipt and both users'
  lifetime `total_co2_saved_kg` / `total_shared_rides` counters are written in a
  single `Ecto.Multi` transaction with row locks, so a retry can never double
  count. The trip completion and PubSub broadcast only happen after commit.
  """
  def complete_booking(%User{} = actor, booking_id) do
    booking = Repo.one!(from b in Booking, where: b.id == ^booking_id, preload: [:trip])
    participant? = actor.id in [booking.traveler_id, booking.trip.driver_id]

    cond do
      not participant? ->
        {:error, :not_authorized}

      booking.status != :in_transit ->
        {:error, :invalid_status}

      true ->
        do_complete_booking(booking)
    end
  end

  @doc """
  Completes a ride from the destination geofence. Idempotent: only
  `:in_transit` bookings are eligible.
  """
  def complete_booking_from_geofence(%Booking{id: booking_id}) do
    case Repo.one(from b in Booking, where: b.id == ^booking_id, preload: [:trip]) do
      %Booking{status: :in_transit} = booking -> do_complete_booking(booking)
      _ -> {:error, :invalid_status}
    end
  end

  defp do_complete_booking(%Booking{} = booking) do
    settings = Billing.get_settings()
    distance_km = Impact.segment_distance_km(booking)

    co2_kg =
      Impact.co2_saved_kg(distance_km, booking.seats_booked, settings.co2_factor_kg_per_km)

    Ecto.Multi.new()
    |> Ecto.Multi.run(:booking, fn repo, _changes ->
      booking
      |> Booking.complete_changeset(%{
        status: :completed,
        segment_distance_km: distance_km,
        co2_saved_kg: co2_kg
      })
      |> repo.update()
    end)
    |> Ecto.Multi.run(:traveler_impact, fn repo, %{booking: completed} ->
      credit_impact(repo, completed.traveler_id, completed.co2_saved_kg)
    end)
    |> Ecto.Multi.run(:driver_impact, fn repo, %{booking: completed} ->
      credit_impact(repo, booking.trip.driver_id, completed.co2_saved_kg)
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{booking: completed}} ->
        maybe_complete_trip(completed.trip_id)
        broadcast_booking(completed.id, {:booking_completed, completed})
        {:ok, completed}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  defp credit_impact(repo, user_id, %Decimal{} = co2_kg) do
    user =
      repo.one!(
        from u in User,
          where: u.id == ^user_id,
          lock: "FOR UPDATE"
      )

    total_kg = Decimal.add(user.total_co2_saved_kg || Decimal.new("0.00"), co2_kg)
    total_rides = (user.total_shared_rides || 0) + 1

    user
    |> Ecto.Changeset.change(%{
      total_co2_saved_kg: Decimal.round(total_kg, 2),
      total_shared_rides: total_rides
    })
    |> repo.update()
  end

  defp maybe_complete_trip(trip_id) do
    trip = Repo.get!(Trip, trip_id)

    has_active =
      Repo.exists?(
        from b in Booking, where: b.trip_id == ^trip_id and b.status in [:accepted, :in_transit]
      )

    unless has_active, do: Repo.update(Trip.changeset(trip, %{status: :completed}))
  end

  @doc """
  Stores a post trip rating, recomputes the reviewee average, and enqueues the AI
  review summary refresh.
  """
  def rate_booking(%User{} = reviewer, %Booking{} = booking, attrs) do
    booking = Repo.preload(booking, [:trip], force: true)
    participant? = reviewer.id in [booking.traveler_id, booking.trip.driver_id]

    reviewee_id =
      if reviewer.id == booking.traveler_id, do: booking.trip.driver_id, else: booking.traveler_id

    cond do
      not participant? ->
        {:error, :not_authorized}

      booking.status != :completed ->
        {:error, :invalid_status}

      true ->
        case %Review{}
             |> Review.changeset(%{
               booking_id: booking.id,
               reviewer_id: reviewer.id,
               reviewee_id: reviewee_id,
               rating: attrs[:rating],
               comment: attrs[:comment]
             })
             |> Repo.insert() do
          {:ok, review} ->
            refresh_rating(reviewee_id)

            %{"user_id" => reviewee_id}
            |> VirtualStage.Workers.SummarizeReviewsWorker.new()
            |> Oban.insert()

            {:ok, review}

          {:error, changeset} ->
            {:error, changeset}
        end
    end
  end

  defp refresh_rating(user_id) do
    stats =
      Repo.one(
        from r in Review,
          where: r.reviewee_id == ^user_id,
          select: %{avg: avg(r.rating), count: count(r.id)}
      )

    case stats do
      %{avg: nil} ->
        :ok

      %{avg: avg, count: count} ->
        average =
          case avg do
            %Decimal{} = decimal -> Decimal.round(decimal, 2)
            number when is_number(number) -> Decimal.round(Decimal.from_float(number * 1.0), 2)
          end

        {1, _} =
          Repo.update_all(from(u in User, where: u.id == ^user_id),
            set: [rating_avg: average, rating_count: count]
          )

        :ok
    end
  end

  def list_reviews_for(user_id, limit \\ 20) do
    Repo.all(
      from r in Review,
        where: r.reviewee_id == ^user_id and not is_nil(r.comment),
        order_by: [desc: r.inserted_at],
        limit: ^limit,
        select: r.comment
    )
  end

  ## Queries for LiveViews

  def list_bookings_for_traveler(%User{id: traveler_id}) do
    Repo.all(
      from b in Booking,
        where: b.traveler_id == ^traveler_id,
        order_by: [desc: b.updated_at],
        preload: [trip: [:driver, :vehicle]]
    )
  end

  @doc "Points a pending booking at a fresh STK checkout and payer number."
  def update_pending_checkout(%Booking{} = booking, checkout_request_id, phone) do
    booking
    |> Booking.changeset(%{
      mpesa_checkout_request_id: checkout_request_id,
      payment_phone: phone,
      status: :pending_payment
    })
    |> Repo.update()
  end

  def get_booking_with_trip!(booking_id) do
    Repo.one!(
      from b in Booking,
        where: b.id == ^booking_id,
        preload: [:traveler, trip: [:driver, :vehicle]]
    )
  end

  def get_booking!(booking_id), do: Repo.get!(Booking, booking_id)

  def participant?(%Booking{} = booking, %User{id: user_id}) do
    booking = Repo.preload(booking, [:trip], force: true)
    user_id == booking.traveler_id or user_id == booking.trip.driver_id
  end

  def is_driver?(%Booking{} = booking, %User{id: user_id}) do
    booking = Repo.preload(booking, [:trip], force: true)
    booking.trip.driver_id == user_id
  end

  def pending_requests_for(%User{id: driver_id}) do
    Repo.all(
      from b in Booking,
        join: t in assoc(b, :trip),
        where: t.driver_id == ^driver_id and b.status == :pending_driver,
        order_by: [asc: b.inserted_at],
        preload: [:traveler, trip: [:vehicle]]
    )
  end

  def active_ride_for(%User{id: traveler_id}) do
    Repo.one(
      from b in Booking,
        where: b.traveler_id == ^traveler_id and b.status in [:accepted, :in_transit],
        order_by: [desc: b.updated_at],
        limit: 1,
        preload: [trip: [:driver, :vehicle]]
    )
  end

  def has_open_trip?(%User{id: driver_id}) do
    Repo.exists?(
      from t in Trip,
        where: t.driver_id == ^driver_id and t.status in [:open, :full, :in_progress]
    )
  end

  def list_bookings_for_driver(%User{id: driver_id}) do
    Repo.all(
      from b in Booking,
        join: t in assoc(b, :trip),
        where: t.driver_id == ^driver_id and b.status in [:accepted, :in_transit],
        order_by: [desc: b.updated_at],
        preload: [:traveler, trip: [:vehicle]]
    )
  end

  def completed_rides_for_driver(%User{id: driver_id}) do
    Repo.aggregate(
      from(b in Booking,
        join: t in assoc(b, :trip),
        where: t.driver_id == ^driver_id and b.status == :completed
      ),
      :count
    )
  end

  def count_active_rides do
    Repo.aggregate(from(b in Booking, where: b.status in [:accepted, :in_transit]), :count)
  end

  def total_bookings, do: Repo.aggregate(Booking, :count)

  ## Vehicles

  def list_vehicles(%User{id: driver_id}) do
    Repo.all(from v in Vehicle, where: v.driver_id == ^driver_id, order_by: [asc: v.inserted_at])
  end

  def get_vehicle_for(%User{id: driver_id}) do
    Repo.one(from v in Vehicle, where: v.driver_id == ^driver_id, limit: 1)
  end

  def create_vehicle(%User{} = driver, attrs) do
    attrs =
      attrs
      |> Map.new(fn {key, value} -> {to_string(key), value} end)
      |> Map.put("driver_id", driver.id)

    %Vehicle{}
    |> Vehicle.changeset(attrs)
    |> Repo.insert()
  end

  def update_vehicle(%Vehicle{} = vehicle, attrs) do
    vehicle
    |> Vehicle.changeset(Map.new(attrs, fn {key, value} -> {to_string(key), value} end))
    |> Repo.update()
  end

  def change_vehicle(%Vehicle{} = vehicle, attrs \\ %{}) do
    Vehicle.changeset(vehicle, attrs)
  end

  ## PubSub helpers

  def subscribe(booking_id) do
    Phoenix.PubSub.subscribe(VirtualStage.PubSub, "booking:#{booking_id}")
  end

  def subscribe_driver(driver_id) do
    Phoenix.PubSub.subscribe(VirtualStage.PubSub, "driver:#{driver_id}")
  end

  def subscribe_track(trip_id) do
    Phoenix.PubSub.subscribe(VirtualStage.PubSub, "track:#{trip_id}")
  end

  defp broadcast_booking(booking_id, message) do
    Phoenix.PubSub.broadcast(VirtualStage.PubSub, "booking:#{booking_id}", message)
  end

  defp broadcast_driver(driver_id, message) do
    Phoenix.PubSub.broadcast(VirtualStage.PubSub, "driver:#{driver_id}", message)
  end

  defp broadcast_track(trip_id, message) do
    Phoenix.PubSub.broadcast(VirtualStage.PubSub, "track:#{trip_id}", message)
  end

  defp enqueue_push(user_id, payload) do
    %{"user_id" => user_id, "payload" => payload}
    |> PushNotifyWorker.new()
    |> Oban.insert()
  end
end
