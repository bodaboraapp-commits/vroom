defmodule VirtualStage.Integrations.FirebaseSetting do
  @moduledoc """
  Admin-managed Firebase Web SDK configuration for the production rider login.
  Public web config is stored normally; the optional service-account JSON is
  encrypted before it touches the database.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "firebase_settings" do
    field :enabled, :boolean, default: true
    field :project_id, :string
    field :web_api_key, :string
    field :auth_domain, :string
    field :storage_bucket, :string
    field :messaging_sender_id, :string
    field :app_id, :string
    field :measurement_id, :string
    field :recaptcha_site_key, :string
    field :service_account_encrypted, :string
    # Write-only form field; never populated from the database.
    field :service_account_json, :string, virtual: true

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(setting \\ %__MODULE__{}, attrs) do
    setting
    |> cast(attrs, [
      :enabled,
      :project_id,
      :web_api_key,
      :auth_domain,
      :storage_bucket,
      :messaging_sender_id,
      :app_id,
      :measurement_id,
      :recaptcha_site_key,
      :service_account_json
    ])
    |> validate_required([:project_id, :web_api_key, :auth_domain, :app_id])
    |> validate_format(:project_id, ~r/^[a-z0-9-]+$/, message: "must be a Firebase project ID")
    |> update_change(:project_id, &String.trim/1)
    |> update_change(:web_api_key, &String.trim/1)
    |> update_change(:auth_domain, &String.trim/1)
    |> update_change(:app_id, &String.trim/1)
  end
end
