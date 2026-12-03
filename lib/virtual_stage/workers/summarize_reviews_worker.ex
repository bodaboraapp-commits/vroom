defmodule VirtualStage.Workers.SummarizeReviewsWorker do
  @moduledoc """
  Regenerates a user's one line `ai_review_summary` from their last 20 comments
  after a new rating arrives.
  """

  use Oban.Worker, queue: :notifications, max_attempts: 3

  alias VirtualStage.{Accounts, Repo, Transit}

  @impl true
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    case Accounts.get_user(user_id) do
      nil ->
        :ok

      user ->
        reviews = Transit.list_reviews_for(user_id)

        case VirtualStage.Services.AI.summarize_reviews(reviews, user.vibe_tags) do
          {:ok, result} ->
            summary =
              result["one_line_summary"] || result[:one_line_summary] || user.ai_review_summary

            user
            |> Ecto.Changeset.change(ai_review_summary: summary)
            |> Repo.update()

            :ok

          _ ->
            :ok
        end
    end
  end
end
