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

    render_submit(view, "save_profile", %{
      "profile" => %{"full_name" => "New Driver", "gender" => "male"}
    })

    assert_redirect(view, "/driver")
  end

  test "saves an uploaded passport/profile photo", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "New commuter",
        vibe_tags: [],
        kyc_status: :verified,
        pochi_phone_number: "+254712999555"
      })

    _vehicle = Fixtures.vehicle!(driver)

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/onboarding?role=driver")

    upload =
      file_input(view, "#profile-form", :avatar, [
        %{
          name: "passport.png",
          content:
            Base.decode64!(
              "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
            ),
          type: "image/png"
        }
      ])

    render_upload(upload, "passport.png")
    render_click(view, "toggle_vibe", %{"vibe" => "Chatty"})

    view
    |> form("#profile-form", %{
      profile: %{"full_name" => "Photo Driver", "gender" => "male"}
    })
    |> render_submit()

    assert_redirect(view, "/driver")

    saved = VirtualStage.Repo.get!(VirtualStage.Accounts.User, driver.id)
    assert is_binary(saved.avatar_data)
    assert saved.avatar_content_type == "image/png"
    assert saved.avatar_url =~ "/avatars/#{driver.id}"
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

    assert {:error, {:live_redirect, %{to: "/driver/verify"}}} =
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

  test "driver setup saves the default fuel share per seat with the vehicle", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "Fuel Driver",
        vibe_tags: ["Chatty"],
        kyc_status: :verified,
        pochi_phone_number: "+254712999444"
      })

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/onboarding?role=driver")

    upload =
      file_input(view, "#vehicle-form", :vehicle_photo, [
        %{
          name: "fuel-car.png",
          content:
            Base.decode64!(
              "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
            ),
          type: "image/png"
        }
      ])

    render_upload(upload, "fuel-car.png")

    view
    |> form("#vehicle-form", %{
      vehicle: %{
        make_model: "Toyota Axio",
        color: "Silver",
        license_plate: "KDB 456Y",
        max_seats: "3",
        default_fuel_share_kes: "180"
      }
    })
    |> render_submit()

    vehicle = VirtualStage.Transit.get_vehicle_for(driver)
    assert vehicle
    assert Decimal.equal?(vehicle.default_fuel_share_kes, Decimal.new("180.00"))
    assert vehicle.max_seats == 3
  end
end
