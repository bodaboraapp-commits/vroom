defmodule VirtualStageWeb.RoleScopeTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.Fixtures

  defp sign_in(conn, user, role) do
    Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => role})
  end

  test "a rider cannot open the driver console", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    assert {:error, {:redirect, %{to: "/explore"}}} =
             live(sign_in(conn, user, "traveler"), "/driver")
  end

  test "a rider cannot open the driver dashboard's create flow", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    assert {:error, {:redirect, %{to: "/explore"}}} =
             live(sign_in(conn, user, "traveler"), "/driver/create")
  end

  test "a driver cannot open the rider swipe deck", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()

    assert {:error, {:redirect, %{to: "/driver"}}} =
             live(sign_in(conn, driver, "driver"), "/explore")
  end

  test "a driver cannot open another rider's ride screen", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()

    assert {:error, {:redirect, %{to: "/driver"}}} =
             live(sign_in(conn, driver, "driver"), "/rides/00000000-0000-0000-0000-000000000000")
  end

  test "no chosen view sends the commuter to the chooser", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    assert {:error, {:redirect, %{to: "/choose-role"}}} =
             live(sign_in(conn, user, nil), "/explore")
  end

  test "riders still open the rider modules", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    assert {:ok, _view, html} = live(sign_in(conn, user, "traveler"), "/explore")
    assert html =~ "Find your stage"
  end

  test "admins can operate both sides of the split", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Virtual Stage Admin", role: :admin})

    assert {:ok, _view, _html} = live(sign_in(conn, admin, nil), "/explore")
    assert {:ok, _view, _html} = live(sign_in(conn, admin, nil), "/driver")
  end
end
