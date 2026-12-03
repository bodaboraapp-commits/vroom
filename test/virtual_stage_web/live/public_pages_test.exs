defmodule VirtualStageWeb.PublicPagesTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias VirtualStage.{Fixtures, Repo, Transit}

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()
    traveler = Fixtures.user!(%{full_name: "Wanjiku Kamau", gender: :female})
    trip = Fixtures.trip!(driver, vehicle)
    %{driver: driver, vehicle: vehicle, traveler: traveler, trip: trip}
  end

  test "the public trip preview renders the route and CTA without a session", %{
    conn: conn,
    trip: trip
  } do
    {:ok, view, html} = live(conn, "/trip/#{trip.id}")

    assert html =~ trip.origin_name
    assert html =~ trip.destination_name
    assert html =~ "Reserve a seat"
    assert has_element?(view, "a", "Share on WhatsApp")
  end

  test "an unknown trip id redirects home", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, "/trip/not-a-uuid")
  end

  test "the public tracker renders the live map for a booking token", %{
    conn: conn,
    driver: driver,
    traveler: traveler,
    trip: trip
  } do
    {:ok, {:pending_driver, _}} =
      Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    booking = Repo.one!(from b in VirtualStage.Transit.Booking, where: b.trip_id == ^trip.id)
    {:ok, accepted} = Transit.accept_booking(driver, booking.id)

    {:ok, view, html} = live(conn, "/track/#{accepted.live_share_token}")

    assert html =~ "Live tracking"
    assert html =~ "Wanjiku Kamau"
    assert has_element?(view, "svg[aria-label='Route map']")

    # A GPS update from the driver's browser moves the dot through PubSub.
    Transit.update_location(trip, -1.2, 36.9)
    html = render(view)
    assert html =~ "36.9"
  end

  test "an unknown tracking token redirects home", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, "/track/not-a-uuid")
  end
end
