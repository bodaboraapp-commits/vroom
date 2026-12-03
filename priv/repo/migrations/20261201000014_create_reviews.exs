defmodule VirtualStage.Repo.Migrations.CreateReviews do
  use Ecto.Migration

  @moduledoc """
  Internal extension to the specification schema. The spec's `rating_avg` and
  `ai_review_summary` columns need the underlying review rows, so ratings are
  stored per booking rather than flattened on the user.
  """

  def up do
    execute("""
    CREATE TABLE reviews (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
      reviewer_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      reviewee_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
      comment TEXT,
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      UNIQUE (booking_id, reviewer_id)
    )
    """)

    execute "CREATE INDEX reviews_reviewee_id_index ON reviews (reviewee_id, inserted_at DESC)"
  end

  def down do
    execute "DROP TABLE reviews"
  end
end
