defmodule VirtualStageWeb.TravellerJourneyTest do
  @moduledoc """
  End-to-end traveller journey against the real LiveViews:

  phone OTP -> rider view -> explore -> seat -> stage fee -> driver accepts ->
  handshake PIN -> Pochi reveal -> chat -> completion -> rating -> wallet.

  Also covers the low-wallet path where M-Pesa top-up is required before the
  seat can be confirmed.
  """
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias VirtualStage.{Fixtures, Repo, Transit}
  alias VirtualStage.Transit.Booking

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    traveler =
      Fixtures.user!(%{
        full_name: "Wanjiku Kamau",
        gender: :female,
        vibe_tags: ["Quiet Ride"],
        wallet_balance_kes: Decimal.new("500.00")
      })

    trip = Fixtures.trip!(driver, vehicle)

    %{driver: driver, vehicle: vehicle, traveler: traveler, trip: trip}
  end

  defp sign_in(conn, user, role) do
    Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => role})
  end

  test "an incomplete traveller is sent through profile setup before explore", %{conn: conn} do
    traveler =
      Fixtures.user!(%{
        full_name: "New commuter",
        vibe_tags: [],
        wallet_balance_kes: Decimal.new("0.00"),
        free_traveler_credits: 3
      })

    conn = Plug.Test.init_test_session(conn, %{"user_id" => traveler.id})

    conn = get(conn, "/auth/role?role=traveler")
    assert redirected_to(conn) == "/onboarding?role=traveler"

    {:ok, view, _html} = live(conn, "/onboarding?role=traveler")
    assert has_element?(view, "#profile-form")

    render_click(view, "toggle_vibe", %{"vibe" => "Chatty"})

    view
    |> form("#profile-form", %{
      profile: %{"full_name" => "New Rider", "gender" => "female"}
    })
    |> render_submit()

    assert_redirect(view, "/explore")
    assert Repo.get!(VirtualStage.Accounts.User, traveler.id).full_name == "New Rider"
  end

  test "the complete traveller journey works from OTP to rating", %{
    conn: conn,
    driver: driver,
    traveler: traveler,
    trip: trip
  } do
    # 1. Phone OTP login (dev code is rendered in the LiveView).
    {:ok, login, _html} = live(conn, "/login")
    render_click(login, "toggle_agree")

    html =
      login
      |> form("#phone-form", phone: traveler.phone_number)
      |> render_submit()

    assert html =~ "Enter the 6 digit code"
    [_, code] = Regex.run(~r/your code is <span[^>]*>(\d{6})<\/span>/, html)

    assert {:error, {:redirect, %{to: confirm_path}}} =
             login
             |> form("#otp-form", code: code)
             |> render_submit()

    assert confirm_path =~ "/auth/confirm?token="

    # 2. Confirm session -> role chooser -> rider view.
    conn = get(conn, confirm_path)
    assert redirected_to(conn) == "/choose-role"

    conn = get(conn, "/auth/role?role=traveler")
    assert redirected_to(conn) == "/explore"

    # 3. Explore: deck renders and can be filtered.
    {:ok, view, html} = live(conn, "/explore")
    assert has_element?(view, "#trip-card-#{trip.id}")
    assert html =~ "Where are we going today"

    render_click(view, "set_passengers", %{"count" => "2"})
    render_click(view, "set_date", %{"date" => "tomorrow"})
    assert render(view) =~ "Swipe left to pass"

    # 4. Open the seat map, confirm a seat and pay the stage fee from the wallet.
    seat_html = render_click(view, "match")
    assert seat_html =~ "Pick your seat"
    assert seat_html =~ "Tap a + spot to pick exactly where you sit."
    refute seat_html =~ "Choosey?"
    render_click(view, "select_seat", %{"seat" => "front_left"})
    assert render(view) =~ "1 seat(s) selected"

    assert render_click(view, "confirm_seats") =~ "Pay your booking fee"

    assert {:error, {:live_redirect, %{to: ride_path}}} =
             render_click(view, "pay_stage_fee", %{"source" => "wallet"})

    assert ride_path =~ ~r{^/rides/}
    booking = Repo.one!(from(b in Booking, where: b.trip_id == ^trip.id))
    assert booking.status == :pending_driver
    assert booking.traveler_id == traveler.id

    # 5. Driver accepts from the dashboard.
    driver_conn =
      Phoenix.ConnTest.build_conn()
      |> sign_in(driver, "driver")

    {:ok, dashboard, _} = live(driver_conn, "/driver")
    assert has_element?(dashboard, "#request-#{booking.id}")

    assert {:error, {:live_redirect, %{to: ^ride_path}}} =
             dashboard
             |> element("#request-#{booking.id} button", "Accept")
             |> render_click()

    assert Repo.get!(Booking, booking.id).status == :accepted

    # 6. Contact stays locked until the handshake PIN is verified.
    {:ok, traveller_view, html} = live(conn, ride_path)
    assert html =~ driver.full_name
    refute html =~ driver.phone_number
    refute html =~ driver.pochi_phone_number
    assert html =~ "Handshake PIN"

    # 7. Driver verifies the handshake PIN -> ride starts.
    {:ok, driver_ride, _} = live(driver_conn, ride_path)
    booking = Repo.get!(Booking, booking.id)

    for digit <- String.graphemes(booking.meetup_pin) do
      render_click(driver_ride, "driver_pin_digit", %{"digit" => digit})
    end

    assert render_click(driver_ride, "driver_pin_verify") =~ "PIN verified"
    assert has_element?(driver_ride, "#live-ride-map")
    refute has_element?(driver_ride, "[phx-click='driver_pin_digit']")
    assert has_element?(driver_ride, "#ride-trip-meta")
    assert has_element?(driver_ride, "#ride-tracking-open")

    # 8. Phone and Pochi card unlock for the traveller and chat works.
    html = render(traveller_view)
    assert html =~ driver.phone_number
    assert html =~ driver.pochi_phone_number

    html =
      traveller_view
      |> form("#chat-form", content: "I am at the stage under the footbridge")
      |> render_submit()

    assert html =~ "I am at the stage under the footbridge"

    # 9. Driver has a visible completion action and both sides get a receipt.
    assert has_element?(driver_ride, "#complete-ride")

    html = driver_ride |> element("#complete-ride") |> render_click()
    assert html =~ "Ride completed"
    assert render(traveller_view) =~ "Green receipt"
    assert has_element?(driver_ride, "#driver-receipt")
    assert render(driver_ride) =~ "Ride receipt"

    # 10. Both participants rate each other with the star control.
    assert has_element?(driver_ride, "#rating-stars")
    assert has_element?(traveller_view, "#rating-stars")

    render_click(driver_ride, "rate_star", %{"rating" => "5"})

    driver_ride
    |> form("#rating-form", comment: "Smooth handover at the stage")
    |> render_submit()

    render_click(traveller_view, "rate_star", %{"rating" => "5"})

    html =
      traveller_view
      |> form("#rating-form", comment: "Great ride, very punctual")
      |> render_submit()

    assert html =~ "Thanks"
    refute html =~ "Thanks for your rating!"
    refute has_element?(traveller_view, "#rating-form")
    refute has_element?(driver_ride, "#rating-form")

    reloaded_conn = Phoenix.ConnTest.build_conn() |> sign_in(driver, "driver")
    {:ok, reloaded_ride, _} = live(reloaded_conn, ride_path)
    refute has_element?(reloaded_ride, "#rating-form")

    assert Repo.aggregate(
             from(r in VirtualStage.Transit.Review, where: r.booking_id == ^booking.id),
             :count,
             :id
           ) == 2

    # 11. Wallet reflects the stage fee debit (KES 30 from KES 500).
    {:ok, _wallet, wallet_html} = live(conn, "/wallet")
    assert wallet_html =~ "470"
  end

  test "an empty wallet is guided through M-Pesa top-up before booking", %{
    conn: conn,
    driver: _driver,
    traveler: _traveler,
    trip: trip,
    vehicle: _vehicle
  } do
    traveler =
      Fixtures.user!(%{
        full_name: "Peter Mwangi",
        gender: :male,
        wallet_balance_kes: Decimal.new("0.00"),
        free_traveler_credits: 0
      })

    conn = sign_in(conn, traveler, "traveler")

    {:ok, view, _html} = live(conn, "/explore")

    seat_html = render_click(view, "match")
    assert seat_html =~ "Pick your seat"
    assert seat_html =~ "Tap a + spot to pick exactly where you sit."
    refute seat_html =~ "Choosey?"
    render_click(view, "select_seat", %{"seat" => "front_left"})

    html = render_click(view, "confirm_seats")
    assert html =~ "Pay your booking fee"
    assert html =~ "Wallet balance"

    # Pay the stage fee with M-Pesa, then let the Safaricom confirmation land.
    assert {:error, {:live_redirect, %{to: ride_path}}} =
             render_click(view, "pay_stage_fee", %{"source" => "mpesa"})

    assert ride_path =~ ~r{^/rides/}
    {:ok, _ride_view, ride_html} = live(conn, ride_path)
    assert ride_html =~ "Waiting Payment Confirmation"

    booking = Repo.one!(from(b in Booking, where: b.trip_id == ^trip.id))

    assert {:ok, _} =
             VirtualStage.Billing.confirm_checkout(
               booking.mpesa_checkout_request_id,
               "TESTRECEIPT"
             )

    booking = Repo.get!(Booking, booking.id)
    assert booking.status == :pending_driver
    assert booking.traveler_id == traveler.id
  end

  test "the notify-me fallback still creates a route alert", %{
    conn: conn,
    traveler: traveler
  } do
    conn = sign_in(conn, traveler, "traveler")

    {:ok, view, _html} =
      live(conn, "/explore?origin=Karen%20Stage&destination=Mlolongo%20Stage")

    assert has_element?(view, "button", "Notify me")
    assert render_click(view, "notify_me") =~ "Saved. We will ping you"

    assert Repo.aggregate(Transit.RouteAlert, :count) >= 1
  end
end
