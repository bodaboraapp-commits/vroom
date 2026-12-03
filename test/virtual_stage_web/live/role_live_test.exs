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

  test "choosing the rider view goes through the session controller", %{conn: conn} do
    user = complete_user()
    {:ok, view, _html} = live(sign_in(conn, user), "/choose-role")

    assert {:error, {:redirect, %{to: "/auth/role?role=traveler"}}} =
             render_click(view, "choose_traveler")
  end

  test "an admin lands on the role chooser with a way back to the console", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Virtual Stage Admin", role: :admin})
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
