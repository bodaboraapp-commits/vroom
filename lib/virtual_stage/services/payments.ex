defmodule VirtualStage.Services.Payments do
  @moduledoc """
  Stage fee payment behaviour (M-Pesa STK Push only). Fuel money never touches
  the platform: travelers pay drivers directly at the stage after the PIN.
  """

  @type checkout :: %{
          required(:checkout_request_id) => String.t(),
          optional(:merchant_request_id) => String.t() | nil,
          optional(:customer_message) => String.t() | nil
        }

  @callback stk_push(
              phone :: String.t(),
              amount :: Decimal.t(),
              account_ref :: String.t(),
              description :: String.t()
            ) :: {:ok, checkout()} | {:error, term()}

  def stk_push(phone, amount, account_ref, description) do
    VirtualStage.Services.impl(:payments).stk_push(phone, amount, account_ref, description)
  end

  def format_kes(%Decimal{} = amount) do
    amount |> Decimal.round(0) |> Decimal.to_string(:normal)
  end
end

defmodule VirtualStage.Services.Payments.Simulated do
  @moduledoc """
  Deterministic local STK push used in dev and tests. The checkout request is
  stored by `Billing` and can be confirmed with the "simulate M-Pesa" action,
  which exercises exactly the same code path as the Daraja webhook.
  """

  @behaviour VirtualStage.Services.Payments

  require Logger

  @impl true
  def stk_push(phone, amount, account_ref, description) do
    checkout_request_id = "ws_CO_SIM_" <> random_suffix()
    merchant_request_id = "SIM_REQ_" <> random_suffix()

    Logger.info(
      "[M-PESA] simulated STK push #{VirtualStage.Services.Payments.format_kes(amount)} KES " <>
        "to #{phone} (#{account_ref}) - #{description}"
    )

    {:ok,
     %{
       checkout_request_id: checkout_request_id,
       merchant_request_id: merchant_request_id,
       customer_message: "Simulated STK push sent to #{phone}"
     }}
  end

  defp random_suffix do
    :crypto.strong_rand_bytes(9) |> Base.encode16(case: :lower)
  end
end

defmodule VirtualStage.Services.Payments.Daraja do
  @moduledoc """
  Safaricom Daraja API client: OAuth token caching plus STK Push.

  Configured under `config :virtual_stage, :daraja` (see config/runtime.exs).
  """

  @behaviour VirtualStage.Services.Payments

  require Logger

  @token_key {__MODULE__, :token}
  @token_margin_seconds 60

  @impl true
  def stk_push(phone, amount, account_ref, description) do
    config = Application.get_env(:virtual_stage, :daraja, [])

    with {:ok, token} <- access_token(config),
         {:ok, body} <- do_stk_push(config, token, phone, amount, account_ref, description) do
      {:ok,
       %{
         checkout_request_id: body["CheckoutRequestID"],
         merchant_request_id: body["MerchantRequestID"],
         customer_message: body["CustomerMessage"]
       }}
    end
  end

  defp access_token(config) do
    now = System.monotonic_time(:second)

    case :persistent_term.get(@token_key, nil) do
      %{token: token, expires_at: expires_at} when expires_at > now ->
        {:ok, token}

      _ ->
        fetch_token(config)
    end
  end

  defp fetch_token(config) do
    auth = Base.encode64("#{config[:consumer_key]}:#{config[:consumer_secret]}")

    case Req.get(config[:base_url] <> "/oauth/v1/generate?grant_type=client_credentials",
           headers: [{"Authorization", "Basic " <> auth}],
           receive_timeout: 15_000
         ) do
      {:ok, %{status: 200, body: body}} ->
        token = body["access_token"]
        expires_in = body["expires_in"] || 3_599

        :persistent_term.put(@token_key, %{
          token: token,
          expires_at: System.monotonic_time(:second) + expires_in - @token_margin_seconds
        })

        {:ok, token}

      {:ok, other} ->
        Logger.error("[M-PESA] token request failed: #{inspect(other)}")
        {:error, :mpesa_auth_failed}

      {:error, reason} ->
        Logger.error("[M-PESA] token request error: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp do_stk_push(config, token, phone, amount, account_ref, description) do
    timestamp = Calendar.strftime(DateTime.utc_now(), "%Y%m%d%H%M%S")

    password =
      Base.encode64("#{config[:shortcode]}#{config[:passkey]}#{timestamp}")

    payload = %{
      BusinessShortCode: config[:shortcode],
      Password: password,
      Timestamp: timestamp,
      TransactionType: config[:transaction_type] || "CustomerPayBillOnline",
      Amount: VirtualStage.Services.Payments.format_kes(amount),
      PartyA: phone,
      PartyB: config[:shortcode],
      PhoneNumber: phone,
      CallBackURL: config[:callback_url],
      AccountReference: account_ref,
      TransactionDesc: description
    }

    case Req.post(config[:base_url] <> "/mpesa/stkpush/v1/processrequest",
           json: payload,
           headers: [{"Authorization", "Bearer " <> token}],
           receive_timeout: 20_000
         ) do
      {:ok, %{status: 200, body: %{"ResponseCode" => "0"} = body}} ->
        {:ok, body}

      {:ok, %{status: 200, body: body}} ->
        Logger.error("[M-PESA] STK rejected: #{inspect(body)}")
        {:error, {:stk_rejected, body["errorMessage"] || body["ResponseDescription"]}}

      {:ok, other} ->
        Logger.error("[M-PESA] STK request failed: #{inspect(other)}")
        {:error, :stk_failed}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
