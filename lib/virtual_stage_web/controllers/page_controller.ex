defmodule VirtualStageWeb.PageController do
  use VirtualStageWeb, :controller

  alias VirtualStage.Accounts

  @doc """
  Entry point. Signed-in commuters land on the swipe deck, everyone else is
  invited to phone-OTP login. The static design preview stays available at
  `/preview` for product review.
  """
  def home(conn, _params) do
    case get_session(conn, "user_id") do
      nil ->
        redirect(conn, to: "/login")

      user_id ->
        case Accounts.get_user(user_id) do
          nil -> redirect(conn, to: "/login")
          user -> redirect(conn, to: signed_in_path(user))
        end
    end
  end

  defp signed_in_path(user) do
    cond do
      user.full_name in [nil, "", "New commuter"] -> "/onboarding"
      user.vibe_tags in [nil, []] -> "/onboarding"
      true -> "/explore"
    end
  end
end
