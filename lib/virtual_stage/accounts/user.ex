defmodule VirtualStage.Accounts.User do
  @moduledoc """
  A commuter account. Phone number is the identity; every user can act as a
  traveler and, once selfie-verified and with a vehicle, as a driver.

  `ai_review_summary` is the one line trust summary refreshed by
  `VirtualStage.Workers.SummarizeReviewsWorker` after new ratings.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @vibe_tags ["Quiet Ride", "Chatty", "Music On", "AC On", "No Smoking"]
  @genders [:male, :female, :other]

  schema "users" do
    field :full_name, :string
    field :phone_number, :string
    field :pochi_phone_number, :string
    field :saved_mpesa_phone, :string
    field :notification_preferences, :map, default: %{}
    field :role, Ecto.Enum, values: [:user, :admin], default: :user
    field :gender, Ecto.Enum, values: @genders
    field :avatar_url, :string
    field :avatar_data, :binary
    field :avatar_content_type, :string
    field :vibe_tags, {:array, :string}, default: []
    field :ai_review_summary, :string

    field :kyc_status, Ecto.Enum,
      values: [:unverified, :pending, :verified, :failed],
      default: :unverified

    field :kyc_provider_ref, :string
    field :verified_org_domain, :string
    field :wallet_balance_kes, :decimal, default: Decimal.new("0.00")
    field :free_traveler_credits, :integer, default: 0
    field :free_driver_credits, :integer, default: 0
    field :push_subscription, :map
    field :rating_avg, :decimal, default: Decimal.new("5.00")
    field :rating_count, :integer, default: 0
    field :total_co2_saved_kg, :decimal, default: Decimal.new("0.00")
    field :total_shared_rides, :integer, default: 0

    has_many :vehicles, VirtualStage.Transit.Vehicle, foreign_key: :driver_id
    has_many :trips, VirtualStage.Transit.Trip, foreign_key: :driver_id

    timestamps(type: :utc_datetime_usec)
  end

  def vibe_tags, do: @vibe_tags

  @doc """
  Registration changeset used when a phone number first signs in.
  """
  def registration_changeset(phone_number, attrs \\ %{}) do
    %__MODULE__{}
    |> cast(attrs, [:full_name])
    |> put_change(:phone_number, phone_number)
    |> validate_required([:phone_number])
    |> validate_format(:phone_number, ~r/^\+254\d{9}$/)
    |> validate_required([:full_name])
  end

  @doc """
  Profile setup / settings changeset.
  """
  def profile_changeset(user, attrs) do
    user
    |> cast(attrs, [
      :full_name,
      :gender,
      :avatar_url,
      :vibe_tags,
      :pochi_phone_number,
      :verified_org_domain
    ])
    |> validate_required([:full_name])
    |> validate_length(:full_name, min: 2, max: 80)
    |> validate_inclusion(:gender, @genders)
    |> validate_vibe_tags()
    |> validate_pochi_phone()
    |> validate_org_domain()
  end

  def kyc_changeset(user, attrs) do
    user
    |> cast(attrs, [:kyc_status, :kyc_provider_ref])
    |> validate_inclusion(:kyc_status, [:unverified, :pending, :verified, :failed])
  end

  defp validate_vibe_tags(changeset) do
    validate_change(changeset, :vibe_tags, fn :vibe_tags, tags ->
      unknown = Enum.reject(tags, &(&1 in @vibe_tags))

      if unknown == [] do
        []
      else
        [vibe_tags: "unknown vibe tags: #{Enum.join(unknown, ", ")}"]
      end
    end)
  end

  defp validate_pochi_phone(changeset) do
    case get_field(changeset, :pochi_phone_number) do
      nil ->
        changeset

      "" ->
        put_change(changeset, :pochi_phone_number, nil)

      phone ->
        normalized = VirtualStage.Accounts.normalize_phone(phone)

        if Regex.match?(~r/^\+254\d{9}$/, normalized) do
          put_change(changeset, :pochi_phone_number, normalized)
        else
          add_error(changeset, :pochi_phone_number, "must be a Kenyan number, e.g. +254712345678")
        end
    end
  end

  defp validate_org_domain(changeset) do
    case get_field(changeset, :verified_org_domain) do
      nil ->
        changeset

      domain ->
        if Regex.match?(~r/^[a-z0-9.-]+\.[a-z]{2,}$/i, domain) do
          changeset
        else
          add_error(changeset, :verified_org_domain, "must be a valid email domain")
        end
    end
  end
end
