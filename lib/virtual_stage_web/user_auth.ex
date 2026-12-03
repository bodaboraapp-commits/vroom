defmodule VirtualStageWeb.UserAuth do
  @moduledoc """
  Session based authentication for the phone-OTP flow.

  There are no passwords: `Accounts.verify_otp/2` proves the phone number, then
  `VirtualStageWeb.SessionController.confirm/2` writes `user_id` into the signed
  session cookie. LiveViews read the same session through `on_mount` hooks.
  """

  import Phoenix.Component, only: [assign_new: 3]
  import Phoenix.LiveView, only: [redirect: 2]

  alias VirtualStage.Accounts
  alias VirtualStage.Accounts.User

  @session_key "user_id"
  @token_salt "virtual stage user login"

  @doc "Signed short lived token used to hand a phone-OTP session to the controller."
  def login_token(%User{id: user_id}) do
    Phoenix.Token.sign(VirtualStageWeb.Endpoint, @token_salt, user_id, max_age: 120)
  end

  def verify_login_token(token) when is_binary(token) do
    case Phoenix.Token.verify(VirtualStageWeb.Endpoint, @token_salt, token, max_age: 120) do
      {:ok, user_id} -> Accounts.get_user(user_id)
      {:error, _reason} -> nil
    end
  end

  def verify_login_token(_token), do: nil

  @doc """
  Writes the user id into the session (renewing it to prevent fixation) and
  returns the connection ready to redirect.
  """
  def log_in_user(conn, %User{id: user_id}) do
    conn
    |> Plug.Conn.configure_session(renew: true)
    |> Plug.Conn.put_session(@session_key, user_id)
  end

  def log_out_user(conn) do
    conn
    |> Plug.Conn.configure_session(drop: true)
    |> Plug.Conn.delete_session(@session_key)
  end

  @doc "Where to send a user right after sign in."
  def signed_in_path(%User{} = user) do
    cond do
      user.full_name in [nil, "", "New commuter"] -> "/onboarding"
      user.vibe_tags in [nil, []] -> "/onboarding"
      true -> "/explore"
    end
  end

  def signed_in_path(_), do: "/explore"

  ## LiveView on_mount hooks

  def on_mount(:current_user, _params, session, socket) do
    {:cont, mount_user(socket, session)}
  end

  def on_mount(:ensure_authenticated, _params, session, socket) do
    socket = mount_user(socket, session)

    case socket.assigns[:current_user] do
      %User{} ->
        {:cont, socket}

      nil ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "Sign in to continue with Virtual Stage.")
         |> redirect(to: "/login")}
    end
  end

  def on_mount(:ensure_admin, _params, session, socket) do
    socket = mount_user(socket, session)

    case socket.assigns[:current_user] do
      %User{role: :admin} ->
        {:cont, socket}

      %User{} ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "That area is for Virtual Stage administrators.")
         |> redirect(to: "/explore")}

      nil ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "Sign in to continue with Virtual Stage.")
         |> redirect(to: "/login")}
    end
  end

  defp mount_user(socket, session) do
    user =
      case session["user_id"] do
        nil -> nil
        user_id -> Accounts.get_user(user_id)
      end

    socket
    |> assign_new(:current_user, fn -> user end)
    |> assign_new(:current_scope, fn -> %{user: user} end)
  end
end
