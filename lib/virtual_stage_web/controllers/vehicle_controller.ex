defmodule VirtualStageWeb.VehicleController do
  @moduledoc "Serves public driver-uploaded vehicle photos."

  use VirtualStageWeb, :controller

  alias VirtualStage.Transit

  def show(conn, %{"id" => id}) do
    with {:ok, _uuid} <- Ecto.UUID.cast(id),
         %{} = vehicle <- safe_get(id),
         {:ok, data, type} <- Transit.vehicle_photo(vehicle) do
      conn
      |> put_resp_content_type(type)
      |> put_resp_header("cache-control", "public, max-age=86400")
      |> send_resp(200, data)
    else
      _ -> send_resp(conn, 404, "")
    end
  end

  defp safe_get(id) do
    VirtualStage.Repo.get(VirtualStage.Transit.Vehicle, id)
  rescue
    _ -> nil
  end
end
