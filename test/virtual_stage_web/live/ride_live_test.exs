defmodule VirtualStageWeb.RideLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias VirtualStage.{Fixtures, Repo, Transit}

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    traveler =
      Fixtures.user!(%{
        full_name: "Wanjiku Kamau",
        gender: :female,
        wallet_balance_kes: Decimal.new("500.00")
      })

    trip = Fixtures.trip!(driver, vehicle)

    {:ok, {:pending_driver, _booking}} =
      Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    booking = Repo.one!(from b in VirtualStage.Transit.Booking, where: b.trip_id == ^trip.id)
    {:ok, accepted} = Transit.accept_booking(driver, booking.id)

    %{driver: driver, traveler: traveler, trip: trip, booking: accepted}
  end

  defp sign_in(conn, user) do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "traveler"})
  end

  test "a traveler waiting for the driver sees the driver and car details", %{conn: conn} do
    %{driver: driver, vehicle: vehicle} =
      Fixtures.driver!(%{full_name: "Brian Mwangi"})

    traveler = Fixtures.user!(%{wallet_balance_kes: Decimal.new("500.00")})
    trip = Fixtures.trip!(driver, vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(
        traveler,
        trip.id,
        Map.put(Fixtures.booking_params(), :payment, :auto)
      )

    {:ok, view, html} = live(sign_in(conn, traveler), "/rides/#{booking.id}")

    assert html =~ "Waiting for the driver to accept"
    assert html =~ "Your driver &amp; car"
    assert html =~ driver.full_name
    assert html =~ vehicle.make_model
    assert html =~ vehicle.license_plate
    assert html =~ "Booking fee received"
    assert has_element?(view, "span[aria-label='Contact and chat locked']")
    refute has_element?(view, "#privacy-lock")
    refute html =~ "Contact and chat stay private"
    refute html =~ "Ride chat"
    refute html =~ driver.pochi_phone_number
    refute html =~ "Call driver"
    refute html =~ driver.phone_number

    # The rider keeps the Ride tab highlighted on the shared ride screen.
    assert has_element?(
             view,
             "nav[data-role='traveler'] a[data-nav-screen='ride'][aria-current='page']"
           )
  end

  test "a pending M-Pesa payment shows the animated STK waiting state", %{conn: conn} do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    traveler =
      Fixtures.user!(%{
        full_name: "M-Pesa Rider",
        wallet_balance_kes: Decimal.new("0.00"),
        free_traveler_credits: 0
      })

    trip = Fixtures.trip!(driver, vehicle)

    params =
      Fixtures.booking_params()
      |> Map.put(:payment, :mpesa)
      |> Map.put(:payment_phone, "+254711000999")

    {:ok, {:awaiting_payment, booking, _checkout}} =
      Transit.request_booking(traveler, trip.id, params)

    # The payer number is editable; this one is different from the traveler's.
    assert booking.payment_phone == "+254711000999"

    {:ok, _view, html} = live(sign_in(conn, traveler), "/rides/#{booking.id}")

    assert html =~ "Complete your M-Pesa payment"
    assert html =~ "Processing"
    assert html =~ "STK Push Sent To Your Phone"
    assert html =~ "Enter Your MPESA PIN"
    assert html =~ "Waiting Payment Confirmation"
    assert html =~ "Payment Completed"
    assert html =~ "+254711000999"
  end

  test "in-transit riders get a private live tracking link", %{
    conn: conn,
    driver: driver,
    booking: booking
  } do
    {:ok, view, _html} = live(sign_in(conn, driver), "/rides/#{booking.id}")

    for digit <- String.graphemes(booking.meetup_pin) do
      render_click(view, "driver_pin_digit", %{"digit" => digit})
    end

    render_click(view, "driver_pin_verify")

    assert Repo.get!(VirtualStage.Transit.Booking, booking.id).status == :in_transit
    assert Repo.get!(VirtualStage.Transit.Booking, booking.id).pin_verified_at
    assert has_element?(view, "#ride-tracking-share")

    assert has_element?(
             view,
             "#ride-tracking-share[data-track-url='/track/#{booking.live_share_token}']"
           )

    assert has_element?(view, "a[href='/track/#{booking.live_share_token}']")
  end

  test "the traveler sees the driver but contact stays locked until the PIN",
       %{conn: conn, traveler: traveler, booking: booking, driver: driver} do
    {:ok, _view, html} = live(sign_in(conn, traveler), "/rides/#{booking.id}")

    assert html =~ "Handshake PIN"
    assert html =~ driver.full_name
    # Phone and Pochi details stay private until the handshake PIN is verified.
    refute html =~ driver.phone_number
    refute html =~ driver.pochi_phone_number
  end

  test "the driver sees the keypad and never receives the PIN digits",
       %{conn: conn, driver: driver, booking: booking} do
    {:ok, view, html} = live(sign_in(conn, driver), "/rides/#{booking.id}")

    assert html =~ "Ask"
    assert has_element?(view, "button", "Verify")
    refute html =~ booking.meetup_pin

    for digit <- String.graphemes(booking.meetup_pin) do
      html = render_click(view, "driver_pin_digit", %{"digit" => digit})
      assert html =~ "Handshake PIN"
    end

    html = render_click(view, "driver_pin_verify")
    assert html =~ "PIN verified"

    # D10: the shared ride screen highlights Trips in the driver bottom nav.
    assert has_element?(
             view,
             "nav[data-role='driver'] a[data-nav-screen='trips'][aria-current='page']"
           )
  end

  test "after PIN verification the traveler's Pochi card is revealed",
       %{conn: conn, driver: driver, traveler: traveler, booking: booking} do
    {:ok, traveler_view, _html} = live(sign_in(conn, traveler), "/rides/#{booking.id}")

    {:ok, driver_view, _} = live(sign_in(conn, driver), "/rides/#{booking.id}")

    for digit <- String.graphemes(booking.meetup_pin) do
      render_click(driver_view, "driver_pin_digit", %{"digit" => digit})
    end

    render_click(driver_view, "driver_pin_verify")

    html = render(traveler_view)
    assert html =~ driver.pochi_phone_number
    assert html =~ driver.phone_number
    refute has_element?(traveler_view, "span[aria-label='Contact and chat locked']")
  end

  test "a wrong PIN shows remaining attempts", %{conn: conn, driver: driver, booking: booking} do
    {:ok, view, _html} = live(sign_in(conn, driver), "/rides/#{booking.id}")

    for digit <- ["9", "9", "9", "9"] do
      render_click(view, "driver_pin_digit", %{"digit" => digit})
    end

    html = render_click(view, "driver_pin_verify")
    assert html =~ "Wrong PIN"
    assert html =~ "4 attempt(s) left"
  end

  test "chat messages are exchanged inside the ride", %{
    conn: conn,
    traveler: traveler,
    booking: booking
  } do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/rides/#{booking.id}")

    html =
      view
      |> form("#chat-form", content: "I am at the stage under the footbridge")
      |> render_submit()

    assert html =~ "I am at the stage under the footbridge"
  end

  test "a non participant cannot open someone else's ride", %{conn: conn} do
    stranger = Fixtures.user!()

    assert {:error, {:live_redirect, %{to: "/explore"}}} =
             live(sign_in(conn, stranger), "/rides/#{Ecto.UUID.generate()}")
  end

  test "a completed ride shows the green receipt and eco share action", %{
    conn: conn,
    driver: driver,
    traveler: traveler,
    booking: booking
  } do
    {:ok, _} = Transit.verify_meetup_pin(driver, booking.id, booking.meetup_pin)
    {:ok, completed} = Transit.complete_booking(traveler, booking.id)

    assert Decimal.compare(completed.co2_saved_kg, Decimal.new("0")) == :gt

    {:ok, view, html} = live(sign_in(conn, traveler), "/rides/#{booking.id}")

    assert html =~ "Green receipt"
    assert html =~ "Awesome commute!"
    assert html =~ "kg of CO"
    assert html =~ "Share my eco-impact"
    assert has_element?(view, "#green-receipt")
    assert has_element?(view, "#eco-share[phx-hook='EcoShare']")
  end
end
