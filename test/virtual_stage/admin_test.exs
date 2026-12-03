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
      assert integration.mode in [:live, :simulated, :missing]
      assert Enum.all?(integration.env_status, fn {name, set?} ->
               is_binary(name) and is_boolean(set?)
             end)

      # Only the env-var names are exposed, never their values.
      refute inspect(integration) =~ "api_key:"
    end
  end
end
