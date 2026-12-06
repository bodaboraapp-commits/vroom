defmodule VirtualStageWeb.RoleLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.Fixtures

  defp sign_in(conn, user) do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id})
  end

  defp complete_user(attrs \\ %{}) do
    Fixtures.user!(
      Map.merge(
        %{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]},
        attrs
      )
    )
  end

  test "the role chooser renders both views", %{conn: conn} do
    user = complete_user()
    {:ok, view, html} = live(sign_in(conn, user), "/choose-role")

    assert html =~ "How are you travelling today?"
    assert has_element?(view, "#choose-traveler")
    assert has_element?(view, "#choose-driver")
    assert html =~ "Continue as rider"
    assert html =~ "Finish driver setup" or html =~ "Verify my identity"
  end

  test "an unverified commuter sees the rider card first", %{conn: conn} do
    user = complete_user(%{kyc_status: :unverified})
    {:ok, _view, html} = live(sign_in(conn, user), "/choose-role")

    {rider_pos, _} = :binary.match(html, "choose-traveler")
    {driver_pos, _} = :binary.match(html, "choose-driver")
    assert rider_pos < driver_pos
  end

  test "a verified driver sees the driver card first", %{conn: conn} do
    driver = complete_user(%{kyc_status: :verified})
    {:ok, _view, html} = live(sign_in(conn, driver), "/choose-role")

    {rider_pos, _} = :binary.match(html, "choose-traveler")
    {driver_pos, _} = :binary.match(html, "choose-driver")
    assert driver_pos < rider_pos
  end

  test "choosing the rider view goes through the session controller", %{conn: conn} do
    user = complete_user()
    {:ok, view, _html} = live(sign_in(conn, user), "/choose-role")

    assert {:error, {:redirect, %{to: "/auth/role?role=traveler"}}} =
             render_click(view, "choose_traveler")
  end

  test "an admin lands on the role chooser with a way back to the console", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Vroom Admin", role: :admin})
    {:ok, view, html} = live(sign_in(conn, admin), "/choose-role")

    assert html =~ "Admin mode"
    assert has_element?(view, "a[href='/auth/role?role=admin']")
    assert has_element?(view, "#choose-traveler")
    assert has_element?(view, "#choose-driver")
  end

  test "choosing the driver view goes through the session controller", %{conn: conn} do
    user = complete_user()
    {:ok, view, _html} = live(sign_in(conn, user), "/choose-role")

    assert {:error, {:redirect, %{to: "/auth/role?role=driver"}}} =
             render_click(view, "choose_driver")
  end
end
