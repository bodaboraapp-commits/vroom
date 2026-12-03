defmodule VirtualStageWeb.PageControllerTest do
  use VirtualStageWeb.ConnCase

  test "GET / lands on the product entry point", %{conn: conn} do
    conn = get(conn, ~p"/")

    case conn.status do
      200 ->
        html = html_response(conn, 200)
        assert html =~ "Virtual Stage"

      status when status in [301, 302, 303, 307, 308] ->
        assert redirected_to(conn) in ["/preview", "/explore", "/login"]
    end
  end
end
