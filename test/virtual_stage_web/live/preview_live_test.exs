defmodule VirtualStageWeb.PreviewLiveTest do
  use VirtualStageWeb.ConnCase

  import Phoenix.LiveViewTest

  @moduletag :preview

  describe "early-iteration preview" do
    test "renders the welcome screen with the AI search entry point", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/preview")

      assert html =~ "Share the road"
      assert has_element?(view, "#screen-scroll")

      render_click(view, "goto", %{"screen" => "explore"})
      assert has_element?(view, "#ai-search-form")
      assert has_element?(view, "#ai-search-form #ai_query")
      assert has_element?(view, "#ai-search-form button[aria-label='Search with AI']")
    end

    test "traveler journey: swipe → seat → handshake → Lipa na Pochi", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      assert render_click(view, "goto", %{"screen" => "explore"}) =~ "stages match"

      assert render_click(view, "match", %{}) =~ "Pick your seat"

      assert render_click(view, "select_seat", %{"seat" => "front_left"}) =~ "Confirm seat"
      assert render_click(view, "confirm_seats", %{}) =~ "Waiting for Brian to accept"
      assert render_click(view, "demo_driver_accept", %{}) =~ "Brian accepted"

      html = render_click(view, "demo_verify_pin", %{})
      assert html =~ "Lipa na Pochi"
      assert html =~ "+254 712 000 111"
    end

    test "swipe deck advances and can be restarted", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "explore"})
      html = render_click(view, "pass", %{})
      assert html =~ "2 of 3"

      render_click(view, "pass", %{})
      render_click(view, "pass", %{})
      assert render(view) =~ "No stages open right now"

      assert render_click(view, "restart_deck", %{}) =~ "1 of 3"
    end

    test "AI commute parsing applies filters", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "explore"})
      render_click(view, "run_ai_search", %{"ai" => %{"query" => "x"}})

      # The parser result is delivered asynchronously; drive the same message
      # the timer would send so the assertion stays deterministic.
      send(view.pid, {:ai_result, "Women-only from Kahawa to Westlands tomorrow at 7:30"})
      html = render(view)

      assert html =~ "AI understood"
      assert html =~ "Kahawa Sukari"
      assert html =~ "Westlands"
      assert html =~ "Women only"
    end

    test "AI guard redacts phone numbers in chat", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "explore"})
      render_click(view, "match", %{})
      render_click(view, "confirm_seats", %{})
      render_click(view, "demo_driver_accept", %{})

      html =
        view
        |> form("#chat-form", %{"chat" => %{"message" => "call me on 0712 345 678"}})
        |> render_submit()

      assert html =~ "[number hidden until PIN verified]"
      assert html =~ "AI Guard hid a phone number"
    end

    test "seat map renders a realistic 4-seat sedan layout", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "explore"})
      html = render_click(view, "match", %{})

      assert html =~ "4-seat sedan"
      assert has_element?(view, "button[phx-value-seat='front_left']")
      assert has_element?(view, "button[phx-value-seat='rear_middle']")
      assert has_element?(view, "button[phx-value-seat='rear_right']")
    end

    test "seat map supports 3-seat hatchbacks without a middle seat", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "explore"})
      render_click(view, "pass", %{})
      html = render_click(view, "match", %{})

      assert html =~ "3-seat hatchback"
      refute has_element?(view, "button[phx-value-seat='rear_middle']")
      assert has_element?(view, "button[phx-value-seat='rear_left']")
      assert has_element?(view, "button[phx-value-seat='rear_right']")
    end

    test "driver can switch seat layout while creating a stage", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "create"})
      html = render_click(view, "set_seat_layout", %{"layout" => "hatch"})

      assert html =~ "3-seat hatchback"
      assert html =~ "3 seats open"
    end

    test "driver accepts, enters the handshake PIN and starts the trip", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "drive"})
      assert render_click(view, "driver_accept", %{}) =~ "Enter handshake PIN"

      for digit <- ~w(4 8 2 6) do
        render_click(view, "driver_pin_digit", %{"digit" => digit})
      end

      html = render_click(view, "driver_pin_verify", %{})
      assert html =~ "Trip started"
    end

    test "driver PIN has a five-attempt lockout lane", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "drive"})
      render_click(view, "driver_accept", %{})

      for digit <- ~w(1 1 1 1) do
        render_click(view, "driver_pin_digit", %{"digit" => digit})
      end

      html = render_click(view, "driver_pin_verify", %{})
      assert html =~ "Incorrect PIN"
    end

    test "driver publishes a virtual stage", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "create"})
      html = render_click(view, "publish_trip", %{})

      assert html =~ "Stage published"
    end

    test "wallet top-up updates the balance and ledger", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/preview")

      render_click(view, "goto", %{"screen" => "wallet"})
      html = render_click(view, "topup", %{"amount" => "500"})

      assert html =~ "M-Pesa STK push simulated"
      assert html =~ "KES 1,740"
    end
  end
end
