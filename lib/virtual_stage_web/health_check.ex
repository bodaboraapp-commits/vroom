defmodule VirtualStageWeb.HealthCheck do
  @moduledoc """
  Tiny unauthenticated health endpoint for load balancers / uptime checks.

  Implemented as an endpoint plug (before the router) so `/health` stays fast,
  does not touch the database and keeps working while a deploy is rolling.
  """
  import Plug.Conn

  def init(opts), do: opts

  def call(%Plug.Conn{method: method, path_info: ["health"]} = conn, _opts)
      when method in ["GET", "HEAD"] do
    body =
      Jason.encode!(%{
        status: "ok",
        service: "virtual-stage",
        commit: System.get_env("RENDER_GIT_COMMIT") || System.get_env("GIT_COMMIT"),
        time: DateTime.utc_now() |> DateTime.to_iso8601()
      })

    conn
    |> put_resp_content_type("application/json")
    |> put_resp_header("cache-control", "no-store")
    |> send_resp(200, body)
    |> halt()
  end

  def call(conn, _opts), do: conn
end
