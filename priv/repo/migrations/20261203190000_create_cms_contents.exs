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
      (gen_random_uuid(), 'tagline', 'Tagline', 'Brand', 'text', 'Commuter together', NOW(), NOW()),
      (gen_random_uuid(), 'hero_headline_1', 'Hero headline — line 1', 'Landing', 'text', 'Share the road.', NOW(), NOW()),
      (gen_random_uuid(), 'hero_headline_2', 'Hero headline — line 2', 'Landing', 'text', 'Split the fare.', NOW(), NOW()),
      (gen_random_uuid(), 'hero_subheadline', 'Hero sub-headline', 'Landing', 'textarea', 'Match with verified drivers on your route, pick your exact seat, and pay the driver directly with Lipa na Pochi. Vroom never holds your fuel money — only a flat stage fee keeps the platform running.', NOW(), NOW()),
      (gen_random_uuid(), 'announcement', 'Announcement banner', 'Site', 'textarea', '', NOW(), NOW()),
      (gen_random_uuid(), 'footer_blurb', 'Footer blurb', 'Site', 'textarea', 'High-trust commuter carpooling for Kenyan routes. Verified drivers, a 4-digit handshake and zero-escrow Lipa na Pochi payments.', NOW(), NOW()),
      (gen_random_uuid(), 'support_email', 'Support email', 'Site', 'text', 'support@virtualstage.co.ke', NOW(), NOW())
    ON CONFLICT (key) DO NOTHING
    """)
  end

  def down do
    drop table(:cms_contents)
  end
end
