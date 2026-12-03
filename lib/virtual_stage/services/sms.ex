defmodule VirtualStage.Services.Sms do
  @moduledoc """
  SMS delivery behaviour. The live implementation uses Africa's Talking; the
  console implementation logs the message so dev and tests need no credentials.
  """

  @callback send_sms(to :: String.t(), message :: String.t()) :: :ok | {:error, term()}

  def send_sms(to, message) do
    VirtualStage.Services.impl(:sms).send_sms(to, message)
  end
end

defmodule VirtualStage.Services.Sms.Console do
  @moduledoc false
  @behaviour VirtualStage.Services.Sms

  require Logger

  @impl true
  def send_sms(to, message) do
    Logger.info("[SMS] to=#{to} body=#{message}")
    :ok
  end
end

defmodule VirtualStage.Services.Sms.AfricasTalking do
  @moduledoc """
  Africa's Talking bulk SMS client used for login OTPs and match alerts.
  """

  @behaviour VirtualStage.Services.Sms

  require Logger

  @default_url "https://api.africastalking.com/version1/messaging"

  @impl true
  def send_sms(to, message) do
    config = Application.get_env(:virtual_stage, :africas_talking, [])
    api_key = config[:api_key]
    username = config[:username] || "sandbox"

    if is_nil(api_key) or api_key == "" do
      Logger.warning("[SMS] Africa's Talking credentials missing, message not sent to #{to}")
      {:error, :not_configured}
    else
      body =
        URI.encode_query(%{
          username: username,
          to: to,
          message: message,
          from: config[:sender_id] || ""
        })

      case Req.post(config[:url] || @default_url,
             headers: [
               {"apiKey", api_key},
               {"Content-Type", "application/x-www-form-urlencoded"}
             ],
             body: body,
             receive_timeout: 10_000
           ) do
        {:ok, %{status: status}} when status in 200..299 ->
          :ok

        {:ok, %{status: status, body: response}} ->
          Logger.error(
            "[SMS] Africa's Talking rejected message (#{status}): #{inspect(response)}"
          )

          {:error, {:provider_error, status}}

        {:error, reason} ->
          Logger.error("[SMS] Africa's Talking request failed: #{inspect(reason)}")
          {:error, reason}
      end
    end
  end
end
