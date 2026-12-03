defmodule VirtualStageWeb.SessionController do
  @moduledoc """
  Session handoff between the OTP LiveView and the signed cookie session.

  The LiveView cannot mutate the session cookie, so after a successful code check
  it redirects the browser to `/auth/confirm?token=<signed token>`; this
  controller verifies the token, writes the session and sends the commuter to
  the role chooser (traveller or driver), which then splits the view.
  """

  use VirtualStageWeb, :controller

  alias VirtualStage.Accounts
  alias VirtualStage.Accounts.User
  alias VirtualStageWeb.RoleRouting
  alias VirtualStageWeb.UserAuth

  def confirm(conn, %{"token" => token}) do
    case UserAuth.verify_login_token(token) do
      nil ->
        conn
        |> put_flash(:error, "That sign in link expired. Please request a new code.")
        |> redirect(to: "/login")

      user ->
        target = if user.role == :admin, do: "/admin", else: "/choose-role"

        conn
        |> UserAuth.log_in_user(user)
        |> put_flash(:info, "Karibu, #{first_name(user.full_name)}! You are verified.")
        |> redirect(to: target)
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

  defp current_user(conn) do
    with user_id when is_binary(user_id) <- get_session(conn, "user_id"),
         %User{} = user <- Accounts.get_user(user_id) do
      user
    else
      _ -> nil
    end
  end

  def delete(conn, _params) do
    conn
    |> UserAuth.log_out_user()
    |> put_flash(:info, "Signed out. See you at the stage.")
    |> redirect(to: "/login")
  end

  defp first_name(nil), do: "commuter"

  defp first_name(name) do
    name |> String.split() |> List.first() || "commuter"
  end
end
