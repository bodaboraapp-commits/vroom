defmodule VirtualStageWeb.SessionControllerTest do
  use VirtualStageWeb.ConnCase

  alias VirtualStage.Fixtures
  alias VirtualStageWeb.UserAuth

  test "a valid OTP token signs the commuter in and opens the role chooser", %{conn: conn} do
    user = Fixtures.user!()
    token = UserAuth.login_token(user)

    conn = get(conn, "/auth/confirm?token=" <> URI.encode_www_form(token))

    assert redirected_to(conn) == "/choose-role"
    assert get_session(conn, "user_id") == user.id
  end

  test "admins go straight to the admin center after sign in", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Virtual Stage Admin", role: :admin})
    token = UserAuth.login_token(admin)

    conn = get(conn, "/auth/confirm?token=" <> URI.encode_www_form(token))

    assert redirected_to(conn) == "/admin"
  end

  test "an invalid token is rejected", %{conn: conn} do
    conn = get(conn, "/auth/confirm?token=not-a-real-token")

    assert redirected_to(conn) == "/login"
    refute get_session(conn, "user_id")
  end
end
