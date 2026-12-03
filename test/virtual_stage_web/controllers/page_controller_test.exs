defmodule VirtualStageWeb.PageControllerTest do
  use VirtualStageWeb.ConnCase

  alias VirtualStage.Fixtures

  test "GET / renders the marketing landing page for visitors", %{conn: conn} do
    conn = get(conn, ~p"/")
    html = html_response(conn, 200)

    assert html =~ "Share the road."
    assert html =~ "Split the fare."
    assert html =~ "How it works"
    assert html =~ "Nineteen named stages"
    assert html =~ "Routes"
    refute html =~ ">Corridors<"
    assert html =~ "Trust &amp; safety"
    assert html =~ "Eight AI features"
    assert html =~ "Flat stage fees"
    assert html =~ "Install the app"
    assert html =~ "data-install-bar"
    assert html =~ "Install Vroom"
    assert html =~ "M12 23C12 11 25 7 35 16"
    assert html =~ "data-dismiss"
    assert html =~ "Questions commuters actually ask"
    assert html =~ "Your stage is waiting"
    assert html =~ "Continue with phone"
    assert html =~ "support@virtualstage.co.ke"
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
end
