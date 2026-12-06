defmodule VirtualStage.Workers.ExpireAcceptedBookingWorker do
  @moduledoc """
  Runs after an accepted match's PIN window. If the driver has not verified the
  PIN, the match is released, the traveller is refunded and the seats reopen.
  """

  use Oban.Worker, queue: :bookings, max_attempts: 3

  require Logger

  alias VirtualStage.Transit

  @impl true
  def perform(%Oban.Job{args: %{"booking_id" => booking_id}}) do
    case Transit.expire_accepted_booking(booking_id) do
      {:ok, _booking} ->
        :ok

      {:error, :invalid_status} ->
        # PIN verified, cancelled, or completed: this timer is a no-op.
        :ok

      {:error, reason} ->
        Logger.warning("[Oban] expire accepted booking #{booking_id} failed: #{inspect(reason)}")
        {:error, reason}
    end
  end
end
