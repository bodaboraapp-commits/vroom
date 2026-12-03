defmodule VirtualStage.Workers.DailyDemandDigestWorker do
  @moduledoc """
  Oban cron worker (05:00 EAT / 02:00 UTC) that synthesizes the daily route
  demand & supply gap digest for the admin AI ops center.
  """

  use Oban.Worker, queue: :notifications, max_attempts: 3

  alias VirtualStage.Insights

  @impl true
  def perform(%Oban.Job{}) do
    case Insights.generate_daily_digest(Date.utc_today()) do
      {:ok, _insight} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end
end
