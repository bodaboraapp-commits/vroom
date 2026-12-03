defmodule VirtualStageWeb.SettingsLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.Fixtures

  defp sign_in(conn, user, role \\ "traveler") do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => role})
  end

  test "profile header shows the eco badge once CO2 has been saved", %{conn: conn} do
    user =
      Fixtures.user!(%{
        full_name: "Wanjiku Kamau",
        total_co2_saved_kg: Decimal.new("22.00"),
        total_shared_rides: 3
      })

    {:ok, view, html} = live(sign_in(conn, user), "/settings")

    assert has_element?(view, "#settings-profile-form")
    assert html =~ "kg CO₂ saved"
    assert html =~ "22.0"
  end

  test "no badge is rendered for a brand new commuter", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "New Commuter"})
    {:ok, _view, html} = live(sign_in(conn, user), "/settings")

    refute html =~ "kg CO₂ saved"
  end

  test "traveller settings hide the driver vehicle section", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau"})

    {:ok, view, html} = live(sign_in(conn, user, "traveler"), "/settings")

    refute has_element?(view, "#settings-vehicle-form")
    refute html =~ "Save vehicle"
    assert has_element?(view, "a[href='/auth/role?role=driver']")
  end

  test "driver settings keep the vehicle section", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()

    {:ok, view, _html} = live(sign_in(conn, driver, "driver"), "/settings")

    assert has_element?(view, "#settings-vehicle-form")
    assert render(view) =~ "Save vehicle"
  end
end
