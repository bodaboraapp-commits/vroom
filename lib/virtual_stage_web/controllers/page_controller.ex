defmodule VirtualStageWeb.PageController do
  use VirtualStageWeb, :controller

  def home(conn, _params) do
    # The root route opens the early-iteration product preview until the real
    # traveler landing experience is wired up.
    redirect(conn, to: "/preview")
  end
end
