defmodule VirtualStageWeb.DriverLiveTest do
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

    %{driver: driver, traveler: traveler, trip: trip, booking: booking}
  end

  defp sign_in(conn, user) do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "driver"})
  end

  test "the driver dashboard lists incoming match requests", %{
    conn: conn,
    driver: driver,
    booking: booking
  } do
    {:ok, view, html} = live(sign_in(conn, driver), "/driver")

    assert has_element?(view, "#request-#{booking.id}")
    assert html =~ "Match requests"
    assert html =~ "Wanjiku Kamau"
  end

  test "accepting a request locks the seat and opens the meetup ride screen",
       %{conn: conn, driver: driver, booking: booking} do
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver")

    assert {:error, {:live_redirect, %{to: "/rides/" <> _}}} =
             view
             |> element("#request-#{booking.id} button", "Accept")
             |> render_click()

    assert Repo.get!(VirtualStage.Transit.Booking, booking.id).status == :accepted
  end

  test "declining a request refunds the traveler", %{
    conn: conn,
    driver: driver,
    traveler: traveler,
    booking: booking
  } do
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver")

    view
    |> element("#request-#{booking.id} button", "Decline")
    |> render_click()

    assert Repo.get!(VirtualStage.Transit.Booking, booking.id).status == :declined

    assert Decimal.equal?(
             Repo.get!(VirtualStage.Accounts.User, traveler.id).wallet_balance_kes,
             Decimal.new("500.00")
           )
  end

  test "the create-trip page shows the AI fuel advisor and publishes a stage",
       %{conn: conn, driver: driver} do
    {:ok, view, html} = live(sign_in(conn, driver), "/driver/create")

    assert html =~ "Open a virtual stage"
    assert has_element?(view, "#trip-form")

    assert has_element?(view, "nav[data-role='driver']")
    assert has_element?(view, "nav[data-role='driver'] a[data-nav-screen='create']")
    refute has_element?(view, "nav[data-role='traveler']")

    # assign_async advisor arrives after the first paint
    html = render_async(view)
    assert html =~ "AI fuel advisor"

    html =
      view
      |> form("#trip-form", %{
        departure_time:
          DateTime.add(DateTime.utc_now(), 86_400, :second) |> Calendar.strftime("%Y-%m-%dT%H:%M"),
        fuel_share: "180"
      })
      |> render_submit()

    assert html =~ "Stage is live"
    assert html =~ "AI WhatsApp copy"

    assert Repo.aggregate(
             from(t in VirtualStage.Transit.Trip, where: t.driver_id == ^driver.id),
             :count
           ) == 2
  end
end
