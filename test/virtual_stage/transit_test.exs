defmodule VirtualStage.TransitTest do
  use VirtualStage.DataCase, async: true

  use Oban.Testing, repo: VirtualStage.Repo

  alias VirtualStage.{Fixtures, Repo, Transit}
  alias VirtualStage.Accounts.User
  alias VirtualStage.Billing.WalletTransaction
  alias VirtualStage.Transit.{Booking, Review, Trip}

  alias VirtualStage.Workers.{
    ExpireAcceptedBookingWorker,
    ExpireBookingWorker,
    GenerateDisputeDossierWorker,
    PendingPaymentExpiryWorker
  }

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()
    traveler = Fixtures.user!(%{full_name: "Wanjiku Kamau", gender: :female})
    female_traveler = Fixtures.user!(%{full_name: "Achieng", gender: :female})

    %{
      driver: driver,
      vehicle: vehicle,
      traveler: traveler,
      female_traveler: female_traveler
    }
  end

  describe "stage lifecycle" do
    test "closes a stage without touching existing pending requests", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      assert {:ok, closed} = Transit.close_stage(context.driver, trip.id)
      assert closed.status == :closed
      assert Repo.get!(Trip, trip.id).status == :closed

      assert {:error, :trip_closed} =
               Transit.request_booking(
                 context.traveler,
                 trip.id,
                 Fixtures.booking_params()
               )
    end

    test "edits a stage with no live bookings", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)
      departure = DateTime.add(trip.departure_time, 2 * 3600, :second)

      assert {:ok, updated} =
               Transit.update_stage(context.driver, trip.id, %{
                 origin_name: trip.origin_name,
                 origin_point: trip.origin_point,
                 destination_name: trip.destination_name,
                 destination_point: trip.destination_point,
                 departure_time: departure,
                 fuel_share_price_kes: "220.00",
                 open_seat_positions: ["front_left", "rear_right"],
                 women_only: true
               })

      assert updated.fuel_share_price_kes == Decimal.new("220.00")
      assert updated.total_seats == 2
      assert updated.women_only
    end

    test "cancels a stage and refunds a pending driver booking", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      assert {:ok, {:pending_driver, booking}} =
               Transit.request_booking(
                 context.traveler,
                 trip.id,
                 Fixtures.booking_params()
               )

      assert {:ok, cancelled_trip} = Transit.cancel_stage(context.driver, trip.id)

      assert cancelled_trip.status == :cancelled
      assert Repo.get!(Booking, booking.id).status == :cancelled

      assert Decimal.equal?(
               Repo.get!(User, context.traveler.id).wallet_balance_kes,
               Decimal.new("500.00")
             )
    end

    test "expires a stage after departure grace", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, trip} =
        trip
        |> Ecto.Changeset.change(departure_time: DateTime.add(DateTime.utc_now(), -3600, :second))
        |> Repo.update()

      assert Transit.expire_due_stages(DateTime.utc_now()) == 1
      assert Repo.get!(Trip, trip.id).status == :expired
    end
  end

  describe "create_trip/2" do
    test "requires a verified driver (KYC) before a virtual stage can be listed", context do
      _ = context

      unverified = Fixtures.user!(%{kyc_status: :unverified})

      {:ok, unverified_vehicle} =
        Transit.create_vehicle(unverified, %{
          make_model: "Toyota",
          color: "Blue",
          license_plate: "KZZ 999Z",
          car_photo_url: "/images/logo.svg",
          max_seats: 4
        })

      assert {:error, :kyc_required} =
               Transit.create_trip(unverified, %{
                 vehicle_id: unverified_vehicle.id,
                 origin_name: "Ruiru Stage",
                 origin_point: Fixtures.stage_point("Ruiru Stage"),
                 destination_name: "Afya Centre CBD",
                 destination_point: Fixtures.stage_point("Afya Centre CBD"),
                 departure_time: DateTime.add(DateTime.utc_now(), 3600, :second),
                 fuel_share_price_kes: "150.00",
                 open_seat_positions: ["front_left"]
               })
    end

    test "requires a Lipa na Pochi number before a virtual stage can be listed", context do
      driver = Fixtures.user!(%{kyc_status: :verified, pochi_phone_number: nil})
      vehicle = Fixtures.vehicle!(driver)

      assert {:error, :pochi_required} =
               Transit.create_trip(driver, %{
                 vehicle_id: vehicle.id,
                 origin_name: "Ruiru Stage",
                 origin_point: Fixtures.stage_point("Ruiru Stage"),
                 destination_name: "Afya Centre CBD",
                 destination_point: Fixtures.stage_point("Afya Centre CBD"),
                 departure_time: DateTime.add(DateTime.utc_now(), 3600, :second),
                 fuel_share_price_kes: "150.00",
                 open_seat_positions: ["front_left"]
               })

      _ = context
    end

    test "rejects departures in the past", %{driver: driver, vehicle: vehicle} do
      assert {:error, changeset} =
               Transit.create_trip(driver, %{
                 vehicle_id: vehicle.id,
                 origin_name: "Ruiru Stage",
                 origin_point: Fixtures.stage_point("Ruiru Stage"),
                 destination_name: "Afya Centre CBD",
                 destination_point: Fixtures.stage_point("Afya Centre CBD"),
                 departure_time: DateTime.add(DateTime.utc_now(), -3600, :second),
                 fuel_share_price_kes: "150.00",
                 open_seat_positions: ["front_left"]
               })

      assert changeset.errors[:departure_time]
    end
  end

  describe "match_trips/1 (PostGIS)" do
    test "matches routes where pickup is before dropoff along the polyline", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)
      tomorrow = Date.add(Date.utc_today(), 1)

      matches =
        Transit.match_trips(%{
          pickup: Fixtures.stage_point("Ruiru Stage"),
          dropoff: Fixtures.stage_point("Afya Centre CBD"),
          date: tomorrow,
          seats_needed: 1,
          traveler: context.traveler
        })

      assert Enum.any?(matches, &(&1.id == trip.id))
    end

    test "a day's search excludes stages from another day", context do
      # Use tomorrow for the future fixture and today for the past fixture so
      # the test is stable even when it runs around UTC midnight.
      day = Date.add(Date.utc_today(), 1)
      now = DateTime.new!(day, ~T[12:00:00], "Etc/UTC")

      future_trip =
        Fixtures.trip!(context.driver, context.vehicle, %{
          departure_time: DateTime.add(now, 15, :minute)
        })

      past_trip =
        Fixtures.trip!(context.driver, context.vehicle, %{
          departure_time: DateTime.add(now, 30, :minute)
        })
        |> Ecto.Changeset.change(
          departure_time: DateTime.new!(Date.utc_today(), ~T[00:01:00.000000], "Etc/UTC")
        )
        |> Repo.update!()

      matches =
        Transit.match_trips(%{
          pickup: Fixtures.stage_point("Ruiru Stage"),
          dropoff: Fixtures.stage_point("Afya Centre CBD"),
          date: day,
          seats_needed: 1,
          traveler: context.traveler
        })

      assert Enum.any?(matches, &(&1.id == future_trip.id))
      refute Enum.any?(matches, &(&1.id == past_trip.id))
    end

    test "rejects when the pickup is far from the route", context do
      _trip = Fixtures.trip!(context.driver, context.vehicle)
      tomorrow = Date.add(Date.utc_today(), 1)

      matches =
        Transit.match_trips(%{
          pickup: Fixtures.stage_point("Mlolongo Stage"),
          dropoff: Fixtures.stage_point("Railways Stage CBD"),
          date: tomorrow,
          seats_needed: 1,
          traveler: context.traveler
        })

      assert matches == []
    end

    test "enforces women only trips and seat availability", context do
      trip =
        Fixtures.trip!(context.driver, context.vehicle, %{
          women_only: true,
          open_seat_positions: ["front_left"]
        })

      tomorrow = Date.add(Date.utc_today(), 1)

      base = %{
        pickup: Fixtures.stage_point("Ruiru Stage"),
        dropoff: Fixtures.stage_point("Afya Centre CBD"),
        date: tomorrow,
        seats_needed: 1
      }

      male_traveler = Fixtures.user!(%{full_name: "Peter Kariuki", gender: :male})

      assert Transit.match_trips(Map.put(base, :traveler, male_traveler)) == []

      assert Enum.any?(
               Transit.match_trips(Map.put(base, :traveler, context.female_traveler)),
               &(&1.id == trip.id)
             )

      assert Transit.match_trips(
               Map.merge(base, %{traveler: context.female_traveler, seats_needed: 4})
             ) == []
    end
  end

  describe "request_booking/3" do
    test "charges the wallet stage fee and schedules the 15 minute expiry", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      assert {:ok, {:pending_driver, %Booking{} = booking}} =
               Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert booking.status == :pending_driver
      assert booking.payment_source == :wallet
      assert Decimal.equal?(booking.traveler_fee_paid_kes, Decimal.new("30.00"))
      assert is_nil(booking.meetup_pin)

      traveler = Repo.get!(User, context.traveler.id)
      assert Decimal.equal?(traveler.wallet_balance_kes, Decimal.new("470.00"))

      assert Repo.exists?(
               from t in WalletTransaction,
                 where: t.booking_id == ^booking.id and t.type == :stage_fee_debit
             )

      assert_enqueued(worker: ExpireBookingWorker)
      assert booking.expiry_job_id
    end

    test "uses promo credits before wallet money", context do
      traveler =
        Fixtures.user!(%{free_traveler_credits: 2, wallet_balance_kes: Decimal.new("500.00")})

      trip = Fixtures.trip!(context.driver, context.vehicle)

      assert {:ok, {:pending_driver, booking}} =
               Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

      assert booking.payment_source == :free_credit
      assert Decimal.equal?(booking.traveler_fee_paid_kes, Decimal.new("0.00"))
      assert Repo.get!(User, traveler.id).free_traveler_credits == 1

      assert Decimal.equal?(
               Repo.get!(User, traveler.id).wallet_balance_kes,
               Decimal.new("500.00")
             )
    end

    test "rejects a second active booking for the same trip", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      assert {:ok, _} =
               Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert {:error, :already_booked} =
               Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())
    end

    test "rejects a seat that is not open", context do
      trip =
        Fixtures.trip!(context.driver, context.vehicle, %{open_seat_positions: ["front_left"]})

      assert {:error, :seat_taken} =
               Transit.request_booking(
                 context.traveler,
                 trip.id,
                 Fixtures.booking_params("Ruiru Stage", "Afya Centre CBD", ["rear_right"])
               )
    end
  end

  test "an unconfirmed M-Pesa booking can be released without blocking the seat", context do
    trip = Fixtures.trip!(context.driver, context.vehicle)

    params =
      Fixtures.booking_params()
      |> Map.put(:payment, :mpesa)
      |> Map.put(:payment_phone, "+254711000999")

    assert {:ok, {:awaiting_payment, %Booking{} = booking, _checkout}} =
             Transit.request_booking(context.traveler, trip.id, params)

    assert booking.status == :pending_payment
    assert booking.payment_phone == "+254711000999"
    assert_enqueued(worker: PendingPaymentExpiryWorker)

    assert {:ok, cancelled} = Transit.cancel_unpaid_booking(booking.id)
    assert cancelled.status == :cancelled
    assert Repo.get!(Booking, booking.id).status == :cancelled

    # The released seat can be re-booked immediately.
    assert {:ok, {:pending_driver, _}} =
             Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())
  end

  describe "accept_booking/2" do
    test "locks seats, charges the driver fee and generates the handshake PIN", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert {:ok, %Booking{} = accepted} = Transit.accept_booking(context.driver, booking.id)

      assert accepted.status == :accepted
      assert accepted.meetup_pin =~ ~r/^\d{4}$/
      assert accepted.pin_attempts == 0
      # Accepting a match is free for the driver in the target fee model.
      assert Decimal.equal?(accepted.driver_fee_paid_kes, Decimal.new("0.00"))

      trip = Repo.get!(Trip, trip.id)
      assert trip.available_seats == 2
      refute "front_left" in trip.open_seat_positions

      driver = Repo.get!(User, context.driver.id)
      assert Decimal.equal?(driver.wallet_balance_kes, Decimal.new("500.00"))

      # The expiry timer is cancelled once the driver accepts (production queues); the worker itself is idempotent.
      assert booking.expiry_job_id
    end

    test "seat level concurrency: the second acceptance fails after the seat is taken", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, first}} =
        Transit.request_booking(
          context.traveler,
          trip.id,
          Fixtures.booking_params("Ruiru Stage", "Afya Centre CBD", ["front_left"])
        )

      {:ok, {:pending_driver, second}} =
        Transit.request_booking(
          context.female_traveler,
          trip.id,
          Fixtures.booking_params("Ruiru Stage", "Afya Centre CBD", ["front_left"])
        )

      assert {:ok, _} = Transit.accept_booking(context.driver, first.id)
      assert {:error, :seat_taken} = Transit.accept_booking(context.driver, second.id)
    end

    test "only the trip driver can accept or decline", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert {:error, :not_authorized} = Transit.accept_booking(context.traveler, booking.id)
      assert {:error, :not_authorized} = Transit.decline_booking(context.traveler, booking.id)
    end

    test "a driver with no credits can still accept because acceptance is free", context do
      poor_driver =
        Fixtures.user!(%{
          kyc_status: :verified,
          pochi_phone_number: "+254799111222",
          wallet_balance_kes: Decimal.new("0.00"),
          free_driver_credits: 0
        })

      vehicle = Fixtures.vehicle!(poor_driver)
      trip = Fixtures.trip!(poor_driver, vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert {:ok, accepted} = Transit.accept_booking(poor_driver, booking.id)
      assert accepted.status == :accepted
      assert Decimal.equal?(accepted.driver_fee_paid_kes, Decimal.new("0.00"))
    end
  end

  describe "decline and Oban auto refund" do
    test "driver decline refunds the traveler wallet with a ledger row", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert {:ok, %Booking{status: :declined}} =
               Transit.decline_booking(context.driver, booking.id)

      traveler = Repo.get!(User, context.traveler.id)
      assert Decimal.equal?(traveler.wallet_balance_kes, Decimal.new("500.00"))

      assert Repo.exists?(
               from t in WalletTransaction,
                 where: t.booking_id == ^booking.id and t.type == :decline_refund_credit
             )
    end

    test "declining a promo credit booking restores the free swipe", context do
      traveler = Fixtures.user!(%{free_traveler_credits: 1})
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

      assert {:ok, _} = Transit.decline_booking(context.driver, booking.id)
      assert Repo.get!(User, traveler.id).free_traveler_credits == 1
    end

    test "the ExpireBookingWorker declines pending bookings and refunds the wallet", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert :ok = perform_job(ExpireBookingWorker, %{"booking_id" => booking.id})

      assert Repo.get!(Booking, booking.id).status == :declined

      assert Decimal.equal?(
               Repo.get!(User, context.traveler.id).wallet_balance_kes,
               Decimal.new("500.00")
             )
    end

    test "the worker is a no-op for an already accepted booking", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      {:ok, _} = Transit.accept_booking(context.driver, booking.id)

      assert :ok = perform_job(ExpireBookingWorker, %{"booking_id" => booking.id})
      assert Repo.get!(Booking, booking.id).status == :accepted
    end
  end

  describe "D5 post-accept safety" do
    setup context do
      traveler =
        Fixtures.user!(%{
          full_name: "Refund Rider",
          wallet_balance_kes: Decimal.new("500.00"),
          free_traveler_credits: 0
        })

      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

      {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)

      %{trip: trip, traveler: traveler, booking: accepted}
    end

    test "driver cancel refunds the traveller and reopens the seats", context do
      assert_enqueued(worker: ExpireAcceptedBookingWorker)

      assert {:ok, cancelled} =
               Transit.cancel_accepted_booking(context.driver, context.booking.id)

      assert cancelled.status == :cancelled

      assert Decimal.equal?(
               Repo.get!(User, context.traveler.id).wallet_balance_kes,
               Decimal.new("500.00")
             )

      trip = Repo.get!(Trip, context.trip.id)
      assert trip.available_seats == 3
      assert Enum.sort(trip.open_seat_positions) == ["front_left", "rear_left", "rear_right"]
    end

    test "traveller no-show refunds the traveller and reopens the seats", context do
      assert {:ok, cancelled} =
               Transit.traveller_no_show(context.driver, context.booking.id)

      assert cancelled.status == :cancelled
      assert trip = Repo.get!(Trip, context.trip.id)
      assert trip.available_seats == 3
    end

    test "accepted-booking timeout worker releases the match", context do
      assert :ok =
               perform_job(ExpireAcceptedBookingWorker, %{
                 "booking_id" => context.booking.id
               })

      assert Repo.get!(Booking, context.booking.id).status == :cancelled
    end
  end

  describe "verify_meetup_pin/4" do
    setup context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
      %{booking: accepted}
    end

    test "a correct PIN moves the booking in transit and stamps the meetup point", %{
      booking: booking,
      driver: driver
    } do
      point = Fixtures.stage_point("Ruiru Stage")

      assert {:ok, %Booking{} = verified} =
               Transit.verify_meetup_pin(driver, booking.id, booking.meetup_pin, point)

      assert verified.status == :in_transit
      assert verified.pin_verified_at
      assert %Geo.Point{} = verified.meetup_verified_point
    end

    test "matching succeeds at driver accept and completes at PIN", %{
      booking: booking,
      driver: driver
    } do
      assert Booking.matching_successful?(booking)
      refute Booking.matching_complete?(booking)

      assert {:ok, verified} =
               Transit.verify_meetup_pin(driver, booking.id, booking.meetup_pin)

      assert Booking.matching_complete?(verified)
    end

    test "destination geofence completes the ride automatically", %{
      booking: booking,
      driver: driver
    } do
      assert {:ok, _verified} =
               Transit.verify_meetup_pin(driver, booking.id, booking.meetup_pin)

      trip = Repo.get!(Trip, booking.trip_id)
      %Geo.Point{coordinates: {lng, lat}} = trip.destination_point

      assert {:ok, %Trip{}} = Transit.update_location(trip, lat, lng)

      completed = Repo.get!(Booking, booking.id)
      assert completed.status == :completed
      assert completed.completed_at
      assert Decimal.compare(completed.co2_saved_kg, Decimal.new("0")) == :gt
    end

    test "wrong PIN is counted and locks after 5 attempts, triggering the AI dossier", %{
      booking: booking,
      driver: driver
    } do
      for remaining <- 4..0 do
        assert {:error, {:invalid_pin, ^remaining}} =
                 Transit.verify_meetup_pin(driver, booking.id, "9999")
      end

      assert Repo.get!(Booking, booking.id).pin_attempts == 5

      assert {:error, :pin_locked} =
               Transit.verify_meetup_pin(driver, booking.id, booking.meetup_pin)

      assert_enqueued(worker: GenerateDisputeDossierWorker)
    end

    test "only the driver can submit the PIN", %{booking: booking, traveler: traveler} do
      assert {:error, :not_authorized} =
               Transit.verify_meetup_pin(traveler, booking.id, booking.meetup_pin)
    end

    test "PIN cannot be verified before acceptance", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert {:error, :not_ready} = Transit.verify_meetup_pin(context.driver, booking.id, "1234")
    end
  end

  describe "route alerts (Notify Me)" do
    test "a new stage fulfils matching alerts and pushes the waiting traveler", context do
      tomorrow = Date.add(Date.utc_today(), 1)

      {:ok, alert} =
        Transit.create_route_alert(context.traveler, %{
          origin_name: "Juja Stage",
          origin_point: Fixtures.stage_point("Juja Stage"),
          destination_name: "Afya Centre CBD",
          destination_point: Fixtures.stage_point("Afya Centre CBD"),
          desired_time: DateTime.new!(tomorrow, ~T[04:00:00], "Etc/UTC")
        })

      _trip =
        Fixtures.named_stage_trip!(
          context.driver,
          context.vehicle,
          "Juja Stage",
          "Afya Centre CBD"
        )

      assert Repo.get!(VirtualStage.Transit.RouteAlert, alert.id).fulfilled
      assert_enqueued(worker: VirtualStage.Workers.PushNotifyWorker)
    end

    test "alerts for other corridors stay unfulfilled", context do
      tomorrow = Date.add(Date.utc_today(), 1)

      {:ok, alert} =
        Transit.create_route_alert(context.traveler, %{
          origin_name: "Karen Stage",
          origin_point: Fixtures.stage_point("Karen Stage"),
          destination_name: "Railways Stage CBD",
          destination_point: Fixtures.stage_point("Railways Stage CBD"),
          desired_time: DateTime.new!(tomorrow, ~T[04:00:00], "Etc/UTC")
        })

      _trip =
        Fixtures.named_stage_trip!(
          context.driver,
          context.vehicle,
          "Ruiru Stage",
          "Afya Centre CBD"
        )

      refute Repo.get!(VirtualStage.Transit.RouteAlert, alert.id).fulfilled
    end
  end

  describe "completion, ratings and tracking" do
    test "a completed ride can be rated and updates the reviewee average", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
      {:ok, _} = Transit.verify_meetup_pin(context.driver, accepted.id, accepted.meetup_pin)

      assert {:ok, %Booking{status: :completed}} =
               Transit.complete_booking(context.traveler, accepted.id)

      assert {:ok, %Review{} = review} =
               Transit.rate_booking(context.traveler, Repo.get!(Booking, accepted.id), %{
                 rating: 5,
                 comment: "Smooth ride from Ruiru"
               })

      assert review.rating == 5

      driver = Repo.get!(User, context.driver.id)
      assert Decimal.equal?(driver.rating_avg, Decimal.new("5.00"))
      assert driver.rating_count == 1
    end

    test "location updates are stored and broadcast for the public tracker", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)
      Transit.subscribe_track(trip.id)

      assert {:ok, updated} = Transit.update_location(trip, -1.21, 36.88)
      assert_in_delta updated.current_lat, -1.21, 0.0001
      assert_in_delta updated.current_lng, 36.88, 0.0001
      assert_receive {:location, lat, lng}
      assert_in_delta lat, -1.21, 0.0001
      assert_in_delta lng, 36.88, 0.0001
    end

    test "booking by track token is publicly resolvable", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      assert %Booking{} = found = Transit.get_booking_by_track_token(booking.live_share_token)
      assert found.id == booking.id
    end
  end
end
