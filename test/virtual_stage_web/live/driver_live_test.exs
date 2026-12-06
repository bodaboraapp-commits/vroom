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

  test "incoming requests live on the requests tab, not the stage tab", %{
    conn: conn,
    driver: driver,
    booking: booking
  } do
    {:ok, stage_view, stage_html} = live(sign_in(conn, driver), "/driver")
    refute has_element?(stage_view, "#request-#{booking.id}")
    refute stage_html =~ "Match requests"

    {:ok, view, html} = live(sign_in(conn, driver), "/driver/requests")

    assert has_element?(view, "#request-#{booking.id}")
    assert html =~ "Match Request"
    assert html =~ "Wanjiku Kamau"
  end

  test "accepting a request locks the seat and opens the meetup ride screen",
       %{conn: conn, driver: driver, booking: booking} do
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver/requests")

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
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver/requests")

    view
    |> element("#request-#{booking.id} button", "Decline")
    |> render_click()

    assert Repo.get!(VirtualStage.Transit.Booking, booking.id).status == :declined

    assert Decimal.equal?(
             Repo.get!(VirtualStage.Accounts.User, traveler.id).wallet_balance_kes,
             Decimal.new("500.00")
           )
  end

  test "the driver can close, cancel and edit a published stage", %{
    conn: conn,
    driver: driver,
    trip: trip,
    traveler: traveler,
    booking: booking
  } do
    {:ok, view, _html} = live(sign_in(conn, driver), "/driver")
    assert length(String.split(render(view), "seats open")) - 1 == 1

    assert has_element?(view, "a[href='/driver/trips/#{trip.id}/edit']")
    assert has_element?(view, "button", "Close stage")
    assert has_element?(view, "button", "Cancel stage")

    render_click(view, "ask_stage_action", %{"id" => trip.id, "action" => "close"})
    assert has_element?(view, "button", "Keep stage")
    render_click(view, "dismiss_stage_action")

    render_click(view, "close_stage", %{"id" => trip.id})
    assert Repo.get!(VirtualStage.Transit.Trip, trip.id).status == :closed

    render_click(view, "cancel_stage", %{"id" => trip.id})
    assert Repo.get!(VirtualStage.Transit.Trip, trip.id).status == :cancelled
    assert Repo.get!(VirtualStage.Transit.Booking, booking.id).status == :cancelled

    assert Decimal.equal?(
             Repo.get!(VirtualStage.Accounts.User, traveler.id).wallet_balance_kes,
             Decimal.new("500.00")
           )
  end

  test "the driver can edit a stage from the dashboard", %{
    conn: conn,
    driver: driver,
    trip: trip
  } do
    # Remove the seeded pending booking so the stage is editable.
    Repo.delete_all(from(b in VirtualStage.Transit.Booking, where: b.trip_id == ^trip.id))

    {:ok, view, html} = live(sign_in(conn, driver), "/driver/trips/#{trip.id}/edit")
    assert html =~ "Edit virtual stage"
    assert has_element?(view, "#trip-form")

    assert {:error, {:live_redirect, %{to: "/driver"}}} =
             view
             |> form("#trip-form", %{
               fuel_share: "210",
               departure_time:
                 DateTime.add(DateTime.utc_now(), 172_800, :second)
                 |> Calendar.strftime("%Y-%m-%dT%H:%M")
             })
             |> render_submit()

    assert Repo.get!(VirtualStage.Transit.Trip, trip.id).fuel_share_price_kes ==
             Decimal.new("210.00")
  end

  test "published stage cards are collapsed and completed stages sit at the bottom", %{
    conn: conn
  } do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    first = Fixtures.trip!(driver, vehicle, %{origin_name: "Ruiru Stage"})
    second = Fixtures.trip!(driver, vehicle, %{origin_name: "Juja Stage"})

    old_completed = Fixtures.trip!(driver, vehicle, %{origin_name: "Karen Stage"})
    new_completed = Fixtures.trip!(driver, vehicle, %{origin_name: "Rongai Stage"})

    {:ok, _} = Repo.update(Ecto.Changeset.change(old_completed, status: :completed))
    {:ok, _} = Repo.update(Ecto.Changeset.change(new_completed, status: :completed))

    {:ok, view, html} = live(sign_in(conn, driver), "/driver")

    assert has_element?(view, "#stage-card-#{old_completed.id} details:not([open])")
    assert has_element?(view, "#stage-card-#{new_completed.id} details:not([open])")

    active_index = :binary.match(html, "stage-card-#{first.id}") |> elem(0)
    completed_index = :binary.match(html, "Completed stages") |> elem(0)

    assert active_index < completed_index
    assert html =~ "Completed stages"

    first_active_index = :binary.match(html, "stage-card-#{first.id}") |> elem(0)
    second_active_index = :binary.match(html, "stage-card-#{second.id}") |> elem(0)
    old_completed_index = :binary.match(html, "stage-card-#{old_completed.id}") |> elem(0)
    new_completed_index = :binary.match(html, "stage-card-#{new_completed.id}") |> elem(0)

    assert second_active_index < first_active_index
    assert new_completed_index < old_completed_index
  end

  test "the create-trip page shows the AI fuel advisor and publishes a stage",
       %{conn: conn, driver: driver} do
    {:ok, view, html} = live(sign_in(conn, driver), "/driver/create")

    assert html =~ "Open a virtual stage"
    assert has_element?(view, "#trip-form")

    assert has_element?(view, "nav[data-role='driver']")

    assert has_element?(
             view,
             "nav[data-role='driver'] a[data-nav-screen='stage'][aria-current='page']"
           )

    refute has_element?(view, "nav[data-role='traveler']")

    # assign_async advisor arrives after the first paint
    html = render_async(view)
    assert html =~ "AI fuel advisor"

    # The advisor card is collapsed by default and auto-expands after 5s.
    assert has_element?(view, "details#ai-fuel-advisor")
    refute has_element?(view, "details#ai-fuel-advisor[open]")
    assert has_element?(view, "details#ai-fuel-advisor[phx-hook]")
    assert html =~ "AdvisorAutoExpand"

    html =
      view
      |> form("#trip-form", %{
        departure_time:
          DateTime.add(DateTime.utc_now(), 86_400, :second) |> Calendar.strftime("%Y-%m-%dT%H:%M"),
        fuel_share: "180"
      })
      |> render_submit()

    assert html =~ "Stage saved"
    render_click(view, "activate_stage", %{"source" => "wallet"})
    assert render(view) =~ "Stage is live"
    assert render(view) =~ "AI WhatsApp copy"

    assert Repo.aggregate(
             from(t in VirtualStage.Transit.Trip, where: t.driver_id == ^driver.id),
             :count
           ) == 2
  end
end
