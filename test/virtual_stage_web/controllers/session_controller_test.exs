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
    admin = Fixtures.user!(%{full_name: "Vroom Admin", role: :admin})
    token = UserAuth.login_token(admin)

    conn = get(conn, "/auth/confirm?token=" <> URI.encode_www_form(token))

    assert redirected_to(conn) == "/admin"
  end

  test "an invalid token is rejected", %{conn: conn} do
    conn = get(conn, "/auth/confirm?token=not-a-real-token")

    assert redirected_to(conn) == "/login"
    refute get_session(conn, "user_id")
  end

  test "choosing the rider view persists it and opens explore", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => user.id})
      |> get("/auth/role?role=traveler")

    assert get_session(conn, "role") == "traveler"
    assert redirected_to(conn) == "/explore"
  end

  test "a pending request survives the rider shortcut", %{conn: conn} do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    traveler =
      Fixtures.user!(%{
        full_name: "Pending Rider",
        vibe_tags: ["Quiet Ride"],
        wallet_balance_kes: Decimal.new("500.00")
      })

    trip = Fixtures.trip!(driver, vehicle)

    {:ok, {:pending_driver, booking}} =
      VirtualStage.Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => traveler.id})
      |> get("/auth/role?role=traveler")

    assert redirected_to(conn) == "/rides/#{booking.id}"
  end

  test "choosing the driver view sends an incomplete driver to setup", %{conn: conn} do
    user =
      Fixtures.user!(%{
        full_name: "Brian Mwangi",
        vibe_tags: ["Quiet Ride"],
        kyc_status: :verified
      })

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => user.id})
      |> get("/auth/role?role=driver")

    assert get_session(conn, "role") == "driver"
    assert redirected_to(conn) == "/onboarding?role=driver"
  end

  test "a fully setup driver opens the driver console", %{conn: conn} do
    %{driver: driver} = Fixtures.driver!()

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => driver.id})
      |> get("/auth/role?role=driver")

    assert get_session(conn, "role") == "driver"
    assert redirected_to(conn) == "/driver"
  end

  test "a driver with a pending request lands on the request queue", %{conn: conn} do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()

    traveler =
      Fixtures.user!(%{
        full_name: "Queue Rider",
        vibe_tags: ["Quiet Ride"],
        wallet_balance_kes: Decimal.new("500.00")
      })

    trip = Fixtures.trip!(driver, vehicle)

    {:ok, {:pending_driver, _booking}} =
      VirtualStage.Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => driver.id})
      |> get("/auth/role?role=driver")

    assert redirected_to(conn) == "/driver/requests"
  end

  test "an invalid role returns to the chooser", %{conn: conn} do
    user = Fixtures.user!()

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => user.id})
      |> get("/auth/role?role=admin")

    assert redirected_to(conn) == "/choose-role"
    refute get_session(conn, "role")
  end

  test "choosing the admin role exits a preview and restores the console", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Vroom Admin", role: :admin})

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => admin.id, "role" => "driver"})
      |> get("/auth/role?role=admin")

    refute get_session(conn, "role")
    assert redirected_to(conn) == "/admin"
  end

  test "anonymous visitors cannot choose a view", %{conn: conn} do
    conn = get(conn, "/auth/role?role=traveler")

    assert redirected_to(conn) == "/login"
    refute get_session(conn, "role")
  end

  test "an admin token on the admin entry signs in and opens the console", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Vroom Admin", role: :admin})
    token = UserAuth.login_token(admin)

    conn = get(conn, "/auth/confirm?token=" <> URI.encode_www_form(token) <> "&next=admin")

    assert redirected_to(conn) == "/admin"
    assert get_session(conn, "user_id") == admin.id
  end

  test "a commuter token on the admin entry is rejected without a session", %{conn: conn} do
    commuter = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})
    token = UserAuth.login_token(commuter)

    conn = get(conn, "/auth/confirm?token=" <> URI.encode_www_form(token) <> "&next=admin")

    assert redirected_to(conn) == "/admin/login"
    refute get_session(conn, "user_id")
  end

  test "an expired admin token returns to the admin login page", %{conn: conn} do
    conn = get(conn, "/auth/confirm?token=invalid&next=admin")

    assert redirected_to(conn) == "/admin/login"
    refute get_session(conn, "user_id")
  end

  test "a Firebase handoff always lands on the rider/driver chooser", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Wanjiku Kamau", vibe_tags: ["Quiet Ride"]})
    token = UserAuth.login_token(user)

    conn =
      conn
      |> Plug.Test.init_test_session(%{"role" => "traveler"})
      |> get("/auth/confirm?token=" <> URI.encode_www_form(token) <> "&next=traveler")

    assert get_session(conn, "user_id") == user.id
    refute get_session(conn, "role")
    assert redirected_to(conn) == "/choose-role"
  end

  test "signing out clears the session and role and cannot be cached", %{conn: conn} do
    user = Fixtures.user!()

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "traveler"})
      |> get("/logout")

    assert redirected_to(conn) == "/login"
    refute get_session(conn, "user_id")
    refute get_session(conn, "role")
    assert get_resp_header(conn, "cache-control") == ["no-store, max-age=0"]
  end

  test "signing out an admin returns them to the login screen", %{conn: conn} do
    admin = Fixtures.user!(%{full_name: "Vroom Admin", role: :admin})

    conn =
      conn
      |> Plug.Test.init_test_session(%{"user_id" => admin.id})
      |> get("/logout")

    assert redirected_to(conn) == "/login"
    refute get_session(conn, "user_id")
  end
end
