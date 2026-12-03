defmodule VirtualStage.Workers.GenerateDisputeDossierWorker do
  @moduledoc """
  Triggered on the 5th failed handshake PIN attempt (or a manual dispute flag).
  Compiles the booking timeline, GPS evidence and redacted chat count into an AI
  dossier stored on the booking for the admin ops center.
  """

  use Oban.Worker, queue: :notifications, max_attempts: 3

  import Ecto.Query, warn: false

  alias VirtualStage.{Repo, RouteCatalog}
  alias VirtualStage.Chat.Message
  alias VirtualStage.Transit

  @impl true
  def perform(%Oban.Job{args: %{"booking_id" => booking_id}}) do
    booking = Transit.get_booking_with_trip!(booking_id)

    redactions =
      Repo.aggregate(
        from(m in Message, where: m.booking_id == ^booking_id and m.was_redacted_by_ai == true),
        :count
      )

    gps_mismatch =
      case booking.meetup_verified_point do
        %Geo.Point{} = point ->
          RouteCatalog.distance_km(point, booking.trip.origin_point) * 1000

        _ ->
          0
      end

    context = %{
      booking_ref: String.slice(booking.id, 0, 8),
      status: booking.status,
      pin_attempts: booking.pin_attempts,
      gps_mismatch_meters: gps_mismatch,
      chat_redactions: redactions,
      traveler: booking.traveler.full_name,
      driver: booking.trip.driver.full_name
    }

    case VirtualStage.Services.AI.dispute_dossier(context) do
      {:ok, dossier} ->
        dossier = normalize(dossier)

        booking
        |> Ecto.Changeset.change(ai_dispute_dossier: dossier)
        |> Repo.update()

        Phoenix.PubSub.broadcast(
          VirtualStage.PubSub,
          "admin:insights",
          {:dossier_ready, booking.id, dossier}
        )

        :ok

      _ ->
        :ok
    end
  end

  defp normalize(dossier) when is_map(dossier) do
    %{
      "risk_level" => dossier["risk_level"] || dossier[:risk_level] || "medium",
      "timeline_summary" => dossier["timeline_summary"] || dossier[:timeline_summary] || "",
      "recommended_action" => dossier["recommended_action"] || dossier[:recommended_action] || "",
      "generated_at" => DateTime.utc_now() |> DateTime.to_iso8601()
    }
  end
end
