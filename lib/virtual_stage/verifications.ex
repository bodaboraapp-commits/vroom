defmodule VirtualStage.Verifications do
  @moduledoc """
  Driver verification submissions: National ID (front and back), a live selfie,
  a photo of the car with the number plate visible, and a simulated liveness
  check. Submissions wait for the simulated AI review in the admin console.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.{Accounts, Repo}
  alias VirtualStage.Verifications.DriverVerification

  @pubsub VirtualStage.PubSub
  @image_fields %{
    "id-front" => {:id_front, :id_front_type},
    "id-back" => {:id_back, :id_back_type},
    "selfie" => {:selfie, :selfie_type},
    "car-plate" => {:car_plate, :car_plate_type}
  }

  def image_kinds, do: Map.keys(@image_fields)

  def submit(%Accounts.User{} = user, attrs) do
    attrs =
      Map.merge(attrs, %{
        "user_id" => user.id,
        "status" => :pending,
        "submitted_at" => DateTime.utc_now()
      })

    case %DriverVerification{} |> DriverVerification.changeset(attrs) |> Repo.insert() do
      {:ok, verification} ->
        {:ok, _user} =
          Accounts.apply_kyc_webhook(%{"user_id" => user.id, "status" => "pending"})

        Phoenix.PubSub.broadcast(@pubsub, "driver_verifications", {:submitted, verification})
        {:ok, verification}

      {:error, _} = error ->
        error
    end
  end

  @doc "Public vehicle photo generated from the latest approved verification."
  def verified_vehicle_photo_url(user_id) do
    case latest_approved_for_user(user_id) do
      nil -> nil
      verification -> "/driver-photo/#{user_id}?v=#{verification.id}"
    end
  end

  def latest_approved_for_user(user_id) do
    Repo.one(
      from v in DriverVerification,
        where: v.user_id == ^user_id and v.status == :approved,
        order_by: [desc: v.reviewed_at, desc: v.inserted_at],
        limit: 1
    )
  end

  def public_vehicle_image(user_id) do
    case latest_approved_for_user(user_id) do
      nil ->
        :error

      verification ->
        case image(verification, "car-plate") do
          {:ok, _data, _type} = image -> image
          _ -> image(verification, "selfie")
        end
    end
  end

  def latest_for_user(user_id) do
    Repo.one(
      from v in DriverVerification,
        where: v.user_id == ^user_id,
        order_by: [desc: v.inserted_at],
        limit: 1
    )
  end

  def get_verification!(id) do
    Repo.get!(DriverVerification, id)
    |> Repo.preload([:user, :reviewer])
  end

  def list_verifications do
    Repo.all(
      from v in DriverVerification,
        order_by: [desc: v.inserted_at],
        preload: [:user, :reviewer]
    )
  end

  def pending_count,
    do: Repo.aggregate(from(v in DriverVerification, where: v.status == :pending), :count)

  def stats do
    %{
      total: Repo.aggregate(DriverVerification, :count),
      pending: Repo.aggregate(from(v in DriverVerification, where: v.status == :pending), :count),
      approved:
        Repo.aggregate(from(v in DriverVerification, where: v.status == :approved), :count),
      rejected:
        Repo.aggregate(from(v in DriverVerification, where: v.status == :rejected), :count)
    }
  end

  @doc "Stores the simulated AI findings for a pending submission."
  def save_ai_review(verification, review, confidence) do
    verification
    |> Ecto.Changeset.change(ai_review: review, ai_confidence: confidence)
    |> Repo.update()
  end

  def approve(verification, %Accounts.User{} = reviewer, notes \\ nil) do
    {:ok, updated} =
      verification
      |> Ecto.Changeset.change(
        status: :approved,
        reviewer_id: reviewer.id,
        reviewed_at: DateTime.utc_now(),
        notes: notes
      )
      |> Repo.update()

    {:ok, _user} =
      Accounts.apply_kyc_webhook(%{
        "user_id" => verification.user_id,
        "status" => "verified",
        "kyc_provider_ref" => "ai-review-#{verification.id}"
      })

    broadcast(updated, :approved)
    apply_vehicle_photo(updated)
    {:ok, updated}
  end

  def reject(verification, %Accounts.User{} = reviewer, notes \\ nil) do
    {:ok, updated} =
      verification
      |> Ecto.Changeset.change(
        status: :rejected,
        reviewer_id: reviewer.id,
        reviewed_at: DateTime.utc_now(),
        notes: notes
      )
      |> Repo.update()

    {:ok, _user} =
      Accounts.apply_kyc_webhook(%{
        "user_id" => verification.user_id,
        "status" => "failed",
        "kyc_provider_ref" => "ai-review-#{verification.id}"
      })

    broadcast(updated, :rejected)
    {:ok, updated}
  end

  @doc """
  Deletes every identity/vehicle document for a driver and resets KYC so the
  driver is forced through `/driver/verify` again. Also clears the vehicle's
  approved car photo so a stale approved image cannot remain visible.
  """
  def delete_docs_for_user(user_id) do
    case Accounts.get_user(user_id) do
      nil ->
        {:error, :user_not_found}

      user ->
        case Repo.transaction(fn ->
               {deleted, _} =
                 Repo.delete_all(from v in DriverVerification, where: v.user_id == ^user_id)

               {:ok, updated_user} = Accounts.reset_kyc(user)

               Repo.update_all(
                 from(v in VirtualStage.Transit.Vehicle, where: v.driver_id == ^user_id),
                 set: [car_photo_url: "/images/logo.svg", ai_verified_plate: false]
               )

               {deleted, updated_user}
             end) do
          {:ok, {deleted, updated_user}} ->
            Phoenix.PubSub.broadcast(@pubsub, "driver_verifications", {:docs_deleted, user_id})

            Phoenix.PubSub.broadcast(
              @pubsub,
              "driver_verification:#{user_id}",
              {:verification_status, :reset, nil}
            )

            {:ok, deleted, updated_user}

          {:error, _reason, _value, _changes} ->
            {:error, :delete_failed}
        end
    end
  end

  def image(verification, kind) do
    case Map.fetch(@image_fields, kind) do
      {:ok, {data_field, type_field}} ->
        data = Map.get(verification, data_field)
        type = Map.get(verification, type_field) || "image/jpeg"

        if is_binary(data) and data != "", do: {:ok, data, type}, else: :error

      :error ->
        :error
    end
  end

  defp apply_vehicle_photo(verification) do
    url = "/driver-photo/#{verification.user_id}?v=#{verification.id}"

    Repo.update_all(
      from(v in VirtualStage.Transit.Vehicle, where: v.driver_id == ^verification.user_id),
      set: [car_photo_url: url, ai_verified_plate: true]
    )
  end

  defp broadcast(verification, event) do
    Phoenix.PubSub.broadcast(
      @pubsub,
      "driver_verification:#{verification.user_id}",
      {:verification_status, event, verification}
    )

    Phoenix.PubSub.broadcast(@pubsub, "driver_verifications", {:reviewed, verification})
  end
end
