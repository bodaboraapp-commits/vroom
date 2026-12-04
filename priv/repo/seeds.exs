# Virtual Stage seed data.
#
# Creates an admin, four verified drivers with vehicles, two travelers, a set of
# corridor trips for tomorrow and a live accepted booking so every screen has
# realistic data immediately after `mix ecto.setup`.
#
# Safe to run repeatedly: users are matched by phone number and trips are only
# seeded when the trips table is empty.

alias VirtualStage.{Billing, Repo, RouteCatalog, Transit}
alias VirtualStage.Accounts.User
alias VirtualStage.Transit.{Booking, RouteAlert, Trip, Vehicle}

now = DateTime.utc_now()
today = DateTime.to_date(now)

defmodule Seeds do
  def upsert_user!(attrs) do
    case Repo.get_by(User, phone_number: attrs.phone_number) do
      %User{} = user ->
        user
        |> Ecto.Changeset.change(Map.drop(attrs, [:phone_number]))
        |> Repo.update!()

      nil ->
        User.registration_changeset(attrs.phone_number, %{full_name: attrs.full_name})
        |> Ecto.Changeset.change(Map.drop(attrs, [:phone_number, :full_name]))
        |> Repo.insert!()
    end
  end

  def upsert_vehicle!(%User{} = driver, attrs) do
    case Repo.get_by(Vehicle, driver_id: driver.id) do
      %Vehicle{} = vehicle ->
        vehicle |> Ecto.Changeset.change(attrs) |> Repo.update!()

      nil ->
        %Vehicle{}
        |> Vehicle.changeset(Map.put(attrs, :driver_id, driver.id))
        |> Repo.insert!()
    end
  end

  def at_utc(date, hour, minute) do
    DateTime.new!(date, Time.new!(hour, minute, 0), "Etc/UTC")
  end

  def upsert_trip!(%User{} = driver, %Vehicle{} = vehicle, attrs) do
    attrs = Map.put(attrs, :vehicle_id, vehicle.id)

    case Repo.get_by(Trip,
           driver_id: driver.id,
           origin_name: attrs.origin_name,
           departure_time: attrs.departure_time
         ) do
      %Trip{} = trip ->
        trip

      nil ->
        {:ok, trip} = Transit.create_trip(driver, attrs)
        trip
    end
  end
end

# Platform settings (the migration already inserts the singleton row).
settings = Billing.get_settings()

{:ok, _settings} =
  Billing.update_settings(settings, %{
    driver_stage_fee_kes: "50.00",
    traveler_stage_fee_kes: "30.00",
    launch_offer_active: true,
    launch_free_traveler_swipes: 3,
    launch_free_driver_matches: 3,
    ai_features_enabled: true
  })

_admin =
  Seeds.upsert_user!(%{
    full_name: "Virtual Stage Admin",
    phone_number: "+254700000001",
    role: :admin,
    gender: :male,
    kyc_status: :verified,
    vibe_tags: [],
    wallet_balance_kes: Decimal.new("0.00")
  })

brian =
  Seeds.upsert_user!(%{
    full_name: "Brian Mwangi",
    phone_number: "+254711000111",
    pochi_phone_number: "+254711000111",
    gender: :male,
    avatar_url: "/images/logo.svg",
    vibe_tags: ["Chatty", "Music On", "AC On"],
    kyc_status: :verified,
    kyc_provider_ref: "SIM-KYC-BRIAN",
    wallet_balance_kes: Decimal.new("2500.00"),
    rating_avg: Decimal.new("4.80"),
    rating_count: 42,
    ai_review_summary: "Chatty Thika Road regular, praised for punctuality and a clean car."
  })

achieng =
  Seeds.upsert_user!(%{
    full_name: "Achieng Otieno",
    phone_number: "+254711000222",
    pochi_phone_number: "+254711000222",
    gender: :female,
    avatar_url: "/images/logo.svg",
    vibe_tags: ["Quiet Ride", "No Smoking", "AC On"],
    kyc_status: :verified,
    kyc_provider_ref: "SIM-KYC-ACHIENG",
    wallet_balance_kes: Decimal.new("1800.00"),
    rating_avg: Decimal.new("4.90"),
    rating_count: 27,
    ai_review_summary: "Calm, quiet commuter who keeps AC on and asks before playing music."
  })

wanjiku =
  Seeds.upsert_user!(%{
    full_name: "Wanjiku Kamau",
    phone_number: "+254722000222",
    gender: :female,
    avatar_url: "/images/logo.svg",
    vibe_tags: ["Quiet Ride", "No Smoking"],
    kyc_status: :verified,
    kyc_provider_ref: "SIM-KYC-WANJIKU",
    wallet_balance_kes: Decimal.new("1200.00"),
    free_traveler_credits: 3,
    rating_avg: Decimal.new("4.90"),
    rating_count: 12
  })

peter =
  Seeds.upsert_user!(%{
    full_name: "Peter Kariuki",
    phone_number: "+254733000333",
    gender: :male,
    avatar_url: "/images/logo.svg",
    vibe_tags: ["Music On", "Chatty"],
    kyc_status: :unverified,
    wallet_balance_kes: Decimal.new("400.00"),
    free_traveler_credits: 1
  })

brian_vehicle =
  Seeds.upsert_vehicle!(brian, %{
    make_model: "Toyota Axio",
    color: "Silver",
    license_plate: "KDA 123X",
    car_photo_url: "/images/logo.svg",
    ai_verified_plate: true,
    max_seats: 4
  })

achieng_vehicle =
  Seeds.upsert_vehicle!(achieng, %{
    make_model: "Nissan Note",
    color: "White",
    license_plate: "KCB 456Y",
    car_photo_url: "/images/logo.svg",
    ai_verified_plate: true,
    max_seats: 4
  })

if Repo.aggregate(Trip, :count) == 0 do
  tomorrow = Date.add(today, 1)
  day_after = Date.add(today, 2)

  {:ok, ruiru_trip} =
    Transit.create_trip(brian, %{
      vehicle_id: brian_vehicle.id,
      origin_name: "Ruiru Stage",
      origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Ruiru Stage")),
      destination_name: "Afya Centre CBD",
      destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
      departure_time: Seeds.at_utc(tomorrow, 4, 30),
      fuel_share_price_kes: "150.00",
      open_seat_positions: ["front_left", "rear_right", "rear_left"],
      women_only: false
    })

  {:ok, ruaka_trip} =
    Transit.create_trip(achieng, %{
      vehicle_id: achieng_vehicle.id,
      origin_name: "Ruaka Stage",
      origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Ruaka Stage")),
      destination_name: "Westlands Stage",
      destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Westlands Stage")),
      departure_time: Seeds.at_utc(tomorrow, 4, 0),
      fuel_share_price_kes: "100.00",
      open_seat_positions: ["front_left", "rear_right", "rear_middle"],
      women_only: true
    })

  {:ok, _karen_trip} =
    Transit.create_trip(brian, %{
      vehicle_id: brian_vehicle.id,
      origin_name: "Karen Stage",
      origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Karen Stage")),
      destination_name: "Railways Stage CBD",
      destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Railways Stage CBD")),
      departure_time: Seeds.at_utc(tomorrow, 5, 0),
      fuel_share_price_kes: "200.00",
      open_seat_positions: ["front_left", "rear_right"],
      women_only: false
    })

  {:ok, _kikuyu_trip} =
    Transit.create_trip(achieng, %{
      vehicle_id: achieng_vehicle.id,
      origin_name: "Kikuyu Stage",
      origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Kikuyu Stage")),
      destination_name: "Afya Centre CBD",
      destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
      departure_time: Seeds.at_utc(day_after, 3, 30),
      fuel_share_price_kes: "180.00",
      open_seat_positions: ["front_left", "rear_right", "rear_middle", "rear_left"],
      women_only: false
    })

  # A pending driver request on the Ruiru trip (demonstrates the driver
  # dashboard accept/decline flow and the 15 minute Oban expiry timer).
  {:ok, {:pending_driver, _booking}} =
    Transit.request_booking(wanjiku, ruiru_trip.id, %{
      selected_seats: ["front_left"],
      pickup_point: RouteCatalog.to_point(RouteCatalog.find_stage("Ruiru Stage")),
      dropoff_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
      payment: :wallet
    })

  # An accepted women-only ride with a handshake PIN ready for the ride screen.
  {:ok, {:pending_driver, accepted_booking}} =
    Transit.request_booking(wanjiku, ruaka_trip.id, %{
      selected_seats: ["rear_right"],
      pickup_point: RouteCatalog.to_point(RouteCatalog.find_stage("Ruaka Stage")),
      dropoff_point: RouteCatalog.to_point(RouteCatalog.find_stage("Westlands Stage")),
      payment: :free_credit
    })

  _ = Transit.accept_booking(achieng, accepted_booking.id)

  # Outstanding demand for the admin AI supply-gap digest.
  {:ok, _} =
    Transit.create_route_alert(peter, %{
      origin_name: "Juja Stage",
      origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Juja Stage")),
      destination_name: "Afya Centre CBD",
      destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
      desired_time: Seeds.at_utc(tomorrow, 4, 0)
    })

  {:ok, _} =
    Transit.create_route_alert(wanjiku, %{
      origin_name: "Mlolongo Stage",
      origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Mlolongo Stage")),
      destination_name: "Railways Stage CBD",
      destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Railways Stage CBD")),
      desired_time: Seeds.at_utc(tomorrow, 4, 0)
    })

  IO.puts(
    "Seeded #{Repo.aggregate(Trip, :count)} trips, " <>
      "#{Repo.aggregate(Booking, :count)} bookings, " <>
      "#{Repo.aggregate(RouteAlert, :count)} route alerts"
  )
end

# ---------------------------------------------------------------------------
# Additional drivers for the full four-driver journey test.
# Existing databases (already seeded with the original two drivers) still get
# these rows because each driver/vehicle/trip is upserted idempotently.
# ---------------------------------------------------------------------------

tomorrow = Date.add(today, 1)
day_after = Date.add(today, 2)

kevin =
  Seeds.upsert_user!(%{
    full_name: "Kevin Omondi",
    phone_number: "+254711000333",
    pochi_phone_number: "+254711000333",
    gender: :male,
    avatar_url: "/images/logo.svg",
    vibe_tags: ["Music On", "Chatty", "AC On"],
    kyc_status: :verified,
    kyc_provider_ref: "SIM-KYC-KEVIN",
    wallet_balance_kes: Decimal.new("1600.00"),
    rating_avg: Decimal.new("4.75"),
    rating_count: 19,
    ai_review_summary: "Juja Road regular, friendly and punctual with a clean Probox."
  })

fatuma =
  Seeds.upsert_user!(%{
    full_name: "Fatuma Hassan",
    phone_number: "+254711000444",
    pochi_phone_number: "+254711000444",
    gender: :female,
    avatar_url: "/images/logo.svg",
    vibe_tags: ["Quiet Ride", "No Smoking", "AC On"],
    kyc_status: :verified,
    kyc_provider_ref: "SIM-KYC-FATUMA",
    wallet_balance_kes: Decimal.new("1400.00"),
    rating_avg: Decimal.new("4.90"),
    rating_count: 31,
    ai_review_summary: "Mombasa Road quiet rider, praised for safe driving and punctuality."
  })

kevin_vehicle =
  Seeds.upsert_vehicle!(kevin, %{
    make_model: "Toyota Probox",
    color: "White",
    license_plate: "KDD 789Z",
    car_photo_url: "/images/logo.svg",
    ai_verified_plate: true,
    max_seats: 4
  })

fatuma_vehicle =
  Seeds.upsert_vehicle!(fatuma, %{
    make_model: "Suzuki Alto",
    color: "Blue",
    license_plate: "KCZ 321A",
    car_photo_url: "/images/logo.svg",
    ai_verified_plate: true,
    max_seats: 4
  })

_kevin_trip =
  Seeds.upsert_trip!(kevin, kevin_vehicle, %{
    origin_name: "Juja Stage",
    origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Juja Stage")),
    destination_name: "Afya Centre CBD",
    destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
    departure_time: Seeds.at_utc(tomorrow, 4, 15),
    fuel_share_price_kes: "150.00",
    open_seat_positions: ["front_left", "rear_right", "rear_left"],
    women_only: false
  })

_fatuma_trip =
  Seeds.upsert_trip!(fatuma, fatuma_vehicle, %{
    origin_name: "Mlolongo Stage",
    origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Mlolongo Stage")),
    destination_name: "Railways Stage CBD",
    destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Railways Stage CBD")),
    departure_time: Seeds.at_utc(tomorrow, 4, 45),
    fuel_share_price_kes: "170.00",
    open_seat_positions: ["front_left", "rear_right", "rear_middle", "rear_left"],
    women_only: false
  })

_kevin_later_trip =
  Seeds.upsert_trip!(kevin, kevin_vehicle, %{
    origin_name: "Juja Stage",
    origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Juja Stage")),
    destination_name: "Afya Centre CBD",
    destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
    departure_time: Seeds.at_utc(tomorrow, 5, 15),
    fuel_share_price_kes: "160.00",
    open_seat_positions: ["front_left", "rear_middle", "rear_left"],
    women_only: false
  })

_fatuma_later_trip =
  Seeds.upsert_trip!(fatuma, fatuma_vehicle, %{
    origin_name: "Mlolongo Stage",
    origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Mlolongo Stage")),
    destination_name: "Railways Stage CBD",
    destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Railways Stage CBD")),
    departure_time: Seeds.at_utc(day_after, 4, 45),
    fuel_share_price_kes: "170.00",
    open_seat_positions: ["front_left", "rear_right", "rear_middle", "rear_left"],
    women_only: false
  })

# One shared Ruiru -> Afya Centre CBD stage per driver so the default traveler
# search (tomorrow, Ruiru -> Afya Centre CBD) shows all four drivers in one deck.
_achieng_shared_trip =
  Seeds.upsert_trip!(achieng, achieng_vehicle, %{
    origin_name: "Ruiru Stage",
    origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Ruiru Stage")),
    destination_name: "Afya Centre CBD",
    destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
    departure_time: Seeds.at_utc(tomorrow, 4, 5),
    fuel_share_price_kes: "140.00",
    open_seat_positions: ["front_left", "rear_right", "rear_middle"],
    women_only: false
  })

_kevin_shared_trip =
  Seeds.upsert_trip!(kevin, kevin_vehicle, %{
    origin_name: "Ruiru Stage",
    origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Ruiru Stage")),
    destination_name: "Afya Centre CBD",
    destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
    departure_time: Seeds.at_utc(tomorrow, 4, 20),
    fuel_share_price_kes: "150.00",
    open_seat_positions: ["front_left", "rear_right", "rear_left"],
    women_only: false
  })

_fatuma_shared_trip =
  Seeds.upsert_trip!(fatuma, fatuma_vehicle, %{
    origin_name: "Ruiru Stage",
    origin_point: RouteCatalog.to_point(RouteCatalog.find_stage("Ruiru Stage")),
    destination_name: "Afya Centre CBD",
    destination_point: RouteCatalog.to_point(RouteCatalog.find_stage("Afya Centre CBD")),
    departure_time: Seeds.at_utc(tomorrow, 4, 40),
    fuel_share_price_kes: "160.00",
    open_seat_positions: ["front_left", "rear_right", "rear_middle", "rear_left"],
    women_only: false
  })

# ---------------------------------------------------------------------------
# Rolling demo availability: at least three open stages on every corridor for
# today (at a usable evening time), tomorrow and the day after. This keeps
# Explore/Routes useful when the seed is rerun on a later date; trips are
# upserted by driver + origin + departure time so reruns stay idempotent.
# ---------------------------------------------------------------------------

demo_corridors = [
  {"Ruiru Stage", "Afya Centre CBD", "140.00"},
  {"Juja Stage", "Afya Centre CBD", "150.00"},
  {"Ruaka Stage", "Westlands Stage", "100.00"},
  {"Kikuyu Stage", "Afya Centre CBD", "180.00"},
  {"Karen Stage", "Railways Stage CBD", "200.00"},
  {"Mlolongo Stage", "Railways Stage CBD", "170.00"},
  {"Rongai Stage", "Railways Stage CBD", "160.00"},
  {"South B Stage", "Westlands Stage", "130.00"}
]

demo_drivers = [
  {brian, brian_vehicle},
  {achieng, achieng_vehicle},
  {kevin, kevin_vehicle},
  {fatuma, fatuma_vehicle}
]

demo_days = [
  {today, 13},
  {Date.add(today, 1), 4},
  {Date.add(today, 2), 4}
]

for {date, base_hour} <- demo_days,
    {{origin_name, destination_name, fare}, corridor_index} <-
      Enum.with_index(demo_corridors),
    slot_index <- [0, 1, 2] do
  trip_index = corridor_index * 3 + slot_index
  minutes = trip_index * 9
  hour = base_hour + div(minutes, 60)
  minute = rem(minutes, 60)
  {driver, vehicle} = Enum.at(demo_drivers, rem(trip_index, 4))

  Seeds.upsert_trip!(driver, vehicle, %{
    origin_name: origin_name,
    origin_point: RouteCatalog.to_point(RouteCatalog.find_stage(origin_name)),
    destination_name: destination_name,
    destination_point: RouteCatalog.to_point(RouteCatalog.find_stage(destination_name)),
    departure_time: Seeds.at_utc(date, hour, minute),
    fuel_share_price_kes: fare,
    open_seat_positions: ["front_left", "rear_right", "rear_middle", "rear_left"],
    women_only: false
  })
end

IO.puts("""
Vroom seed complete.

  Admin     +254700000001 (role: admin)  -> /admin
  Driver    +254711000111 (Brian Mwangi) -> /driver  (Ruiru + Karen trips)
  Driver    +254711000222 (Achieng Otieno, women only) -> /driver
  Driver    +254711000333 (Kevin Omondi) -> /driver  (Juja trips)
  Driver    +254711000444 (Fatuma Hassan) -> /driver  (Mlolongo trips)
  Traveler  +254722000222 (Wanjiku Kamau) -> /explore (has a live accepted ride)
  Traveler  +254733000333 (Peter Kariuki)

Phone OTP login prints the 6 digit code to the server log (dev SMS console).
""")
