defmodule VirtualStageWeb.PageController do
  use VirtualStageWeb, :controller

  alias VirtualStage.Accounts

  @doc """
  Public entry point for the production website.

  Signed-in commuters continue straight into the app; everyone else sees the
  installable PWA landing page with a phone-OTP sign-in CTA. The self-contained
  design preview stays available at `/preview`.
  """
  def home(conn, _params) do
    case get_session(conn, "user_id") do
      nil ->
        render(conn, :home)

      user_id ->
        case Accounts.get_user(user_id) do
          nil -> render(conn, :home)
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
