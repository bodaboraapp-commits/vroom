defmodule VirtualStage.Repo.Migrations.CreateBookings do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE bookings (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      trip_id UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
      traveler_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      seats_booked INT NOT NULL DEFAULT 1,
      selected_seats TEXT[] NOT NULL DEFAULT '{}',
      pickup_point GEOGRAPHY(Point, 4326) NOT NULL,
      dropoff_point GEOGRAPHY(Point, 4326) NOT NULL,
      traveler_fee_paid_kes NUMERIC(10,2) NOT NULL,
      driver_fee_paid_kes NUMERIC(10,2) NOT NULL DEFAULT 0.00,
      payment_source TEXT CHECK (payment_source IN ('free_credit', 'wallet', 'mpesa_stk')),
      mpesa_checkout_request_id TEXT,
      meetup_pin CHAR(4),
      pin_attempts INT NOT NULL DEFAULT 0,
      pin_verified_at TIMESTAMPTZ,
      meetup_verified_point GEOGRAPHY(Point, 4326),
      ai_dispute_dossier JSONB,
      status TEXT NOT NULL DEFAULT 'pending_payment' CHECK (
        status IN ('swiped_left', 'pending_payment', 'pending_driver', 'accepted',
                   'in_transit', 'declined', 'completed', 'cancelled')
      ),
      live_share_token UUID NOT NULL DEFAULT gen_random_uuid(),
      expiry_job_id BIGINT,
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      UNIQUE (trip_id, traveler_id)
    )
    """)

    execute "CREATE INDEX bookings_traveler_id_index ON bookings (traveler_id)"
    execute "CREATE INDEX bookings_status_index ON bookings (status)"
    execute "CREATE UNIQUE INDEX bookings_live_share_token_index ON bookings (live_share_token)"

    execute "CREATE INDEX bookings_mpesa_checkout_request_id_index ON bookings (mpesa_checkout_request_id)"
  end

  def down do
    execute "DROP TABLE bookings"
  end
end
