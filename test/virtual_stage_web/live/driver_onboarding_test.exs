defmodule VirtualStageWeb.DriverOnboardingTest do
  use VirtualStageWeb.ConnCase

  import Phoenix.LiveViewTest

  alias VirtualStage.Fixtures

  defp sign_in_driver(conn, user) do
    conn
    |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "driver"})
  end

  test "saving an incomplete profile resumes at the real next driver step", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "New commuter",
        vibe_tags: [],
        kyc_status: :verified,
        pochi_phone_number: "+254712999888"
      })

    _vehicle = Fixtures.vehicle!(driver)

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/onboarding?role=driver")

    assert has_element?(view, "#profile-form")

    render_click(view, "toggle_vibe", %{"vibe" => "Chatty"})

    view
    |> form("#profile-form", %{
      profile: %{"full_name" => "New Driver", "gender" => "male", "avatar_url" => ""}
    })
    |> render_submit()

    assert_redirect(view, "/driver")
  end

  test "an otherwise complete driver is sent to verification", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "Unverified Driver",
        vibe_tags: ["Chatty"],
        kyc_status: :unverified,
        pochi_phone_number: "+254712999777"
      })

    _vehicle = Fixtures.vehicle!(driver)

    assert {:error, {:live_redirect, %{to: "/verify?next=driver"}}} =
             live(sign_in_driver(conn, driver), "/onboarding?role=driver")
  end

  test "a driver without a car gets the vehicle step", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "No Car Driver",
        vibe_tags: ["Chatty"],
        kyc_status: :verified,
        pochi_phone_number: "+254712999666"
      })

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/onboarding?role=driver")

    assert has_element?(view, "#vehicle-form")
  end
end
