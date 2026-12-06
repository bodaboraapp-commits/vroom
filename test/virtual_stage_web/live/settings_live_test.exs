defmodule VirtualStageWeb.SettingsLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.{Accounts, Fixtures, Verifications}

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

  test "traveller settings hide driver-only modules", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau"})

    {:ok, view, html} = live(sign_in(conn, user, "traveler"), "/settings")

    refute has_element?(view, "#settings-vehicle-form")
    refute html =~ "Save vehicle"
    refute has_element?(view, "#settings-pochi")
    refute html =~ "Lipa na Pochi number"
    refute html =~ "App mode"
    assert has_element?(view, "a[href='/verify']")
  end

  test "driver settings keep the vehicle, Pochi and app-mode modules", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()

    {:ok, view, _html} = live(sign_in(conn, driver, "driver"), "/settings")

    assert has_element?(view, "#settings-vehicle-form")
    assert render(view) =~ "Save vehicle"
    assert has_element?(view, "#settings-pochi")
    assert has_element?(view, "a[href='/auth/role?role=traveler']")
  end

  test "driver profile and vehicle cards are collapsed by default", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()

    {:ok, view, _html} = live(sign_in(conn, driver, "driver"), "/settings")

    refute has_element?(view, "details#settings-profile-card[open]")
    refute has_element?(view, "details#settings-vehicle-card[open]")

    assert has_element?(view, "details#settings-profile-card summary")
    assert has_element?(view, "details#settings-vehicle-card summary")

    # Forms remain in the DOM and expand when the summary is activated.
    assert has_element?(view, "#settings-profile-form")
    assert has_element?(view, "#settings-vehicle-form")

    # The rider profile stays open.
    rider = Fixtures.user!(%{full_name: "Rider Settings"})
    {:ok, rider_view, _html} = live(sign_in(conn, rider, "traveler"), "/settings")
    assert has_element?(rider_view, "details#settings-profile-card[open]")
  end

  test "driver delete-verification-data card is collapsed by default", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()

    {:ok, view, _html} = live(sign_in(conn, driver, "driver"), "/settings")

    refute has_element?(view, "details#settings-delete-data-card[open]")
    assert has_element?(view, "details#settings-delete-data-card summary")

    # The delete action stays in the DOM and expands from the summary.
    assert has_element?(view, "#delete-verification-data")
  end

  test "a driver can delete their verification data and is sent back to verification", %{
    conn: conn
  } do
    %{driver: driver} = Fixtures.driver!()

    {:ok, view, html} = live(sign_in(conn, driver, "driver"), "/settings")

    assert html =~ "Delete verification data"
    render_click(view, "ask_delete_data")
    assert has_element?(view, "#confirm-delete-verification-data")

    assert {:error, {:live_redirect, %{to: "/driver/verify"}}} =
             render_click(view, "delete_verification_data")

    assert Accounts.get_user(driver.id).kyc_status == :unverified
    assert Verifications.latest_for_user(driver.id) == nil
  end

  test "profile name can be updated from settings", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Old Name"})

    {:ok, view, _html} = live(sign_in(conn, user, "traveler"), "/settings")

    html =
      view
      |> form("#settings-profile-form", profile: %{full_name: "New Commuter Name"})
      |> render_submit()

    assert html =~ "New Commuter Name"
    assert html =~ "Profile updated."

    assert VirtualStage.Repo.get!(VirtualStage.Accounts.User, user.id).full_name ==
             "New Commuter Name"
  end

  test "name can be edited inline from the profile header", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Old Name"})

    {:ok, view, _html} = live(sign_in(conn, user, "traveler"), "/settings")

    view |> element("#start-name-edit") |> render_click()

    html =
      view
      |> form("#name-edit-form", full_name: "Updated Name")
      |> render_submit()

    assert html =~ "Updated Name"
    assert html =~ "Name updated."
    assert VirtualStage.Repo.get!(VirtualStage.Accounts.User, user.id).full_name == "Updated Name"
  end
end
