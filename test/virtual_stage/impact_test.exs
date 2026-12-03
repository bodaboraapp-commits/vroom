defmodule VirtualStage.ImpactTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.{Fixtures, Impact, Repo, Transit}
  alias VirtualStage.Accounts.User
  alias VirtualStage.Transit.{Booking, Trip}

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    traveler = Fixtures.user!(%{full_name: "Wanjiku Kamau"})
    %{driver: driver, vehicle: vehicle, traveler: traveler}
  end

  describe "co2_saved_kg/3" do
    test "distance × seats × factor, rounded to 2 dp" do
      assert Impact.co2_saved_kg(10.5, 2, Decimal.new("0.1800")) == Decimal.new("3.78")
      assert Impact.co2_saved_kg(6.0, 1, Decimal.new("0.1800")) == Decimal.new("1.08")
      assert Impact.co2_saved_kg(1.0, 1, Decimal.new("0.1800")) == Decimal.new("0.18")
    end

    test "respects an admin-edited factor" do
      assert Impact.co2_saved_kg(10.0, 1, Decimal.new("0.2500")) == Decimal.new("2.50")
    end
  end

  describe "humanize_impact/1" do
    test "converts cumulative kg into Kenyan milestones and the next tree target" do
      impact =
        Impact.humanize_impact(%{
          total_co2_saved_kg: Decimal.new("45.00"),
          total_shared_rides: 7
        })

      assert Decimal.equal?(impact.co2_saved_kg, Decimal.new("45.00"))
      assert impact.trees_equivalent == 2
      assert impact.fuel_liters_saved == 19.5
      assert impact.cars_off_road == 7
      assert impact.tree_progress_percent == 25
      assert impact.kg_to_next_tree == 15.0
      assert impact.next_tree_kg == 60.0
    end

    test "zero state is safe" do
      impact = Impact.humanize_impact(%{total_co2_saved_kg: nil, total_shared_rides: nil})

      assert impact.trees_equivalent == 0
      assert impact.fuel_liters_saved == 0.0
      assert impact.tree_progress_percent == 0
    end
  end

  describe "segment_distance_km/1" do
    test "uses PostGIS distance for a real pickup → dropoff segment", %{
      driver: driver,
      vehicle: vehicle,
      traveler: traveler
    } do
      trip = Fixtures.trip!(driver, vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

      distance = Impact.segment_distance_km(booking)
      assert distance >= 1.0
      assert distance < 60.0
    end

    test "clamps identical points to the 1 km floor", %{
      driver: driver,
      vehicle: vehicle,
      traveler: traveler
    } do
      trip = Fixtures.trip!(driver, vehicle)
      point = Fixtures.stage_point("Ruiru Stage")

      {:ok, booking} =
        %Booking{}
        |> Booking.changeset(%{
          trip_id: trip.id,
          traveler_id: traveler.id,
          seats_booked: 1,
          selected_seats: ["front_left"],
          pickup_point: point,
          dropoff_point: point,
          traveler_fee_paid_kes: Decimal.new("30.00"),
          status: :accepted
        })
        |> Repo.insert()

      assert Impact.segment_distance_km(booking) == 1.0
    end
  end

  describe "Transit.complete_booking/2 impact credit" do
    test "writes the receipt and atomically credits both travelers and drivers", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
      {:ok, _} = Transit.verify_meetup_pin(context.driver, accepted.id, accepted.meetup_pin)

      assert {:ok, %Booking{status: :completed} = completed} =
               Transit.complete_booking(context.traveler, accepted.id)

      factor = VirtualStage.Billing.get_settings().co2_factor_kg_per_km

      assert Decimal.compare(completed.segment_distance_km, Decimal.new("0")) == :gt

      assert Decimal.equal?(
               completed.co2_saved_kg,
               Impact.co2_saved_kg(completed.segment_distance_km, accepted.seats_booked, factor)
             )

      traveler = Repo.get!(User, context.traveler.id)
      driver = Repo.get!(User, context.driver.id)

      assert Decimal.equal?(traveler.total_co2_saved_kg, completed.co2_saved_kg)
      assert Decimal.equal?(driver.total_co2_saved_kg, completed.co2_saved_kg)
      assert traveler.total_shared_rides == 1
      assert driver.total_shared_rides == 1

      # Idempotent: a second completion is rejected and never double credits.
      assert {:error, :invalid_status} = Transit.complete_booking(context.traveler, accepted.id)

      assert Decimal.equal?(
               Repo.get!(User, context.traveler.id).total_co2_saved_kg,
               completed.co2_saved_kg
             )

      assert Repo.get!(User, context.driver.id).total_shared_rides == 1
    end

    test "non participants cannot complete or credit a ride", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)
      stranger = Fixtures.user!(%{full_name: "Stranger"})

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
      {:ok, _} = Transit.verify_meetup_pin(context.driver, accepted.id, accepted.meetup_pin)

      assert {:error, :not_authorized} = Transit.complete_booking(stranger, accepted.id)
      assert Decimal.equal?(Repo.get!(User, stranger.id).total_co2_saved_kg, Decimal.new("0.00"))
    end

    test "credits the driver's trip side exactly once even when the driver completes", context do
      trip = Fixtures.trip!(context.driver, context.vehicle)

      {:ok, {:pending_driver, booking}} =
        Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

      {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
      {:ok, _} = Transit.verify_meetup_pin(context.driver, accepted.id, accepted.meetup_pin)

      assert {:ok, completed} = Transit.complete_booking(context.driver, accepted.id)

      driver = Repo.get!(User, context.driver.id)
      traveler = Repo.get!(User, context.traveler.id)

      assert Decimal.equal?(driver.total_co2_saved_kg, completed.co2_saved_kg)
      assert Decimal.equal?(traveler.total_co2_saved_kg, completed.co2_saved_kg)
      assert Repo.get!(Trip, trip.id).status == :completed
    end
  end

  test "booking lifecycle timestamps are recorded for accepted and completed rides", context do
    trip = Fixtures.trip!(context.driver, context.vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

    {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
    assert %DateTime{} = accepted.accepted_at
    assert is_nil(accepted.completed_at)

    {:ok, _} = Transit.verify_meetup_pin(context.driver, accepted.id, accepted.meetup_pin)
    {:ok, completed} = Transit.complete_booking(context.traveler, accepted.id)

    assert %DateTime{} = completed.completed_at
    assert DateTime.compare(completed.completed_at, completed.accepted_at) != :lt
  end

end
