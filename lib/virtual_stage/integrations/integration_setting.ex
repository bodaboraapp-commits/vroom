defmodule VirtualStage.Integrations.IntegrationSetting do
  @moduledoc """
  Per-provider credentials for sandbox and production environments.

  Keys are encrypted at rest. The active environment determines which key the
  runtime client uses, while both environments remain editable in the console.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "integration_settings" do
    field :provider, :string
    field :active_environment, :string, default: "sandbox"

    field :sandbox_key_encrypted, :string
    field :production_key_encrypted, :string
    field :sandbox_secret_encrypted, :string
    field :production_secret_encrypted, :string
    field :sandbox_passkey_encrypted, :string
    field :production_passkey_encrypted, :string
    field :sandbox_shortcode, :string
    field :production_shortcode, :string
    field :sandbox_callback_url, :string
    field :production_callback_url, :string

    # Daraja Buy Goods keeps the store number as BusinessShortCode and the Till
    # as PartyB, so they are stored separately from the shortcode.
    field :sandbox_party_b, :string
    field :production_party_b, :string
    field :sandbox_transaction_type, :string
    field :production_transaction_type, :string

    # Virtual fields let admins replace a key without ever reading it back.
    field :sandbox_key, :string, virtual: true
    field :production_key, :string, virtual: true
    field :sandbox_secret, :string, virtual: true
    field :production_secret, :string, virtual: true
    field :sandbox_passkey, :string, virtual: true
    field :production_passkey, :string, virtual: true

    field :sandbox_base_url, :string
    field :production_base_url, :string
    field :sandbox_model, :string
    field :production_model, :string
    field :sandbox_vendor, :string
    field :production_vendor, :string

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for provider credentials. Provider itself is set by the context."
  def changeset(setting, attrs) do
    setting
    |> cast(attrs, [
      :active_environment,
      :sandbox_key,
      :production_key,
      :sandbox_base_url,
      :production_base_url,
      :sandbox_model,
      :production_model,
      :sandbox_vendor,
      :production_vendor,
      :sandbox_secret,
      :production_secret,
      :sandbox_passkey,
      :production_passkey,
      :sandbox_shortcode,
      :production_shortcode,
      :sandbox_callback_url,
      :production_callback_url,
      :sandbox_party_b,
      :production_party_b,
      :sandbox_transaction_type,
      :production_transaction_type
    ])
    |> validate_inclusion(:active_environment, ["sandbox", "production"])
    |> validate_inclusion(
      :sandbox_transaction_type,
      ["CustomerPayBillOnline", "CustomerBuyGoodsOnline"],
      allow_nil: true
    )
    |> validate_inclusion(
      :production_transaction_type,
      ["CustomerPayBillOnline", "CustomerBuyGoodsOnline"],
      allow_nil: true
    )
    |> validate_length(:sandbox_key, max: 4_096)
    |> validate_length(:production_key, max: 4_096)
  end
end
