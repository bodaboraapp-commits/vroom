defmodule VirtualStage.Workers.ExpireBookingWorker do
  @moduledoc """
  Runs 15 minutes after a traveler pays the stage fee. If the driver has not
  accepted, the booking is declined and the fee is refunded atomically to the
  wallet (or restored as a promo credit) by `Transit.expire_booking/1`.
  """

  use Oban.Worker, queue: :bookings, max_attempts: 3

  require Logger

  alias VirtualStage.Transit

  @impl true
  def perform(%Oban.Job{args: %{"booking_id" => booking_id}}) do
    case Transit.expire_booking(booking_id) do
      {:ok, _booking} ->
        :ok

      {:error, :invalid_status} ->
        # The driver already accepted or declined: the timer is a no-op.
        :ok

      {:error, reason} ->
        Logger.warning("[Oban] expire booking #{booking_id} failed: #{inspect(reason)}")
        {:error, reason}
    end
  end
end
