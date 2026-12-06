defmodule VirtualStage.Accounts do
  @moduledoc """
  Phone-OTP authentication, commuter profiles, selfie KYC state and driver
  payout (Lipa na Pochi) details.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Repo
  alias VirtualStage.Accounts.{PhoneOtp, User}
  alias VirtualStage.Billing

  @otp_ttl_minutes 5
  @max_otp_attempts 5

  ## Phone normalisation

  @doc """
  Normalises Kenyan phone formats to E.164 (`+2547XXXXXXXX`).

      iex> VirtualStage.Accounts.normalize_phone("0712 345 678")
      "+254712345678"

      iex> VirtualStage.Accounts.normalize_phone("254712345678")
      "+254712345678"
  """
  def normalize_phone(phone) when is_binary(phone) do
    digits = String.replace(phone, ~r/[^0-9+]/, "")

    cond do
      String.starts_with?(digits, "+254") and byte_size(digits) == 13 ->
        digits

      String.starts_with?(digits, "254") and byte_size(digits) == 12 ->
        "+" <> digits

      String.starts_with?(digits, "0") and byte_size(digits) == 10 ->
        "+254" <> String.slice(digits, 1, 9)

      String.starts_with?(digits, "7") and byte_size(digits) == 9 ->
        "+254" <> digits

      true ->
        digits
    end
  end

  def normalize_phone(_), do: nil

  def valid_phone?(phone), do: is_binary(phone) and Regex.match?(~r/^\+254\d{9}$/, phone)

  ## Notification preferences

  @default_notification_preferences %{"push" => true, "sms" => true, "route_alerts" => true}

  def default_notification_preferences, do: @default_notification_preferences

  def notification_preferences(%User{} = user) do
    Map.merge(
      @default_notification_preferences,
      normalize_preferences(user.notification_preferences)
    )
  end

  def notification_enabled?(%User{} = user, channel) do
    Map.get(notification_preferences(user), to_string(channel), true)
  end

  def update_notification_preferences(%User{} = user, attrs) do
    attrs = Map.new(attrs, fn {key, value} -> {to_string(key), parse_boolean(value)} end)
    prefs = Map.merge(notification_preferences(user), attrs)

    user
    |> Ecto.Changeset.change(notification_preferences: prefs)
    |> Repo.update()
  end

  defp normalize_preferences(nil), do: %{}

  defp normalize_preferences(prefs) when is_map(prefs) do
    Map.new(prefs, fn {key, value} -> {to_string(key), parse_boolean(value)} end)
  end

  defp normalize_preferences(_), do: %{}

  defp parse_boolean(true), do: true
  defp parse_boolean("true"), do: true
  defp parse_boolean("on"), do: true
  defp parse_boolean(1), do: true
  defp parse_boolean(_), do: false

  ## OTP login

  @doc """
  Generates a fresh 6 digit OTP for the phone number and delivers it via the
  configured SMS provider. Returns `{:ok, code}` where the code is used by the
  LiveView to render a dev hint outside production.
  """
  def send_otp(phone) do
    phone = normalize_phone(phone)

    if valid_phone?(phone) do
      code = generate_otp()
      expires_at = DateTime.add(DateTime.utc_now(), @otp_ttl_minutes * 60, :second)

      Repo.delete_all(from o in PhoneOtp, where: o.phone_number == ^phone)

      {:ok, _otp} =
        %PhoneOtp{}
        |> PhoneOtp.changeset(%{
          phone_number: phone,
          otp_hash: Bcrypt.hash_pwd_salt(code),
          expires_at: expires_at,
          attempts: 0
        })
        |> Repo.insert()

      case VirtualStage.Services.Sms.send_sms(phone, otp_message(code)) do
        :ok -> {:ok, code}
        {:error, reason} -> {:error, {:sms_failed, reason}}
      end
    else
      {:error, :invalid_phone}
    end
  end

  def otp_message(code) do
    "Vroom: your login code is #{code}. It expires in 5 minutes. Never share it."
  end

  @doc """
  Verifies a login code. On success the user is created on first login with the
  launch offer credits applied.
  """
  def verify_otp(phone, code) do
    phone = normalize_phone(phone)

    with true <- valid_phone?(phone) || {:error, :invalid_phone},
         %PhoneOtp{} = otp <- latest_otp(phone) || {:error, :not_requested},
         :ok <- check_attempts(otp),
         :ok <- check_expiry(otp),
         :ok <- check_code(otp, code) do
      Repo.delete_all(from o in PhoneOtp, where: o.phone_number == ^phone)
      user = get_or_create_user(phone)
      {:ok, user}
    else
      {:error, :invalid_code} ->
        bump_attempts(phone)
        {:error, :invalid_code, attempts_left(phone)}

      {:error, _reason} = error ->
        error
    end
  end

  defp latest_otp(phone) do
    Repo.one(
      from o in PhoneOtp,
        where: o.phone_number == ^phone,
        order_by: [desc: o.inserted_at],
        limit: 1
    )
  end

  defp check_attempts(%PhoneOtp{attempts: attempts}) when attempts >= @max_otp_attempts,
    do: {:error, :too_many_attempts}

  defp check_attempts(_otp), do: :ok

  defp check_expiry(%PhoneOtp{expires_at: expires_at}) do
    if DateTime.compare(expires_at, DateTime.utc_now()) == :gt do
      :ok
    else
      {:error, :expired}
    end
  end

  defp check_code(%PhoneOtp{otp_hash: hash}, code) when is_binary(code) do
    if Bcrypt.verify_pass(String.trim(code), hash), do: :ok, else: {:error, :invalid_code}
  end

  defp check_code(_otp, _code), do: {:error, :invalid_code}

  defp bump_attempts(phone) do
    Repo.update_all(from(o in PhoneOtp, where: o.phone_number == ^phone),
      inc: [attempts: 1]
    )
  end

  defp attempts_left(phone) do
    case latest_otp(phone) do
      nil -> 0
      otp -> max(@max_otp_attempts - otp.attempts, 0)
    end
  end

  def generate_otp do
    :crypto.strong_rand_bytes(4)
    |> :crypto.bytes_to_integer()
    |> rem(1_000_000)
    |> Integer.to_string()
    |> String.pad_leading(6, "0")
  end

  ## Users

  def get_or_create_user(phone) do
    case Repo.get_by(User, phone_number: phone) do
      %User{} = user ->
        user

      nil ->
        settings = Billing.get_settings()

        credits =
          if settings.launch_offer_active do
            %{
              free_traveler_credits: settings.launch_free_traveler_swipes,
              free_driver_credits: settings.launch_free_driver_matches
            }
          else
            %{}
          end

        User.registration_changeset(phone, %{full_name: "New commuter"})
        |> Ecto.Changeset.change(credits)
        |> Repo.insert!()
    end
  end

  def get_user(id), do: Repo.get(User, id)
  def get_user!(id), do: Repo.get!(User, id)
  def get_user_by_phone(phone), do: Repo.get_by(User, phone_number: normalize_phone(phone))

  def update_profile(%User{} = user, attrs) do
    user
    |> User.profile_changeset(attrs)
    |> Repo.update()
  end

  @doc "Stores a passport/profile photo and points avatar_url at its public route."
  def update_avatar(%User{} = user, data, content_type)
      when is_binary(data) and is_binary(content_type) do
    version = System.unique_integer([:positive])

    user
    |> Ecto.Changeset.change(
      avatar_data: data,
      avatar_content_type: content_type,
      avatar_url: "/avatars/#{user.id}?v=#{version}"
    )
    |> Repo.update()
  end

  def update_pochi(%User{} = user, pochi_phone_number) do
    user
    |> User.profile_changeset(%{pochi_phone_number: pochi_phone_number})
    |> Repo.update()
  end

  @doc "Persists the M-Pesa number used for STK pushes, separate from the login number."
  def save_mpesa_phone(%User{} = user, phone) do
    normalized = normalize_phone(phone)

    if valid_phone?(normalized) do
      user
      |> Ecto.Changeset.change(saved_mpesa_phone: normalized)
      |> Repo.update()
    else
      {:error, :invalid_phone}
    end
  end

  def clear_mpesa_phone(%User{} = user) do
    user
    |> Ecto.Changeset.change(saved_mpesa_phone: nil)
    |> Repo.update()
  end

  @doc "Clears identity verification so the driver must repeat the process."
  def reset_kyc(%User{} = user) do
    case user
         |> User.kyc_changeset(%{kyc_status: :unverified, kyc_provider_ref: nil})
         |> Repo.update() do
      {:ok, updated} ->
        Phoenix.PubSub.broadcast(
          VirtualStage.PubSub,
          "kyc:#{updated.id}",
          {:kyc_updated, updated}
        )

        {:ok, updated}

      error ->
        error
    end
  end

  def mark_kyc(%User{} = user, status, provider_ref \\ nil)
      when status in [:pending, :verified, :failed] do
    user
    |> User.kyc_changeset(%{
      kyc_status: status,
      kyc_provider_ref: provider_ref || user.kyc_provider_ref
    })
    |> Repo.update()
  end

  @doc """
  Applies a Smile ID KYC webhook payload. The caller (WebhookController) has
  already verified the HMAC signature. Idempotent: re-applying the same payload
  produces the same state.
  """
  def apply_kyc_webhook(%{"user_id" => user_id, "status" => status} = payload) do
    provider_ref = payload["kyc_provider_ref"] || payload["job_id"]

    with %User{} = user <- get_user(user_id),
         {:ok, status} <- cast_kyc_status(status),
         {:ok, user} <- mark_kyc(user, status, provider_ref) do
      Phoenix.PubSub.broadcast(
        VirtualStage.PubSub,
        "kyc:#{user.id}",
        {:kyc_updated, user}
      )

      {:ok, user}
    else
      nil -> {:error, :user_not_found}
      {:error, _} = error -> error
    end
  end

  defp cast_kyc_status(status) when status in ["verified", :verified, "approved", "Approved"],
    do: {:ok, :verified}

  defp cast_kyc_status(status) when status in ["pending", :pending], do: {:ok, :pending}

  defp cast_kyc_status(status) when status in ["failed", :failed, "rejected", "Rejected"],
    do: {:ok, :failed}

  defp cast_kyc_status(_), do: {:error, :unknown_kyc_status}

  def store_push_subscription(%User{} = user, %{"endpoint" => _endpoint} = subscription) do
    user
    |> Ecto.Changeset.change(push_subscription: subscription)
    |> Repo.update()
  end

  def store_push_subscription(_user, _subscription), do: {:error, :invalid_subscription}

  ## Driver helpers

  def verified_driver?(%User{kyc_status: :verified}), do: true
  def verified_driver?(_), do: false

  def driver_ready?(%User{} = user) do
    verified_driver?(user) and
      Repo.exists?(from v in VirtualStage.Transit.Vehicle, where: v.driver_id == ^user.id) and
      not is_nil(user.pochi_phone_number)
  end

  def count_users do
    Repo.aggregate(User, :count)
  end
end
