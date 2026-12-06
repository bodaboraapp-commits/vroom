defmodule VirtualStage.Workers.PendingPaymentExpiryWorker do
  @moduledoc """
  Releases a seat reservation whose M-Pesa STK payment was never confirmed.

  A booking is created in `pending_payment` before the STK push is requested so
  the seat cannot be double-sold while Safaricom is contacted. If the callback
  never arrives (no SIM, cancelled prompt, malformed checkout), this worker
  cancels the ghost booking after the payment window and frees the seat. It is
  idempotent: a booking that already moved to `pending_driver` or another final
  status is left untouched.
  """

  use Oban.Worker, queue: :bookings, max_attempts: 3

  require Logger

  alias VirtualStage.Transit

  @impl true
  def perform(%Oban.Job{args: %{"booking_id" => booking_id}}) do
    case Transit.cancel_unpaid_booking(booking_id) do
      {:ok, _booking} ->
        :ok

      {:error, :invalid_status} ->
        :ok

      {:error, reason} ->
        Logger.warning("[Oban] pending payment expiry #{booking_id} failed: #{inspect(reason)}")
        {:error, reason}
    end
  end
end
