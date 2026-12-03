defmodule VirtualStageWeb.AdminReportControllerTest do
  use VirtualStageWeb.ConnCase

  alias VirtualStage.Fixtures

  setup do
    Fixtures.settings!()
    admin = Fixtures.user!(%{full_name: "Platform Admin", role: :admin})
    %{admin: admin}
  end

  defp sign_in(conn, user) do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id})
  end

  test "an admin downloads the ESG CSV grouped by verified org domain", %{
    conn: conn,
    admin: admin
  } do
    Fixtures.user!(%{
      full_name: "Alice Safaricom",
      verified_org_domain: "safaricom.co.ke",
      total_co2_saved_kg: Decimal.new("30.00"),
      total_shared_rides: 3
    })

    Fixtures.user!(%{
      full_name: "Brian Campus",
      verified_org_domain: "uonbi.ac.ke",
      total_co2_saved_kg: Decimal.new("10.00"),
      total_shared_rides: 1
    })

    conn = conn |> sign_in(admin) |> get("/admin/esg_report.csv")

    assert response(conn, 200) =~
             "org_domain,verified_users,shared_rides,co2_saved_kg,trees_equivalent"

    body = response(conn, 200)
    assert body =~ "safaricom.co.ke"
    assert body =~ "uonbi.ac.ke"
    assert body =~ "TOTAL"
    assert body =~ "40.0"

    assert [content_type] = get_resp_header(conn, "content-type")
    assert content_type =~ "text/csv"

    assert [disposition] = get_resp_header(conn, "content-disposition")
    assert disposition =~ "attachment"
    assert disposition =~ "esg-report.csv"
  end

  test "non-admins cannot download the ESG report", %{conn: conn} do
    commuter = Fixtures.user!(%{full_name: "Wanjiku Kamau"})

    conn = conn |> sign_in(commuter) |> get("/admin/esg_report.csv")

    assert redirected_to(conn) == "/admin/login"
  end

  test "anonymous visitors cannot download the ESG report", %{conn: conn} do
    conn = get(conn, "/admin/esg_report.csv")

    assert redirected_to(conn) == "/admin/login"
  end
end
