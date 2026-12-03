defmodule VirtualStage.Repo.Migrations.CreateAdminAiInsights do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE admin_ai_insights (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      insight_date DATE UNIQUE NOT NULL,
      summary_markdown TEXT NOT NULL,
      top_corridors JSONB NOT NULL DEFAULT '[]',
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)
  end

  def down do
    execute "DROP TABLE admin_ai_insights"
  end
end
