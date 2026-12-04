defmodule VirtualStage.Repo.Migrations.CreateFirebaseSettings do
  use Ecto.Migration

  def up do
    create table(:firebase_settings, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :enabled, :boolean, null: false, default: true
      add :project_id, :string
      add :web_api_key, :string
      add :auth_domain, :string
      add :storage_bucket, :string
      add :messaging_sender_id, :string
      add :app_id, :string
      add :measurement_id, :string
      add :recaptcha_site_key, :string
      add :service_account_encrypted, :text
      timestamps(type: :utc_datetime_usec)
    end

    execute("""
    INSERT INTO firebase_settings (
      id, enabled, project_id, web_api_key, auth_domain, storage_bucket,
      messaging_sender_id, app_id, measurement_id, inserted_at, updated_at
    )
    VALUES (
      gen_random_uuid(),
      true,
      'komiuta',
      'AIzaSyCf-VjXL9pTY_hnHOUsd4ZX2vBLeW-_jVg',
      'komiuta.firebaseapp.com',
      'komiuta.firebasestorage.app',
      '99186909972',
      '1:99186909972:web:012ddc157385315eb91801',
      'G-3DRH5CC5XL',
      (NOW() AT TIME ZONE 'UTC'), (NOW() AT TIME ZONE 'UTC')
    )
    ON CONFLICT DO NOTHING
    """)
  end

  def down do
    drop table(:firebase_settings)
  end
end
