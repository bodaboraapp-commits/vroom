defmodule VirtualStageWeb.SessionController do
  @moduledoc """
  Session handoff between the OTP LiveView and the signed cookie session.

  The LiveView cannot mutate the session cookie, so after a successful code check
  it redirects the browser to `/auth/confirm?token=<signed token>`; this
  controller verifies the token, writes the session and sends the commuter to
  the role chooser (traveller or driver), which then splits the view.

  Admin sign in uses the same handoff with `&next=admin`; the account role is
  checked here before any session is written, so commuter OTPs can never open
  the platform console.
  """

  use VirtualStageWeb, :controller

  alias VirtualStage.Accounts
  alias VirtualStage.Accounts.User
  alias VirtualStage.Transit
  alias VirtualStageWeb.RoleRouting
  alias VirtualStageWeb.UserAuth

  def confirm(conn, %{"token" => token} = params) do
    admin_entry? = params["next"] == "admin"
    next_role = if params["next"] in ["traveler", "driver"], do: params["next"], else: nil

    case UserAuth.verify_login_token(token) do
      nil ->
        conn
        |> put_flash(:error, "That sign in link expired. Please request a new code.")
        |> redirect(to: if(admin_entry?, do: "/admin/login", else: "/login"))

      user ->
        sign_in(conn, user, admin_entry?, next_role)
    end
  end

  def confirm(conn, _params) do
    conn
    |> put_flash(:error, "Missing sign in token.")
    |> redirect(to: "/login")
  end

  @doc """
  Remembers rider or driver in the session and opens that view's home.

  The role chooser buttons are plain redirects here because LiveViews cannot
  write the session cookie themselves.
  """
  # Leaving a preview clears the rider/driver session role so the admin console
  # becomes visible again.
  def choose_role(conn, %{"role" => "admin"}) do
    case current_user(conn) do
      %User{role: :admin} ->
        conn
        |> delete_session("role")
        |> put_flash(:info, "Exited preview. Admin console unlocked.")
        |> redirect(to: "/admin")

      _ ->
        redirect(conn, to: "/choose-role")
    end
  end

  def choose_role(conn, %{"role" => role}) when role in ["traveler", "driver"] do
    case current_user(conn) do
      %User{} = user ->
        target = RoleRouting.home_path(user, role)

        conn
        |> put_session("role", role)
        |> put_flash(:info, "You are now in #{RoleRouting.label(role)} view.")
        |> redirect(to: target)

      nil ->
        conn
        |> put_flash(:error, "Sign in to choose a view.")
        |> redirect(to: "/login")
    end
  end

  def choose_role(conn, _params), do: redirect(conn, to: "/choose-role")

  @doc "Single-tap Ride tab: opens the current active ride or the role home."
  def ride(conn, _params) do
    case current_user(conn) do
      nil ->
        redirect(conn, to: "/login")

      user ->
        case Transit.active_ride_for(user) do
          nil ->
            redirect(conn,
              to:
                case user.role do
                  :driver -> "/driver"
                  :admin -> "/admin"
                  _ -> "/explore"
                end
            )

          booking ->
            redirect(conn, to: "/rides/#{booking.id}")
        end
    end
  end

  def delete(conn, _params) do
    conn
    |> UserAuth.log_out_user()
    |> clear_session()
    |> put_resp_header("cache-control", "no-store, max-age=0")
    |> put_flash(:info, "Signed out. See you at the stage.")
    |> redirect(to: "/login")
  end

  defp sign_in(conn, %User{role: :admin} = user, _admin_entry?, _next_role) do
    conn
    |> UserAuth.log_in_user(user)
    |> put_flash(:info, "Welcome back, #{first_name(user.full_name)}. Admin console unlocked.")
    |> redirect(to: "/admin")
  end

  defp sign_in(conn, %User{}, true, _next_role) do
    conn
    |> put_flash(:error, "That number is not authorised for platform admin access.")
    |> redirect(to: "/admin/login")
  end

  defp sign_in(conn, %User{} = user, false, next_role)
       when next_role in ["traveler", "driver"] do
    conn
    |> UserAuth.log_in_user(user)
    |> put_session("role", next_role)
    |> put_flash(:info, "Karibu, #{first_name(user.full_name)}! You are verified.")
    |> redirect(to: RoleRouting.home_path(user, next_role))
  end

  defp sign_in(conn, %User{} = user, false, _next_role) do
    conn
    |> UserAuth.log_in_user(user)
    |> put_flash(:info, "Karibu, #{first_name(user.full_name)}! You are verified.")
    |> redirect(to: "/choose-role")
  end

  defp current_user(conn) do
    with user_id when is_binary(user_id) <- get_session(conn, "user_id"),
         %User{} = user <- Accounts.get_user(user_id) do
      user
    else
      _ -> nil
    end
  end

  defp first_name(nil), do: "commuter"

  defp first_name(name) do
    name |> String.split() |> List.first() || "commuter"
  end
end
