defmodule VirtualStage.Repo.Migrations.AddBrandFieldsToCms do
  use Ecto.Migration

  def up do
    execute("""
    INSERT INTO cms_contents (id, key, label, section, kind, value, inserted_at, updated_at)
    VALUES
      (gen_random_uuid(), 'app_name', 'App name', 'Brand', 'text', 'Vroom', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC')),
      (gen_random_uuid(), 'colour_scheme', 'Colour scheme', 'Brand', 'colour', 'blue', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC'))
    ON CONFLICT (key) DO NOTHING
    """)
  end

  def down do
    execute("DELETE FROM cms_contents WHERE key IN ('app_name', 'colour_scheme')")
  end
end
