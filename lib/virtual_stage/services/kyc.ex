defmodule VirtualStage.Services.Kyc do
  @moduledoc """
  Third party selfie KYC behaviour (Smile ID SmartSelfie + ID document match).

  The webhook handler verifies the HMAC signature before any state changes, and
  broadcasts the result so the verification LiveView can advance automatically.
  """

  @callback verification_params(user :: VirtualStage.Accounts.User.t()) ::
              {:ok, map()} | {:error, term()}

  @callback verify_webhook(raw_body :: binary(), signature :: String.t() | nil) ::
              :ok | {:error, term()}

  def verification_params(user) do
    VirtualStage.Services.impl(:kyc).verification_params(user)
  end

  def verify_webhook(raw_body, signature) do
    VirtualStage.Services.impl(:kyc).verify_webhook(raw_body, signature)
  end
end

defmodule VirtualStage.Services.Kyc.Simulated do
  @moduledoc """
  Local KYC simulator. The verify screen shows a "simulate approval" action that
  applies the same `Accounts.apply_kyc_webhook/1` code path as Smile ID.
  """

  @behaviour VirtualStage.Services.Kyc

  @impl true
  def verification_params(user) do
    {:ok,
     %{
       provider: "simulated",
       ref: "SIM-KYC-" <> String.slice(user.id, 0, 8),
       sdk_url: nil
     }}
  end

  @impl true
  def verify_webhook(_raw_body, _signature), do: :ok
end

defmodule VirtualStage.Services.Kyc.SmileId do
  @moduledoc """
  Smile ID Web SDK parameters and HMAC verified webhooks.

  Smile ID signs webhook bodies with HMAC-SHA256 using the API key. The signature
  is compared in constant time before the payload is trusted.
  """

  @behaviour VirtualStage.Services.Kyc

  @impl true
  def verification_params(user) do
    config = Application.get_env(:virtual_stage, :smile_id, [])
    partner_id = config[:partner_id]

    if partner_id in [nil, ""] do
      {:error, :not_configured}
    else
      timestamp = Calendar.strftime(DateTime.utc_now(), "%Y%m%d%H%M%S")

      signature =
        hmac(config[:api_key], partner_id <> ":" <> timestamp)
        |> Base.encode16(case: :lower)

      {:ok,
       %{
         provider: "smile_id",
         partner_id: partner_id,
         ref: user.id,
         timestamp: timestamp,
         signature: signature,
         callback_url: config[:callback_url],
         sdk_url: config[:sdk_url] || "https://smileid.xyz"
       }}
    end
  end

  @impl true
  def verify_webhook(raw_body, signature) do
    config = Application.get_env(:virtual_stage, :smile_id, [])
    expected = hmac(config[:api_key], raw_body) |> Base.encode16(case: :lower)

    cond do
      signature in [nil, ""] ->
        {:error, :missing_signature}

      byte_size(signature) != byte_size(expected) ->
        {:error, :invalid_signature}

      Plug.Crypto.secure_compare(String.downcase(signature), expected) ->
        :ok

      true ->
        {:error, :invalid_signature}
    end
  end

  def sign(raw_body) do
    Application.get_env(:virtual_stage, :smile_id, [])[:api_key]
    |> hmac(raw_body)
    |> Base.encode16(case: :lower)
  end

  defp hmac(nil, _data), do: :crypto.strong_rand_bytes(32)

  defp hmac(key, data) do
    :crypto.mac(:hmac, :sha256, key, data)
  end
end
