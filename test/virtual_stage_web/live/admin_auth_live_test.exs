defmodule VirtualStageWeb.AdminAuthLiveTest do
  use VirtualStageWeb.ConnCase

  import Phoenix.LiveViewTest

  alias VirtualStage.Fixtures

  setup do
    Fixtures.settings!()
    :ok
  end

  test "the admin login page renders its own operator screen", %{conn: conn} do
    {:ok, view, html} = live(conn, "/admin/login")

    assert html =~ "Admin sign in"
    assert html =~ "Platform administration"
    assert has_element?(view, "#admin-phone-form")
    refute html =~ "Continue with phone"
    assert has_element?(view, "a[href='/login']")
  end

  test "an admin number hands off to the signed confirm route", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Virtual Stage Admin", role: :admin})
    phone = local_phone(admin.phone_number)

    {:ok, view, _html} = live(conn, "/admin/login")

    step =
      view
      |> form("#admin-phone-form", phone: phone)
      |> render_submit()

    assert step =~ "Enter the admin code"
    assert step =~ "Dev mode"
    [_, code] = Regex.run(~r/your admin code is <span[^>]*>(\d{6})<\/span>/, step)

    assert {:error, {:redirect, %{to: target}}} =
             view |> form("#admin-otp-form", code: code) |> render_submit()

    assert target =~ "/auth/confirm?token="
    assert target =~ "next=admin"
  end

  test "a non-admin number is rejected on the admin page", %{conn: conn} do
    commuter = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})
    phone = local_phone(commuter.phone_number)

    {:ok, view, _html} = live(conn, "/admin/login")

    step =
      view
      |> form("#admin-phone-form", phone: phone)
      |> render_submit()

    [_, code] = Regex.run(~r/your admin code is <span[^>]*>(\d{6})<\/span>/, step)

    html = view |> form("#admin-otp-form", code: code) |> render_submit()

    assert html =~ "not authorised for platform admin access"
    assert has_element?(view, "#admin-otp-form")
  end

  test "a signed-in admin is sent to the console", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Virtual Stage Admin", role: :admin})

    assert {:error, {:live_redirect, %{to: "/admin"}}} =
             conn
             |> Plug.Test.init_test_session(%{"user_id" => admin.id})
             |> live("/admin/login")
  end

  test "a signed-in commuter is sent back to their own view", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    assert {:error, {:live_redirect, %{to: target}}} =
             conn
             |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "traveler"})
             |> live("/admin/login")

    assert target in ["/explore", "/onboarding?role=traveler"]
  end

  defp local_phone(phone) do
    digits = phone |> to_string() |> String.replace(~r/\D/, "")
    "0" <> String.slice(digits, -9, 9)
  end
end
