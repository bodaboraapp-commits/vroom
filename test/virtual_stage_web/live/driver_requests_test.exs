defmodule VirtualStageWeb.DriverRequestsTest do
  @moduledoc """
  Acceptance tests for the approved driver navigation and the dedicated
  pending-request queue.

  Contract under test:
    * driver bottom nav is exactly Request, Stage, Trips, Account (singular,
      in that order) with routes /driver/requests, /driver, /driver/history
      and /settings;
    * /driver/requests lists pending match requests with Accept and Decline,
      accepting redirects to /rides/:id, declining refunds the traveler and
      removes the request;
    * the empty queue links to /driver/create;
    * active states: dashboard/create => Stage, history => Trips,
      wallet/settings => Account (driver role), /driver/requests => Request;
    * the rider bottom nav is unchanged.
  """

  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias VirtualStage.{Fixtures, Repo, Transit}
  alias VirtualStage.Accounts.User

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

    booking = Repo.one!(from b in Transit.Booking, where: b.trip_id == ^trip.id)

    %{driver: driver, traveler: traveler, trip: trip, booking: booking}
  end

  defp sign_in(conn, user, role \\ "driver") do
    Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => role})
  end

  defp nav_links(view, role) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("nav[data-role='#{role}'] a")
  end

  defp nav_screens(links), do: LazyHTML.attribute(links, "data-nav-screen")
  defp nav_hrefs(links), do: LazyHTML.attribute(links, "href")

  defp nav_labels(links) do
    Enum.map(links, fn link ->
      link
      |> LazyHTML.query("[data-nav-label]")
      |> LazyHTML.text()
      |> String.trim()
    end)
  end

  test "driver bottom nav has exactly the approved four tabs in order", %{
    conn: conn,
    driver: driver
  } do
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver")

    assert has_element?(view, "nav[data-role='driver']")
    refute has_element?(view, "nav[data-role='traveler']")

    # Exact approved routes, in order.
    assert has_element?(
             view,
             "nav[data-role='driver'] a[data-nav-screen='requests'][href='/driver/requests']",
             "Request"
           )

    assert has_element?(
             view,
             "nav[data-role='driver'] a[data-nav-screen='stage'][href='/driver']",
             "Stage"
           )

    assert has_element?(
             view,
             "nav[data-role='driver'] a[data-nav-screen='trips'][href='/driver/history']",
             "Trips"
           )

    assert has_element?(
             view,
             "nav[data-role='driver'] a[data-nav-screen='account'][href='/settings']",
             "Account"
           )

    links = nav_links(view, "driver")
    assert Enum.count(links) == 4

    assert nav_screens(links) == ~w(requests stage trips account)
    assert nav_hrefs(links) == ~w(/driver/requests /driver /driver/history /settings)
    assert nav_labels(links) == ~w(Request Stage Trips Account)

    # No rider / legacy driver tabs leaked into the driver nav.
    screens = nav_screens(links)
    labels = nav_labels(links)

    for forbidden_screen <- ~w(home explore ride drive create history wallet driver_history) do
      refute forbidden_screen in screens,
             "legacy/rider tab #{forbidden_screen} must not appear in the driver nav"
    end

    for forbidden_label <- ~w(Home Explore Ride Drive Offer History Wallet) do
      refute forbidden_label in labels,
             "legacy/rider label #{forbidden_label} must not appear in the driver nav"
    end
  end

  test "driver nav active states follow the approved contract", %{
    conn: conn,
    driver: driver
  } do
    for {path, active_screen} <- [
          {"/driver/requests", "requests"},
          {"/driver", "stage"},
          {"/driver/create", "stage"},
          {"/driver/history", "trips"},
          {"/wallet", "account"},
          {"/settings", "account"}
        ] do
      {:ok, view, _html} = live(sign_in(conn, driver), path)

      assert has_element?(
               view,
               "nav[data-role='driver'] a[data-nav-screen='#{active_screen}'][aria-current='page']"
             ),
             "expected the #{active_screen} tab to be active on #{path}"

      links = nav_links(view, "driver")

      active_screens =
        links
        |> Enum.filter(fn link -> LazyHTML.attribute(link, "aria-current") == ["page"] end)
        |> Enum.flat_map(fn link -> LazyHTML.attribute(link, "data-nav-screen") end)

      assert Enum.count(active_screens) == 1,
             "expected exactly one active driver tab on #{path}, got #{Enum.count(active_screens)}"

      assert active_screens == [active_screen],
             "expected the #{active_screen} tab active on #{path}, got #{inspect(active_screens)}"
    end
  end

  test "/driver/requests lists the pending request with Accept and Decline", %{
    conn: conn,
    driver: driver,
    booking: booking
  } do
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver/requests")

    assert has_element?(view, "#request-#{booking.id}")
    assert has_element?(view, "#request-#{booking.id}", "Wanjiku Kamau")
    assert has_element?(view, "#request-#{booking.id} button", "Accept")
    assert has_element?(view, "#request-#{booking.id} button", "Decline")

    assert has_element?(
             view,
             "nav[data-role='driver'] a[data-nav-screen='requests'][aria-current='page']"
           )
  end

  test "accepting a request redirects to /rides/:id and accepts the booking", %{
    conn: conn,
    driver: driver,
    booking: booking
  } do
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver/requests")
    expected_path = "/rides/#{booking.id}"

    assert {:error, {:live_redirect, %{to: ^expected_path}}} =
             view
             |> element("#request-#{booking.id} button", "Accept")
             |> render_click()

    assert Repo.get!(Transit.Booking, booking.id).status == :accepted
  end

  test "declining a request refunds the traveler and clears it from the queue", %{
    conn: conn,
    driver: driver,
    traveler: traveler,
    booking: booking
  } do
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver/requests")

    view
    |> element("#request-#{booking.id} button", "Decline")
    |> render_click()

    assert Repo.get!(Transit.Booking, booking.id).status == :declined

    assert Decimal.equal?(
             Repo.get!(User, traveler.id).wallet_balance_kes,
             Decimal.new("500.00")
           )

    refute has_element?(view, "#request-#{booking.id}")
  end

  test "the empty request queue links to /driver/create", %{conn: conn} do
    %{driver: driver_without_requests} = Fixtures.driver!()

    {:ok, view, html} = live(sign_in(conn, driver_without_requests), "/driver/requests")

    assert has_element?(view, "a[href='/driver/create']", "Enter a Stage")
    refute html =~ ~r/id="request-\d+"/
  end

  test "the rider bottom nav is unchanged", %{conn: conn, traveler: traveler} do
    {:ok, view, _html} = live(sign_in(conn, traveler, "traveler"), "/explore")

    refute has_element?(view, "nav[data-role='driver']")

    links = nav_links(view, "traveler")
    assert Enum.count(links) == 5

    assert nav_screens(links) == ~w(home explore ride history wallet)
    assert nav_hrefs(links) == ~w(/explore /explore /ride /rides /wallet)
    assert nav_labels(links) == ~w(Home Explore Ride History Wallet)
  end
end
