defmodule VirtualStage.Fixtures do
  @moduledoc """
  Test fixtures for the Vroom domain. Everything is inserted through the
  real schemas/context functions so tests exercise validations and defaults.
  """

  alias VirtualStage.{Billing, Repo, RouteCatalog, Transit}
  alias VirtualStage.Accounts.User

  def settings!(attrs \\ %{}) do
    settings = Billing.get_settings()

    {:ok, settings} =
      Billing.update_settings(
        settings,
        Map.merge(
          %{
            driver_stage_fee_kes: "50.00",
            traveler_stage_fee_kes: "30.00",
            launch_offer_active: true,
            launch_free_traveler_swipes: 3,
            launch_free_driver_matches: 3,
            ai_features_enabled: true
          },
          attrs
        )
      )

    settings
  end

  def user!(attrs \\ %{}) do
    attrs =
      Map.merge(
        %{
          full_name: "Test Commuter",
          phone_number: unique_phone(),
          gender: :male,
          kyc_status: :verified,
          wallet_balance_kes: Decimal.new("500.00"),
          free_traveler_credits: 0,
          free_driver_credits: 0
        },
        attrs
      )

    phone = attrs.phone_number

    User.registration_changeset(phone, %{full_name: attrs.full_name})
    |> Ecto.Changeset.change(Map.drop(attrs, [:phone_number, :full_name]))
    |> Repo.insert!()
  end

  def driver!(attrs \\ %{}) do
    attrs =
      Map.merge(
        %{
          full_name: "Test Driver",
          kyc_status: :verified,
          pochi_phone_number: unique_phone(),
          vibe_tags: ["Chatty"]
        },
        attrs
      )

    driver = user!(attrs)
    vehicle = vehicle!(driver)
    %{driver: driver, vehicle: vehicle}
  end

  def vehicle!(driver, attrs \\ %{}) do
    attrs =
      Map.merge(
        %{
          make_model: "Toyota Axio",
          color: "Silver",
          license_plate: unique_plate(),
          car_photo_url: "/images/logo.svg",
          max_seats: 4
        },
        attrs
      )

    {:ok, vehicle} = Transit.create_vehicle(driver, attrs)
    vehicle
  end

  def trip!(driver, vehicle, attrs \\ %{}) do
    tomorrow = Date.add(Date.utc_today(), 1)
    origin = Map.get(attrs, :origin_name, "Ruiru Stage")
    destination = Map.get(attrs, :destination_name, "Afya Centre CBD")

    attrs =
      Map.merge(
        %{
          vehicle_id: vehicle.id,
          origin_name: origin,
          origin_point: stage_point(origin),
          destination_name: destination,
          destination_point: stage_point(destination),
          departure_time: DateTime.new!(tomorrow, ~T[04:30:00], "Etc/UTC"),
          fuel_share_price_kes: "150.00",
          open_seat_positions: ["front_left", "rear_right", "rear_left"],
          women_only: false
        },
        attrs
      )

    {:ok, trip} = Transit.create_trip(driver, attrs)

    # Tests exercise the matchable stage lifecycle; production starts a newly
    # created stage as `pending_activation` until its virtual-stage fee is paid.
    active =
      trip
      |> Ecto.Changeset.change(status: :open, stage_fee_paid_kes: Decimal.new("0.00"))
      |> Repo.update!()

    _ = Transit.notify_matching_route_alerts(active)
    active
  end

  def named_stage_trip!(driver, vehicle, origin, destination, attrs \\ %{}) do
    trip!(
      driver,
      vehicle,
      Map.merge(%{origin_name: origin, destination_name: destination}, attrs)
    )
  end

  def stage_point(name) do
    name
    |> RouteCatalog.find_stage()
    |> RouteCatalog.to_point()
  end

  def booking_params(
        origin \\ "Ruiru Stage",
        destination \\ "Afya Centre CBD",
        seats \\ ["front_left"]
      ) do
    %{
      selected_seats: seats,
      pickup_point: stage_point(origin),
      dropoff_point: stage_point(destination)
    }
  end

  defp unique_phone do
    unique = System.unique_integer([:positive])
    suffix = unique |> rem(89_999_999) |> Kernel.+(10_000_000)
    "+2547" <> String.pad_leading(Integer.to_string(suffix), 8, "0")
  end

  defp unique_plate do
    unique = System.unique_integer([:positive])
    letter = <<?A + rem(unique, 26)>>
    number = rem(unique, 899) + 100
    "KD" <> letter <> " " <> Integer.to_string(number) <> "Z"
  end
end
