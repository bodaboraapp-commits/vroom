defmodule VirtualStage.Repo.Migrations.CreatePhoneOtps do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE phone_otps (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      phone_number TEXT NOT NULL,
      otp_hash TEXT NOT NULL,
      expires_at TIMESTAMPTZ NOT NULL,
      attempts INT NOT NULL DEFAULT 0,
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute "CREATE INDEX phone_otps_phone_number_index ON phone_otps (phone_number)"
  end

  def down do
    execute "DROP TABLE phone_otps"
  end
end
