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
    assert html =~ "Questions commuters actually ask"
    assert html =~ "Your stage is waiting"
    assert html =~ "Continue with phone"
    assert html =~ "support@virtualstage.co.ke"
  end

  test "GET / resumes the chosen view for signed-in commuters", %{conn: conn} do
    user =
      Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "traveler"})
      |> get(~p"/")

    assert redirected_to(conn) == "/explore"
  end

  test "GET / sends signed-in commuters without a view to the chooser", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => user.id})
      |> get(~p"/")

    assert redirected_to(conn) == "/choose-role"
  end
end
