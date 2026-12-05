defmodule VirtualStageWeb.DesktopLayoutTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.Fixtures

  setup do
    Fixtures.settings!()
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", gender: :female})
    %{user: user}
  end

  defp sign_in(conn, user, role \\ "traveler") do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => role})
  end

  test "signed-in screens render the desktop app shell alongside the mobile chrome", %{
    conn: conn,
    user: user
  } do
    {:ok, _view, html} = live(sign_in(conn, user), "/wallet")

    # Desktop chrome: persistent navigation + top bar, scoped to the rider view.
    assert html =~ "desktop-app"
    assert html =~ "Find a stage"
    refute html =~ "Driver dashboard"
    refute html =~ "Offer a seat"
    assert html =~ "Sign out"
    assert html =~ "Wanjiku Kamau"

    # The original mobile navigation is still in the markup; CSS hides it on lg.
    assert html =~ "app-mobile-nav"
    assert html =~ "Your stage balance"
  end

  test "a driver sees the driver modules and no rider navigation", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()
    {:ok, _view, html} = live(sign_in(conn, driver, "driver"), "/driver")

    assert html =~ "Driver dashboard"
    assert html =~ "Offer a seat"
    refute html =~ "Find a stage"
  end

  test "a rider-only account cannot switch into driver view", %{conn: conn, user: user} do
    {:ok, _view, html} = live(sign_in(conn, user), "/wallet")

    refute html =~ "Switch to driver view"
  end

  test "a registered driver can switch between rider and driver views", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()

    {:ok, _view, html} = live(sign_in(conn, driver, "traveler"), "/wallet")

    assert html =~ "Switch to driver view"
  end

  test "the login screen is a split layout on desktop", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/login")

    assert html =~ "Split the fuel"
    assert html =~ "Smile ID selfie verification"
    assert html =~ "lg:grid-cols-[1.08fr_1fr]"
  end

  test "the public landing page is a full-width desktop marketing page", %{conn: conn} do
    html = conn |> get(~p"/") |> html_response(200)

    assert html =~ "Share the road"
    assert html =~ "Commuter together"
    assert html =~ "lg:grid-cols-[1.05fr_0.95fr]"

    # The landing page is a proper long-form marketing page, not just the app shell.
    for section <- [
          "How it works",
          "Nineteen named stages",
          "Trust &amp; safety",
          "Helpful automation that quietly makes the commute smoother.",
          "One small fee. No hidden cuts.",
          "Install the app",
          "Questions commuters actually ask",
          "Your stage is waiting"
        ] do
      assert html =~ section
    end
  end
end
