defmodule VirtualStageWeb.AvatarController do
  @moduledoc "Serves uploaded passport/profile photos with immutable caching."

  use VirtualStageWeb, :controller

  alias VirtualStage.Accounts

  def show(conn, %{"id" => id}) do
    case Accounts.get_user(id) do
      %{avatar_data: data, avatar_content_type: type} when is_binary(data) and data != "" ->
        conn
        |> put_resp_content_type(type || "image/jpeg")
        |> put_resp_header("cache-control", "public, max-age=31536000, immutable")
        |> send_resp(200, data)

      _ ->
        send_resp(conn, 404, "")
    end
  end
end
