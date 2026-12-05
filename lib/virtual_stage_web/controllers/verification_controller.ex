defmodule VirtualStageWeb.VerificationController do
  @moduledoc "Serves private driver-verification images to the owner or an admin."

  use VirtualStageWeb, :controller

  alias VirtualStage.{Accounts, Verifications}

  def show(conn, %{"id" => id, "kind" => kind}) do
    with %{} = user <- current_user(conn),
         %{} = verification <- safe_get(id),
         true <- allowed?(user, verification),
         {:ok, data, type} <- Verifications.image(verification, kind) do
      conn
      |> put_resp_content_type(type)
      |> put_resp_header("cache-control", "private, no-store, max-age=0")
      |> send_resp(200, data)
    else
      _ -> send_resp(conn, 404, "")
    end
  end

  @doc "Public car photo generated from an approved driver verification."
  def vehicle_photo(conn, %{"user_id" => user_id}) do
    case Ecto.UUID.cast(user_id) do
      :error ->
        send_resp(conn, 404, "")

      {:ok, _uuid} ->
        case Verifications.public_vehicle_image(user_id) do
          {:ok, data, type} ->
            conn
            |> put_resp_content_type(type)
            |> put_resp_header("cache-control", "public, max-age=86400")
            |> send_resp(200, data)

          _ ->
            send_resp(conn, 404, "")
        end
    end
  end

  defp safe_get(id) do
    case Ecto.UUID.cast(id) do
      {:ok, _} -> Verifications.get_verification!(id)
      :error -> nil
    end
  rescue
    _ -> nil
  end

  defp allowed?(%{role: :admin}, _verification), do: true
  defp allowed?(user, verification), do: user.id == verification.user_id

  defp current_user(conn) do
    with id when is_binary(id) <- get_session(conn, "user_id"),
         %{} = user <- Accounts.get_user(id) do
      user
    else
      _ -> nil
    end
  end
end
