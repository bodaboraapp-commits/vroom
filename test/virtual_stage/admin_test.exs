defmodule VirtualStage.AdminTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.{Admin, Fixtures, Transit}

  setup do
    Fixtures.settings!()
    :ok
  end

  test "drivers_with_vehicles pairs each driver with their vehicle in one batch" do
    %{driver: driver, vehicle: vehicle} =
      Fixtures.driver!(%{full_name: "Brian Mwangi", phone_number: "+254711000111"})

    pairs = Admin.drivers_with_vehicles(20)
    {found_driver, found_vehicle} = Enum.find(pairs, fn {d, _v} -> d.id == driver.id end)

    assert found_driver.full_name == "Brian Mwangi"
    assert found_vehicle.id == vehicle.id
    assert found_vehicle.make_model == vehicle.make_model
  end

  test "riders only include non-admin accounts" do
    rider = Fixtures.user!(%{full_name: "Wanjiku Kamau"})
    admin = Fixtures.user!(%{full_name: "Platform Admin", role: :admin})

    rider_ids = Admin.riders(20) |> Enum.map(& &1.id)

    assert rider.id in rider_ids
    refute admin.id in rider_ids
  end

  test "recent activity comes back preloaded for the dashboard" do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()
    trip = Fixtures.trip!(driver, vehicle)
    traveler = Fixtures.user!(%{full_name: "Wanjiku Kamau"})

    assert {:ok, {:pending_driver, _booking}} =
             Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    [booking | _] = Admin.recent_bookings(5)
    assert booking.traveler.full_name == "Wanjiku Kamau"
    assert booking.trip.origin_name == "Ruiru Stage"

    [stage | _] = Admin.recent_trips(5)
    assert stage.driver.id == driver.id
  end

  test "integration_status exposes providers and env names but never secret values" do
    integrations = Admin.integration_status()

    assert length(integrations) == 6
    assert Enum.any?(integrations, &(&1.key == :sms))
    assert Enum.any?(integrations, &(&1.key == :payments))
    assert Enum.any?(integrations, &(&1.key == :kyc))
    assert Enum.any?(integrations, &(&1.key == :push))
    assert Enum.any?(integrations, &(&1.key == :routing))
    assert Enum.any?(integrations, &(&1.key == :ai))

    for integration <- integrations do
      assert is_binary(integration.name)
      assert integration.mode in [:live, :sandbox, :missing]

      assert Enum.all?(integration.env_status, fn {name, set?} ->
               is_binary(name) and is_boolean(set?)
             end)

      # Only the env-var names are exposed, never their values.
      refute inspect(integration) =~ "api_key:"
    end
  end

  test "stages/2 and stage_stats/0 expose the admin supply snapshot" do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()
    open_trip = Fixtures.trip!(driver, vehicle)

    completed_trip = Fixtures.trip!(driver, vehicle)

    completed_trip
    |> Ecto.Changeset.change(%{status: :completed})
    |> VirtualStage.Repo.update!()

    open_ids = Admin.stages(20, :open) |> Enum.map(& &1.id)
    completed_ids = Admin.stages(20, :completed) |> Enum.map(& &1.id)

    assert open_trip.id in open_ids
    refute completed_trip.id in open_ids
    assert completed_trip.id in completed_ids

    stats = Admin.stage_stats()
    assert stats.total >= 2
    assert stats.open >= 1
    assert stats.completed >= 1
  end

  test "climate_stats aggregates lifetime CO2 and the greenest corridors" do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()
    traveler = Fixtures.user!(%{full_name: "Green Rider"})

    trip = Fixtures.trip!(driver, vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    {:ok, accepted} = Transit.accept_booking(driver, booking.id)
    {:ok, _} = Transit.verify_meetup_pin(driver, accepted.id, accepted.meetup_pin)
    {:ok, completed} = Transit.complete_booking(traveler, accepted.id)

    climate = Admin.climate_stats()

    # Platform carbon comes from the per-ride receipts (one row per completed
    # ride); user totals credit both participants, so they must not be summed.
    assert Decimal.equal?(climate.co2_kg, completed.co2_saved_kg)
    assert climate.solo_cars_removed == 1
    assert climate.litres_saved > 0

    assert Decimal.equal?(
             climate.trees_equivalent,
             Decimal.div(completed.co2_saved_kg, Decimal.new("20"))
           )

    assert climate.trees_equivalent_label =~ ~r/^\d+\.\d{4}$/
    assert [corridor | _] = climate.top_corridors
    assert corridor.name =~ "Ruiru Stage"
    assert corridor.rides == 1
    assert Decimal.equal?(corridor.co2_kg, completed.co2_saved_kg)
  end

  test "ESG rows and CSV group verified domains into aggregate counters" do
    Fixtures.user!(%{
      full_name: "Alice Safaricom",
      verified_org_domain: "safaricom.co.ke",
      total_co2_saved_kg: Decimal.new("30.00"),
      total_shared_rides: 3
    })

    Fixtures.user!(%{
      full_name: "Brian Campus",
      verified_org_domain: "safaricom.co.ke",
      total_co2_saved_kg: Decimal.new("10.00"),
      total_shared_rides: 1
    })

    Fixtures.user!(%{
      full_name: "No Org",
      total_co2_saved_kg: Decimal.new("99.00"),
      total_shared_rides: 9
    })

    rows = Admin.esg_rows()

    assert [row] = rows
    assert row.org_domain == "safaricom.co.ke"
    assert row.verified_users == 2
    assert row.shared_rides == 4
    assert Decimal.equal?(row.co2_saved_kg, Decimal.new("40.00"))
    assert row.trees_equivalent == 2

    csv = Admin.esg_csv()
    assert csv =~ "org_domain,verified_users,shared_rides,co2_saved_kg,trees_equivalent"
    assert csv =~ "safaricom.co.ke,2,4,40.00,2"
    refute csv =~ "No Org"
  end
end
