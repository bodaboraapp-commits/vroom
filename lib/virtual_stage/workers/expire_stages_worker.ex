defmodule VirtualStage.Workers.ExpireStagesWorker do
  @moduledoc """
  Periodically expires stages whose departure has passed.

  Expiry is safe: stages with a rider already accepted or in transit are left
  alone; pending requests are cancelled and refunded by
  `VirtualStage.Transit.expire_due_stages/0`.
  """

  use Oban.Worker, queue: :bookings, max_attempts: 3

  require Logger

  alias VirtualStage.Transit

  @impl true
  def perform(_job) do
    count = Transit.expire_due_stages()
    if count > 0, do: Logger.info("[Stages] expired #{count} stage(s) after departure")
    :ok
  end
end
