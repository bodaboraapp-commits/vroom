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
    assert html =~ "I&#39;m riding" or html =~ "I'm riding"
    assert html =~ "I&#39;m driving" or html =~ "I'm driving"
    assert html =~ "Continue as rider"
  end

  test "choosing the rider view opens the swipe deck", %{conn: conn} do
    user = complete_user()
    {:ok, view, _html} = live(sign_in(conn, user), "/choose-role")

    assert {:error, {:live_redirect, %{to: "/explore"}}} =
             render_click(view, "choose_traveler")
  end

  test "an incomplete profile is sent to traveller onboarding first", %{conn: conn} do
    user = Fixtures.user!()
    {:ok, view, _html} = live(sign_in(conn, user), "/choose-role")

    assert {:error, {:live_redirect, %{to: "/onboarding?role=traveler"}}} =
             render_click(view, "choose_traveler")
  end

  test "a driver without a vehicle is sent to driver setup", %{conn: conn} do
    user = complete_user(%{kyc_status: :verified})
    {:ok, view, _html} = live(sign_in(conn, user), "/choose-role")

    assert {:error, {:live_redirect, %{to: "/onboarding?role=driver"}}} =
             render_click(view, "choose_driver")
  end

  test "an unverified driver is sent to selfie verification", %{conn: conn} do
    user = complete_user(%{kyc_status: :unverified, pochi_phone_number: "+254799111222"})
    _vehicle = Fixtures.vehicle!(user)
    {:ok, view, _html} = live(sign_in(conn, user), "/choose-role")

    assert {:error, {:live_redirect, %{to: "/verify?next=driver"}}} =
             render_click(view, "choose_driver")
  end

  test "a fully set up driver opens the driver console", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()
    {:ok, view, _html} = live(sign_in(conn, driver), "/choose-role")

    assert {:error, {:live_redirect, %{to: "/driver"}}} =
             render_click(view, "choose_driver")
  end
end
