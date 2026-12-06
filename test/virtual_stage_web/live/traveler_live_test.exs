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
    # Every marketplace car card carries its real, DB-backed CO₂ footprint.
    assert html =~ "🌱"
    assert html =~ "0.0 kg CO₂"

    assert has_element?(view, "nav[data-role='traveler']")
    assert has_element?(view, "nav[data-role='traveler'] a[data-nav-screen='explore']")
    refute has_element?(view, "nav[data-role='driver']")
  end

  test "marketplace cards show real carbon saved by the car",
       %{conn: conn, traveler: traveler, trip: trip} do
    {:ok, {:pending_driver, booking}} =
      VirtualStage.Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    Repo.update_all(
      from(b in VirtualStage.Transit.Booking, where: b.id == ^booking.id),
      set: [status: :completed, co2_saved_kg: Decimal.new("4.20")]
    )

    {:ok, _view, html} = live(sign_in(conn, traveler), "/explore")

    assert html =~ "4.2 kg CO₂"
    assert html =~ "from 1 shared ride"
  end

  test "matching opens the seat map and booking creates a pending driver booking",
       %{conn: conn, traveler: traveler, trip: trip} do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    html = render_click(view, "match")
    assert html =~ "Pick your seat"
    assert html =~ "Confirm and book"
    refute has_element?(view, "nav[data-role='traveler']")

    render_click(view, "select_seat", %{"seat" => "front_left"})
    assert render(view) =~ "1 seat(s) selected"

    html = render_click(view, "confirm_seats")
    assert html =~ "Pay your booking fee"
    assert html =~ "Total due now"
    assert has_element?(view, "#stage-fee-payment")
    assert html =~ "Choose how to pay"
    assert has_element?(view, "button[phx-value-method='mpesa']")
    assert has_element?(view, "button[phx-value-method='wallet']")

    assert {:error, {:live_redirect, %{to: "/rides/" <> _}}} =
             render_click(view, "pay_stage_fee", %{"source" => "wallet"})

    booking = Repo.one!(from b in VirtualStage.Transit.Booking, where: b.trip_id == ^trip.id)
    assert booking.status == :pending_driver
    assert booking.traveler_id == traveler.id
  end

  test "the bottom nav returns after closing the seat picker", %{
    conn: conn,
    traveler: traveler
  } do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    render_click(view, "match")
    refute has_element?(view, "nav[data-role='traveler']")

    render_click(view, "close_seat_selector")
    assert has_element?(view, "nav[data-role='traveler']")
  end

  test "a traveler can edit the M-Pesa number for the STK push", %{
    conn: conn,
    traveler: traveler,
    trip: trip
  } do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    render_click(view, "match")
    render_click(view, "select_seat", %{"seat" => "front_left"})
    render_click(view, "confirm_seats")

    render_click(view, "select_payment_method", %{"method" => "mpesa"})

    # Defaults to the traveler's own number, but can be changed to a payer.
    assert has_element?(view, "#mpesa-phone-form #mpesa-phone")
    render_change(view, "payment_phone", %{"mpesa_phone" => "+254 711 000 999"})

    assert {:error, {:live_redirect, %{to: "/rides/" <> _}}} =
             view
             |> element("button[phx-value-source='mpesa']")
             |> render_click()

    booking = Repo.one!(from b in VirtualStage.Transit.Booking, where: b.trip_id == ^trip.id)
    assert booking.payment_phone == "+254711000999"
    assert booking.payment_source == :mpesa_stk
  end

  test "clicking Lipa Na M-Pesa goes to the ride screen",
       %{conn: conn, traveler: traveler, trip: trip} do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    render_click(view, "match")
    render_click(view, "select_seat", %{"seat" => "front_left"})
    render_click(view, "confirm_seats")

    assert {:error, {:live_redirect, %{to: "/rides/" <> _}}} =
             view
             |> element("#pay-stage-fee-button")
             |> render_click()
  end

  test "wallet and Vroom coins stay available with zero balance",
       %{conn: conn, trip: trip} do
    traveler =
      Fixtures.user!(%{
        full_name: "Broke Rider",
        wallet_balance_kes: Decimal.new("0.00"),
        free_traveler_credits: 0
      })

    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    render_click(view, "match")
    render_click(view, "select_seat", %{"seat" => "front_left"})
    render_click(view, "confirm_seats")

    assert has_element?(view, "#payment-method-coins")
    assert has_element?(view, "#payment-method-wallet")
    assert has_element?(view, "#payment-method-mpesa")

    render_click(view, "select_payment_method", %{"method" => "wallet"})
    render_click(view, "pay_stage_fee", %{"source" => "wallet"})

    assert has_element?(view, "#wallet-topup-modal")
  end

  test "M-Pesa is the default even when the traveler has coins and wallet balance",
       %{conn: conn, trip: trip} do
    traveler =
      Fixtures.user!(%{
        full_name: "Loaded Rider",
        wallet_balance_kes: Decimal.new("500.00"),
        free_traveler_credits: 3
      })

    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    render_click(view, "match")
    render_click(view, "select_seat", %{"seat" => "front_left"})
    render_click(view, "confirm_seats")

    assert render(view) =~ "Lipa Na M-Pesa"
    assert has_element?(view, "#payment-method-coins")
    assert has_element?(view, "#payment-method-wallet")

    # Coins can still be chosen explicitly.
    render_click(view, "select_payment_method", %{"method" => "free_credit"})
    assert has_element?(view, "#payment-method-coins")
  end

  test "the bottom navigation uses single-tap links", %{conn: conn, traveler: traveler} do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    assert has_element?(view, "a[data-nav-screen='explore'][href='/explore']")
    assert has_element?(view, "a[data-nav-screen='ride'][href='/ride']")
    assert has_element?(view, "a[data-nav-screen='wallet'][href='/wallet']")
    refute has_element?(view, "button[phx-value-screen='wallet']")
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

  test "swipe cards show the car's CO₂ footprint", %{
    conn: conn,
    traveler: traveler,
    trip: trip
  } do
    {:ok, view, html} = live(sign_in(conn, traveler), "/explore")

    assert has_element?(view, "#trip-card-#{trip.id}")
    assert html =~ "🌱"
    assert html =~ "0.0 kg CO₂"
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

  test "date and seats search options expand, choose and auto-collapse", %{
    conn: conn,
    traveler: traveler
  } do
    {:ok, view, _html} = live(sign_in(conn, traveler), "/explore")

    assert has_element?(view, "#search-options-toggle")
    refute has_element?(view, "#search-options")
    assert render(element(view, "#search-options-toggle")) =~ "Tomorrow"

    render_click(view, "toggle_search_options")
    assert has_element?(view, "#search-options")
    assert has_element?(view, "button[phx-value-date='today']")

    # Picking a date keeps the panel open for the seat choice.
    render_click(view, "set_date", %{"date" => "today"})
    assert has_element?(view, "#search-options")

    # Choosing a seat closes the panel automatically.
    render_click(view, "set_passengers", %{"count" => "2"})
    refute has_element?(view, "#search-options")
    assert render(element(view, "#search-options-toggle")) =~ "Today · 2 seats"

    # The + option accepts a seat count above 3.
    render_click(view, "toggle_search_options")
    render_click(view, "open_custom_seats")
    assert has_element?(view, "#custom-seats-form")

    view
    |> form("#custom-seats-form", passengers: "4")
    |> render_submit()

    refute has_element?(view, "#search-options")
    assert render(element(view, "#search-options-toggle")) =~ "4 seats"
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
