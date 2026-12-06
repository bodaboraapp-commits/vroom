defmodule VirtualStageWeb.OnboardingVehicleSubmitTest do
  use VirtualStageWeb.ConnCase

  import Phoenix.LiveViewTest

  alias VirtualStage.{Fixtures, Repo}
  alias VirtualStage.Transit.Vehicle

  defp sign_in_driver(conn, user) do
    conn
    |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "driver"})
  end

  test "uploads a car photo and serves it from the vehicle photo route", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "Photo Driver",
        vibe_tags: ["Chatty"],
        kyc_status: :verified,
        pochi_phone_number: nil
      })

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/onboarding?role=driver")

    upload =
      file_input(view, "#vehicle-form", :vehicle_photo, [
        %{
          name: "car.png",
          content:
            Base.decode64!(
              "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
            ),
          type: "image/png"
        }
      ])

    render_upload(upload, "car.png")

    view
    |> form("#vehicle-form", %{
      vehicle: %{
        make_model: "Toyota Fielder",
        color: "White",
        license_plate: "KDB 456Y",
        max_seats: "4"
      }
    })
    |> render_submit()

    assert has_element?(view, "#pochi-form")

    vehicle = Repo.get_by!(Vehicle, driver_id: driver.id)
    assert is_binary(vehicle.car_photo_data)
    assert vehicle.car_photo_content_type == "image/png"
    assert vehicle.car_photo_url =~ "/vehicle-photo/#{vehicle.id}"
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

    upload =
      file_input(view, "#vehicle-form", :vehicle_photo, [
        %{
          name: "legacy.png",
          content:
            Base.decode64!(
              "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
            ),
          type: "image/png"
        }
      ])

    render_upload(upload, "legacy.png")

    view
    |> form("#vehicle-form", %{
      vehicle: %{
        make_model: "Toyota Axio",
        color: "Silver",
        license_plate: "KDA 123X",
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
