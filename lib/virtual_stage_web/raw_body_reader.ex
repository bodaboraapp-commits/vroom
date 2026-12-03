defmodule VirtualStageWeb.RawBodyReader do
  @moduledoc """
  Keeps the raw request body in `conn.assigns[:raw_body]` while still allowing
  `Plug.Parsers` to decode JSON.

  Webhook signatures (Smile ID HMAC, future providers) are computed over the raw
  bytes, so they must be verified before any parsed representation is trusted.
  """

  def read_body(conn, opts) do
    {:ok, body, conn} = Plug.Conn.read_body(conn, opts)

    conn = Plug.Conn.assign(conn, :raw_body, (conn.assigns[:raw_body] || "") <> body)

    {:ok, body, conn}
  end
end
