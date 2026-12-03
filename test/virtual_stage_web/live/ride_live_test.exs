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

  test "the traveler sees the handshake PIN but not the Pochi number before verification",
       %{conn: conn, traveler: traveler, booking: booking, driver: driver} do
    {:ok, _view, html} = live(sign_in(conn, traveler), "/rides/#{booking.id}")

    assert html =~ "Handshake PIN"
    assert length(Regex.scan(~r/grid h-16 w-14/, html)) == 4

    # The driver's Pochi number must not leak before pin_verified_at.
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
  end

  test "after PIN verification the traveler's Pochi card is revealed",
       %{conn: conn, driver: driver, traveler: traveler, booking: booking} do
    {:ok, traveler_view, html} = live(sign_in(conn, traveler), "/rides/#{booking.id}")
    refute html =~ driver.pochi_phone_number

    {:ok, driver_view, _} = live(sign_in(conn, driver), "/rides/#{booking.id}")

    for digit <- String.graphemes(booking.meetup_pin) do
      render_click(driver_view, "driver_pin_digit", %{"digit" => digit})
    end

    render_click(driver_view, "driver_pin_verify")

    html = render(traveler_view)
    assert html =~ driver.pochi_phone_number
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
    assert html =~ "kg of CO₂"
    assert html =~ "Share my eco-impact"
    assert has_element?(view, "#green-receipt")
    assert has_element?(view, "#eco-share[phx-hook='EcoShare']")
  end

end
