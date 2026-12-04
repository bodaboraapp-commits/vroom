defmodule VirtualStageWeb.PageControllerTest do
  use VirtualStageWeb.ConnCase

  alias VirtualStage.{Cms, Fixtures}

  test "GET / renders the marketing landing page for visitors", %{conn: conn} do
    conn = get(conn, ~p"/")
    html = html_response(conn, 200)

    assert html =~ "Share the road."
    assert html =~ "Split the fare."
    assert html =~ "How it works"
    assert html =~ "Nineteen named stages"
    assert html =~ "Routes"
    refute html =~ ">Corridors<"
    assert html =~ "Carbon &amp; climate"
    assert html =~ "Every shared seat is a small climate win."
    assert html =~ "CO₂ avoided"
    assert html =~ "Solo cars removed"
    assert html =~ "Fuel saved"
    assert html =~ "Karura tree eq."
    assert html =~ "metric tons"
    assert html =~ "0.18"
    assert html =~ "Trust &amp; safety"
    assert html =~ "Helpful automation that quietly makes the commute smoother."
    assert html =~ "One small fee. No hidden cuts."
    assert html =~ "Install the app"
    assert html =~ "data-install-bar"
    assert html =~ "Install Vroom"
    assert html =~ "M50 34C38 6 5 8 5 34"
    assert html =~ "data-dismiss"
    assert html =~ "Questions commuters actually ask"
    assert html =~ "Your stage is waiting"
    assert html =~ "Continue with phone"
    assert html =~ "hi@vroom.com"
    assert html =~ ~s(href="/investors")

    assert html =~
             "A high-trust commuter platform for splitting fuel fees on the routes you already use. Verified drivers, a 4-digit handshake and zero-escrow Lipa na Pochi payments direct to the driver."
  end

  test "contact form stores a message and redirects back to the page", %{conn: conn} do
    conn =
      post(conn, ~p"/contact", %{
        "contact" => %{
          "name" => "Wanjiku Kamau",
          "contact" => "wanjiku@example.com",
          "message" => "Please add a route from Karen to Westlands."
        }
      })

    assert redirected_to(conn) == "/about#contact"
    assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "Thanks"
    assert VirtualStage.Repo.aggregate(VirtualStage.Contact.Message, :count) == 1
  end

  test "contact form rejects an incomplete message", %{conn: conn} do
    conn =
      post(conn, ~p"/contact", %{
        "contact" => %{"name" => "A", "contact" => "x", "message" => "Hi"}
      })

    assert redirected_to(conn) == "/about#contact"
    assert Phoenix.Flash.get(conn.assigns.flash, :error)
    assert VirtualStage.Repo.aggregate(VirtualStage.Contact.Message, :count) == 0
  end

  test "GET legal and community pages render their content", %{conn: conn} do
    for {path, heading} <- [
          {"/terms", "The simple rules for using Vroom."},
          {"/privacy", "Your data, explained simply."},
          {"/community", "How we share the road, together."}
        ] do
      html = conn |> get(path) |> html_response(200)
      assert html =~ heading
      assert html =~ "Last updated"
      assert html =~ "hi@vroom.com"
    end
  end

  test "GET /about renders the company page", %{conn: conn} do
    conn = get(conn, ~p"/about")
    html = html_response(conn, 200)

    assert html =~ "We are making the daily commute simpler and safer."
    assert html =~ "Built from the stage, not from a boardroom."
    assert html =~ "Small team. One shared commute."
    assert html =~ "Chief Vision Officer"
    assert html =~ "Chief Technology &amp; AI Officer"
    assert html =~ "Chief Operation &amp; Marketing"
    assert html =~ "Chief People"
    assert html =~ "WanCom Engineering Sol"
  end

  test "GET /investors renders the investor briefing", %{conn: conn} do
    conn = get(conn, ~p"/investors")
    html = html_response(conn, 200)

    assert html =~ "The commuter network Nairobi already uses"
    assert html =~ "Request the investor deck"
    assert html =~ "Unit economics"
    assert html =~ "The model on one page."
    assert html =~ "Platform funnel"
    assert html =~ "Market sizing"
    assert html =~ "Indicative use of funds"
    assert html =~ "WanCom Engineering Sol"
    assert html =~ "hi@vroom.com"
  end

  test "GET / renders the CMS-managed landing copy", %{conn: conn} do
    alias VirtualStage.Cms

    assert {:ok, _} =
             Cms.update_contents(%{
               "tagline" => "Ride together",
               "hero_headline_1" => "Move together.",
               "announcement" => "New corridors added this week."
             })

    conn = get(conn, ~p"/")
    html = html_response(conn, 200)

    assert html =~ "Ride together"
    assert html =~ "Move together."
    assert html =~ "New corridors added this week."
  end

  test "GET / renders the landing page for signed-in commuters instead of redirecting", %{
    conn: conn
  } do
    user =
      Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "traveler"})
      |> get(~p"/")

    html = html_response(conn, 200)
    assert html =~ "Share the road."
    assert html =~ "Dashboard"
    assert html =~ ~s(href="/explore")
    assert html =~ "Wanjiku"
    refute html =~ "Continue with phone"
  end

  test "GET / dashboard CTA routes role-less signed-in commuters to the chooser", %{
    conn: conn
  } do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => user.id})
      |> get(~p"/")

    html = html_response(conn, 200)
    assert html =~ "Dashboard"
    assert html =~ ~s(href="/choose-role")
  end

  test "the public site uses the admin brand name and colour scheme", %{conn: conn} do
    {:ok, _} =
      Cms.update_contents(%{
        "app_name" => "Komiuta",
        "tagline" => "Move together",
        "colour_scheme" => "emerald"
      })

    conn = get(conn, ~p"/")
    html = html_response(conn, 200)

    assert html =~ "Komiuta"
    assert html =~ "Move together"
    assert html =~ "--color-brand-cyan: #059669"
    assert html =~ "KOMIUTA"
  end
end
