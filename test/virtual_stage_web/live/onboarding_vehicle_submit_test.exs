defmodule VirtualStageWeb.OnboardingVehicleSubmitTest do
  use VirtualStageWeb.ConnCase

  import Phoenix.LiveViewTest

  alias VirtualStage.{Fixtures, Repo}
  alias VirtualStage.Transit.Vehicle

  defp sign_in_driver(conn, user) do
    conn
    |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "driver"})
  end

  test "saving a vehicle from the onboarding form persists it and advances", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "New Driver",
        vibe_tags: ["Chatty"],
        kyc_status: :verified,
        pochi_phone_number: nil
      })

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/onboarding?role=driver")

    assert has_element?(view, "#vehicle-form")

    view
    |> form("#vehicle-form", %{
      vehicle: %{
        make_model: "Toyota Axio",
        color: "Silver",
        license_plate: "KDA 123X",
        car_photo_url: "/images/logo.svg",
        max_seats: "4"
      }
    })
    |> render_submit()

    # A saved vehicle moves the driver on to the Pochi step.
    assert has_element?(view, "#pochi-form")

    vehicle = Repo.get_by!(Vehicle, driver_id: driver.id)
    assert vehicle.make_model == "Toyota Axio"
    assert vehicle.license_plate == "KDA 123X"
    assert vehicle.max_seats == 4
  end
end
