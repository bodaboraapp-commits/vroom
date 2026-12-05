defmodule VirtualStage.Repo.Migrations.CreateContactMessages do
  use Ecto.Migration

  def change do
    create table(:contact_messages, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :contact, :string, null: false
      add :message, :text, null: false
      add :status, :string, null: false, default: "new"

      timestamps(type: :utc_datetime_usec)
    end
  end
end
