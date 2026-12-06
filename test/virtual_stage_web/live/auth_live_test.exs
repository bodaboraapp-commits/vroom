defmodule VirtualStageWeb.AuthLiveTest do
  use VirtualStageWeb.ConnCase

  import Phoenix.LiveViewTest

  alias VirtualStage.{Accounts, Fixtures}

  setup do
    Fixtures.settings!()
    :ok
  end

  test "login page renders the phone step", %{conn: conn} do
    {:ok, view, html} = live(conn, "/login")

    assert html =~ "Enter your phone number"
    assert html =~ "Vroom"
    assert html =~ "M50 34C38 6 5 8 5 34"
    assert has_element?(view, "#phone-form")
    assert html =~ "Send me a verification code"
    assert has_element?(view, "#phone-form input[type='checkbox'][checked]")
    refute has_element?(view, "#phone-form button[disabled]")
  end

  test "requesting a code switches to the OTP step with the dev hint", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/login")

    html =
      view
      |> form("#phone-form", phone: "0712 345 678")
      |> render_submit()

    assert html =~ "Enter the 6 digit code"
    assert has_element?(view, "#otp-form")
    assert html =~ "Dev mode"

    [_, code] = Regex.run(~r/your code is <span[^>]*>(\d{6})<\/span>/, html)
    assert {:ok, _user} = Accounts.verify_otp("+254712345678", code)
  end

  test "an invalid phone number shows an error", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/login")

    html =
      view
      |> form("#phone-form", phone: "123")
      |> render_submit()

    assert html =~ "Enter a valid Kenyan number"
  end

  test "the typed phone survives consent toggles", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/login")

    render_change(view, "phone_changed", %{"phone" => "0712 345 678"})
    render_click(view, "toggle_agree")
    render_click(view, "toggle_agree")

    assert has_element?(
             view,
             "#phone-form input[name='phone'][value='0712 345 678']"
           )
  end

  test "the 6 digit code auto-verifies without pressing the button", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/login")

    html =
      view
      |> form("#phone-form", phone: "0712 345 678")
      |> render_submit()

    [_, code] = Regex.run(~r/your code is <span[^>]*>(\d{6})<\/span>/, html)

    assert {:error, {:redirect, %{status: 302, to: "/auth/confirm?token=" <> _}}} =
             render_change(view, "otp_changed", %{"code" => code})
  end

  test "a signed-in user is redirected away from login", %{conn: conn} do
    user = Fixtures.user!()

    assert {:error, {:live_redirect, %{to: "/choose-role"}}} =
             conn
             |> Plug.Test.init_test_session(%{"user_id" => user.id})
             |> live("/login")
  end

  test "Firebase login renders the Firebase rider form when enabled", %{conn: conn} do
    Application.put_env(:virtual_stage, :firebase_login_override, "1")
    on_exit(fn -> Application.delete_env(:virtual_stage, :firebase_login_override) end)

    {:ok, view, html} = live(conn, "/login")

    assert has_element?(view, "#firebase-rider-login")
    assert has_element?(view, "#firebase-rider-login [data-firebase-phone]")
    assert html =~ "Continue with your phone"
    refute has_element?(view, "#phone-form")
    assert has_element?(view, "#firebase-rider-login [data-firebase-agree][required]")
    assert has_element?(view, "#firebase-rider-login [data-firebase-agree][checked]")

    assert has_element?(
             view,
             "#firebase-rider-login [data-firebase-step='phone'] [data-firebase-agree]"
           )
  end

  test "Firebase can fall back to an SMS code for the typed number", %{conn: conn} do
    Application.put_env(:virtual_stage, :firebase_login_override, "1")
    on_exit(fn -> Application.delete_env(:virtual_stage, :firebase_login_override) end)

    {:ok, view, _html} = live(conn, "/login")

    html = render_click(view, "use_sms", %{"phone" => "0756 112 633"})

    assert html =~ "Enter the 6 digit code"
    assert has_element?(view, "#otp-form")

    [_, code] = Regex.run(~r/your code is <span[^>]*>(\d{6})<\/span>/, html)
    assert {:ok, _user} = Accounts.verify_otp("+254756112633", code)
  end
end
