defmodule VirtualStage.Repo.Migrations.CreateMpesaCheckoutRequests do
  use Ecto.Migration

  @moduledoc """
  Internal extension to the specification schema.

  M-Pesa STK pushes are asynchronous. Storing every checkout request with a
  unique `checkout_request_id` makes the Daraja webhook idempotent: a retried
  callback can never credit a wallet or confirm a booking twice.
  """

  def up do
    execute("""
    CREATE TABLE mpesa_checkout_requests (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      booking_id UUID REFERENCES bookings(id) ON DELETE SET NULL,
      purpose TEXT NOT NULL CHECK (purpose IN ('wallet_topup', 'traveler_fee', 'driver_fee')),
      amount_kes NUMERIC(10,2) NOT NULL,
      checkout_request_id TEXT UNIQUE NOT NULL,
      merchant_request_id TEXT,
      receipt TEXT,
      status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'success', 'failed')),
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute "CREATE INDEX mpesa_checkout_requests_user_id_index ON mpesa_checkout_requests (user_id)"
  end

  def down do
    execute "DROP TABLE mpesa_checkout_requests"
  end
end
