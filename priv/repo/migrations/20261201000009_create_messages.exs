defmodule VirtualStage.Repo.Migrations.CreateMessages do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE messages (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
      sender_id UUID NOT NULL REFERENCES users(id),
      content TEXT NOT NULL,
      was_redacted_by_ai BOOLEAN NOT NULL DEFAULT FALSE,
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute "CREATE INDEX messages_booking_id_index ON messages (booking_id, inserted_at)"
  end

  def down do
    execute "DROP TABLE messages"
  end
end
