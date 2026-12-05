defmodule VirtualStage.Repo.Migrations.CreateCmsContents do
  use Ecto.Migration

  @moduledoc """
  Lightweight CMS for the public landing copy. Content is keyed so the admin CMS
  screen can edit standard fields without schema changes; default values seed the
  current Vroom landing page.
  """

  def up do
    create table(:cms_contents, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :key, :string, null: false
      add :label, :string, null: false
      add :section, :string, null: false, default: "Landing"
      add :kind, :string, null: false, default: "text"
      add :value, :text, null: false, default: ""
      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:cms_contents, [:key])

    execute("""
    INSERT INTO cms_contents (id, key, label, section, kind, value, inserted_at, updated_at)
    VALUES
      (gen_random_uuid(), 'tagline', 'Tagline', 'Brand', 'text', 'Commuter together', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC')),
      (gen_random_uuid(), 'hero_headline_1', 'Hero headline — line 1', 'Landing', 'text', 'Share the road.', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC')),
      (gen_random_uuid(), 'hero_headline_2', 'Hero headline — line 2', 'Landing', 'text', 'Split the fare.', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC')),
      (gen_random_uuid(), 'hero_subheadline', 'Hero sub-headline', 'Landing', 'textarea', 'Find a verified driver on your route, choose your seat, and pay the driver directly when you meet. Vroom keeps only one small flat fee — never your fuel money.', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC')),
      (gen_random_uuid(), 'announcement', 'Announcement banner', 'Site', 'textarea', '', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC')),
      (gen_random_uuid(), 'footer_blurb', 'Footer blurb', 'Site', 'textarea', 'A high-trust commuter platform for splitting fuel fees on the routes you already use. Verified drivers, a 4-digit handshake and zero-escrow Lipa na Pochi payments direct to the driver.', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC')),
      (gen_random_uuid(), 'support_email', 'Support email', 'Site', 'text', 'hi@vroom.com', (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC'))
    ON CONFLICT (key) DO NOTHING
    """)
  end

  def down do
    drop table(:cms_contents)
  end
end
