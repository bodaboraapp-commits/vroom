defmodule VirtualStageWeb.SessionController do
  @moduledoc """
  Session handoff between the OTP LiveView and the signed cookie session.

  The LiveView cannot mutate the session cookie, so after a successful code check
  it redirects the browser to `/auth/confirm?token=<signed token>`; this
  controller verifies the token, writes the session and sends the commuter to
  the role chooser (traveller or driver), which then splits the view.
  """

  use VirtualStageWeb, :controller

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
