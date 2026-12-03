defmodule VirtualStage.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE users (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      full_name TEXT NOT NULL,
      phone_number TEXT UNIQUE NOT NULL,
      pochi_phone_number TEXT,
      role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'admin')),
      gender TEXT CHECK (gender IN ('male', 'female', 'other')),
      avatar_url TEXT,
      vibe_tags TEXT[] NOT NULL DEFAULT '{}',
      ai_review_summary TEXT,
      kyc_status TEXT NOT NULL DEFAULT 'unverified'
        CHECK (kyc_status IN ('unverified', 'pending', 'verified', 'failed')),
      kyc_provider_ref TEXT,
      verified_org_domain TEXT,
      wallet_balance_kes NUMERIC(10,2) NOT NULL DEFAULT 0.00,
      free_traveler_credits INT NOT NULL DEFAULT 0,
      free_driver_credits INT NOT NULL DEFAULT 0,
      push_subscription JSONB,
      rating_avg NUMERIC(3,2) NOT NULL DEFAULT 5.00,
      rating_count INT NOT NULL DEFAULT 0,
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute "CREATE UNIQUE INDEX users_kyc_provider_ref_index ON users (kyc_provider_ref) WHERE kyc_provider_ref IS NOT NULL"
  end

  def down do
    execute "DROP TABLE users"
  end
end
