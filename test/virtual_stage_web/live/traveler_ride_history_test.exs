defmodule VirtualStageWeb.TravelerRideHistoryTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  alias VirtualStage.{Fixtures, Repo, Transit}

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    traveler =
      Fixtures.user!(%{
        full_name: "History Rider",
        wallet_balance_kes: Decimal.new("500.00")
      })

    trip = Fixtures.trip!(driver, vehicle)

    %{driver: driver, vehicle: vehicle, traveler: traveler, trip: trip}
  end

  defp sign_in(conn, user),
    do: Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => "traveler"})

  test "lists an active ride with a link back to the ride", %{
    conn: conn,
    traveler: traveler,
    trip: trip
  } do
    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    {:ok, view, html} = live(sign_in(conn, traveler), "/rides")

    assert html =~ "Ride history"
    assert has_element?(view, "h2", "Active & pending")
    assert html =~ "Waiting for driver"
    assert html =~ trip.origin_name
    assert has_element?(view, "a[href='/rides/#{booking.id}']")
    assert has_element?(view, "a[data-nav-screen='history'][href='/rides']")

    refute html =~ "No rides yet"
  end

  test "shows completed receipts and lets the rider reopen them", %{
    conn: conn,
    traveler: traveler,
    trip: trip
  } do
    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    {:ok, _} = Repo.update(Ecto.Changeset.change(booking, status: :completed))

    {:ok, view, html} = live(sign_in(conn, traveler), "/rides")

    assert html =~ "Completed receipts"
    assert html =~ "Completed"
    assert has_element?(view, "a[href='/rides/#{booking.id}']", "View receipt")
  end

  test "shows the empty state for a rider with no rides", %{conn: conn} do
    traveler = Fixtures.user!(%{full_name: "No Rides Rider"})

    {:ok, view, html} = live(sign_in(conn, traveler), "/rides")

    assert html =~ "No rides yet"
    assert has_element?(view, "a[href='/explore']")
  end
end
