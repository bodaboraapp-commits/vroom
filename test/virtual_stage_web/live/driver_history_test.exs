defmodule VirtualStageWeb.DriverHistoryTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.{Fixtures, Transit}

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    traveler = Fixtures.user!(%{wallet_balance_kes: Decimal.new("500.00")})
    trip = Fixtures.trip!(driver, vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    {:ok, accepted} = Transit.accept_booking(driver, booking.id)

    %{driver: driver, traveler: traveler, trip: trip, booking: accepted}
  end

  defp sign_in(conn, user),
    do: Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => "driver"})

  test "lists completed rides and receipts for the driver", %{
    conn: conn,
    driver: driver,
    booking: booking
  } do
    for digit <- String.graphemes(booking.meetup_pin) do
      Transit.verify_meetup_pin(driver, booking.id, digit, nil)
    end

    # Complete through the public context path.
    {:ok, _} = Transit.verify_meetup_pin(driver, booking.id, booking.meetup_pin, nil)
    {:ok, completed} = Transit.complete_booking(driver, booking.id)

    {:ok, view, html} = live(sign_in(conn, driver), "/driver/history")

    assert html =~ "Completed rides"
    assert html =~ completed.trip.origin_name
    assert has_element?(view, "details#trip-#{booking.id}")
    refute has_element?(view, "details#trip-#{booking.id}[open]")
    assert has_element?(view, "a[href='/rides/#{booking.id}']", "View receipt")
    assert has_element?(view, "a[data-nav-screen='trips'][href='/driver/history']")
  end

  test "shows an empty history state", %{conn: conn} do
    driver = Fixtures.user!(%{kyc_status: :verified, pochi_phone_number: "+254799111333"})
    _vehicle = Fixtures.vehicle!(driver)

    {:ok, view, html} = live(sign_in(conn, driver), "/driver/history")

    assert html =~ "No completed rides yet"
    assert has_element?(view, "a[href='/driver']")
  end
end
