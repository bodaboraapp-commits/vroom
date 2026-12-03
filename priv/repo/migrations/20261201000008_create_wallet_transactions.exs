defmodule VirtualStage.Repo.Migrations.CreateWalletTransactions do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE wallet_transactions (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      booking_id UUID REFERENCES bookings(id),
      amount_kes NUMERIC(10,2) NOT NULL,
      type TEXT NOT NULL CHECK (type IN ('topup', 'stage_fee_debit', 'decline_refund_credit')),
      description TEXT,
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute "CREATE INDEX wallet_transactions_user_id_index ON wallet_transactions (user_id, inserted_at DESC)"
  end

  def down do
    execute "DROP TABLE wallet_transactions"
  end
end
