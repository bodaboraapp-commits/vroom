defmodule VirtualStageWeb.AdminReportController do
  @moduledoc """
  Admin-only aggregate exports. The ESG CSV groups by `verified_org_domain` and
  never exposes names, phone numbers or GPS.
  """

  use VirtualStageWeb, :controller

  alias VirtualStage.{Accounts, Admin}

  def export_esg(conn, _params) do
    case current_admin(conn) do
      nil ->
        conn
        |> put_flash(:error, "Platform admin sign in required for ESG exports.")
        |> redirect(to: "/admin/login")

      _admin ->
        conn
        |> put_resp_content_type("text/csv")
        |> put_resp_header(
          "content-disposition",
          ~s(attachment; filename="virtual-stage-esg-report.csv")
        )
        |> send_resp(200, Admin.esg_csv())
    end
  end

  defp current_admin(conn) do
    with user_id when is_binary(user_id) <- get_session(conn, "user_id"),
         %{role: :admin} = user <- Accounts.get_user(user_id) do
      user
    else
      _ -> nil
    end
  end
end
