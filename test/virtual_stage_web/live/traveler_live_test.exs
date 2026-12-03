defmodule VirtualStageWeb.TravelerLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias VirtualStage.{Fixtures, Repo}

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

    %{driver: driver, vehicle: vehicle, traveler: traveler, trip: trip}
  end

  defp sign_in(conn, user) do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "traveler"})
  end

  test "explore renders the swipe deck for a matching corridor", %{
    conn: conn,
    traveler: traveler,
    trip: trip
  } do
    {:ok, view, html} = live(sign_in(conn, traveler), "/explore")

    assert html =~ "Where are we going today"
    assert has_element?(view, "#trip-card-#{trip.id}")
    assert html =~ "Ruiru Stage"
  end

  test "matching opens the seat map and booking creates a pending driver booking",
       %{conn: conn, traveler: traveler, trip: trip} do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    html = render_click(view, "match")
    assert html =~ "Pick your seat"

    render_click(view, "select_seat", %{"seat" => "front_left"})
    assert render(view) =~ "1 seat(s) selected"

    assert {:error, {:live_redirect, %{to: "/rides/" <> _}}} =
             render_click(view, "confirm_seats")

    booking = Repo.one!(from b in VirtualStage.Transit.Booking, where: b.trip_id == ^trip.id)
    assert booking.status == :pending_driver
    assert booking.traveler_id == traveler.id
  end

  test "empty deck offers the notify-me route alert", %{conn: conn} do
    traveler = Fixtures.user!()
    Fixtures.settings!()

    {:ok, view, _html} =
      live(sign_in(conn, traveler), "/explore?origin=Karen%20Stage&destination=Mlolongo%20Stage")

    assert has_element?(view, "button", "Notify me")

    html = render_click(view, "notify_me")
    assert html =~ "Saved. We will ping you when a driver opens this stage."

    assert Repo.aggregate(VirtualStage.Transit.RouteAlert, :count) >= 1
  end

  test "AI natural language search fills the filters", %{conn: conn, traveler: traveler} do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    html =
      view
      |> form("#ai-search-form", query: "women-only ride from Ruiru to CBD tomorrow at 7:30 AM")
      |> render_submit()

    assert html =~ "AI understood"
  end

  test "swipe cards show the driver's eco badge once they have saved CO2", %{
    conn: conn,
    driver: driver,
    traveler: traveler,
    trip: trip
  } do
    driver
    |> Ecto.Changeset.change(%{
      total_co2_saved_kg: Decimal.new("12.50"),
      total_shared_rides: 4
    })
    |> Repo.update!()

    {:ok, view, html} = live(sign_in(conn, traveler), "/explore")

    assert has_element?(view, "#trip-card-#{trip.id}")
    assert html =~ "kg CO₂ saved"
    assert html =~ "12.5"
  end

  test "the help button opens and closes the matching explainer", %{
    conn: conn,
    traveler: traveler
  } do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    assert has_element?(view, "button[aria-label='How matching works']")
    refute has_element?(view, "#help-modal")

    html = render_click(view, "open_help")
    assert has_element?(view, "#help-modal")
    assert html =~ "Swipe right to pick a seat"

    render_click(view, "close_help")
    refute has_element?(view, "#help-modal")
  end

  test "date and seats search options expand and collapse", %{
    conn: conn,
    traveler: traveler
  } do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    assert has_element?(view, "#search-options-toggle")
    assert has_element?(view, "#search-options")
    assert render(element(view, "#search-options-toggle")) =~ "Tomorrow"

    render_click(view, "toggle_search_options")

    refute has_element?(view, "#search-options")
    assert render(element(view, "#search-options-toggle")) =~ "1 seat"

    render_click(view, "toggle_search_options")
    assert has_element?(view, "#search-options")
  end

  test "traveller explore does not offer driver or wallet shortcuts", %{
    conn: conn,
    traveler: traveler
  } do
    {:ok, view, html} = live(sign_in(conn, traveler), "/explore")

    refute has_element?(view, "a[href='/driver/create']")
    refute html =~ "Offer a stage"
  end
end
