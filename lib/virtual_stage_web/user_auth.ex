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
  alias VirtualStageWeb.RoleRouting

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
         |> Phoenix.LiveView.put_flash(:error, "Sign in to continue with Vroom.")
         |> redirect(to: "/login")}
    end
  end

  @doc """
  Guards a role-scoped live session (`:traveler` or `:driver`).

  A commuter with no chosen view is sent to the role chooser; a commuter in the
  other view is sent back to their own home instead of seeing this module.
  Administrators bypass the split so they can operate both sides.
  """
  def on_mount({:ensure_role, required}, _params, session, socket) do
    socket = mount_user(socket, session)
    user = socket.assigns[:current_user]
    role = socket.assigns[:role] || session["role"]
    required = Atom.to_string(required)

    cond do
      is_nil(user) ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "Sign in to continue with Vroom.")
         |> redirect(to: "/login")}

      user.role == :admin ->
        {:cont, assign_new(socket, :role, fn -> role end)}

      is_nil(role) ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:info, "Pick rider or driver to continue.")
         |> redirect(to: "/choose-role")}

      role == required ->
        {:cont, socket}

      true ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(
           :info,
           "Your app is in #{RoleRouting.label(role)} view. Switch views in Settings."
         )
         |> redirect(to: RoleRouting.home_path(user, role))}
    end
  end

  def on_mount(:ensure_admin, _params, session, socket) do
    socket = mount_user(socket, session)

    case socket.assigns[:current_user] do
      %User{role: :admin} = user ->
        case session["role"] do
          active_role when active_role in ["traveler", "driver"] ->
            {:halt,
             socket
             |> Phoenix.LiveView.put_flash(
               :info,
               "You are previewing the #{RoleRouting.label(active_role)} view. Switch view to return to admin."
             )
             |> redirect(to: RoleRouting.home_path(user, active_role))}

          _ ->
            {:cont, socket}
        end

      %User{} = user ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "That area is for Vroom administrators.")
         |> redirect(to: RoleRouting.home_path(user, session["role"]))}

      nil ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "Sign in to continue with Vroom.")
         |> redirect(to: "/login")}
    end
  end

  # Single guard for the unified app `live_session`.
  #
  # Keeping every signed-in screen in one live session means client-side
  # navigation never triggers a full page reload (and a fresh DB/auth round trip)
  # between rider, driver, admin and shared screens. This hook restores the same
  # authorization rules the old per-role live sessions enforced, using the
  # LiveView module being mounted instead of the session boundary.
  @traveler_views [
    VirtualStageWeb.TravelerLive.Explore
  ]

  @driver_views [
    VirtualStageWeb.DriverLive.Dashboard,
    VirtualStageWeb.DriverLive.CreateTrip,
    VirtualStageWeb.DriverLive.Requests,
    VirtualStageWeb.DriverLive.History
  ]

  def on_mount(:ensure_app, _params, session, socket) do
    socket = mount_user(socket, session)
    user = socket.assigns[:current_user]
    role = socket.assigns[:role] || session["role"]
    required = required_role(socket.view)

    cond do
      is_nil(user) ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "Sign in to continue with Vroom.")
         |> redirect(to: "/login")}

      admin_view?(socket.view) ->
        ensure_admin_access(socket, user, role)

      match?(%User{role: :admin}, user) ->
        {:cont, socket}

      socket.view in @driver_views and user.kyc_status != :verified ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(
           :info,
           "Your driver verification was reset. Complete it again to keep driving."
         )
         |> redirect(to: "/driver/verify")}

      is_nil(required) ->
        {:cont, socket}

      is_nil(role) ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:info, "Pick rider or driver to continue.")
         |> redirect(to: "/choose-role")}

      role == required ->
        {:cont, socket}

      true ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(
           :info,
           "Your app is in #{RoleRouting.label(role)} view. Switch views in Settings."
         )
         |> redirect(to: RoleRouting.home_path(user, role))}
    end
  end

  defp required_role(view) do
    cond do
      view in @traveler_views -> "traveler"
      view in @driver_views -> "driver"
      true -> nil
    end
  end

  defp admin_view?(view) do
    match?(["VirtualStageWeb", "AdminLive" | _], Module.split(view))
  end

  defp ensure_admin_access(socket, %User{role: :admin} = user, role) do
    case role do
      active_role when active_role in ["traveler", "driver"] ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(
           :info,
           "You are previewing the #{RoleRouting.label(active_role)} view. Switch view to return to admin."
         )
         |> redirect(to: RoleRouting.home_path(user, active_role))}

      _ ->
        {:cont, socket}
    end
  end

  defp ensure_admin_access(socket, %User{} = user, role) do
    {:halt,
     socket
     |> Phoenix.LiveView.put_flash(:error, "That area is for Vroom administrators.")
     |> redirect(to: RoleRouting.home_path(user, role))}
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
    |> assign_new(:role, fn -> session["role"] end)
  end
end
