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
    cond do
      VirtualStage.Integrations.payment_configured?() ->
        VirtualStage.Services.Payments.Daraja.stk_push(phone, amount, account_ref, description)

      Application.get_env(:virtual_stage, :environment) == :test ->
        VirtualStage.Services.impl(:payments).stk_push(phone, amount, account_ref, description)

      true ->
        {:error, :payments_not_configured}
    end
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

  @token_margin_seconds 60

  @impl true
  def stk_push(phone, amount, account_ref, description) do
    config = VirtualStage.Integrations.payment_config()

    # Sandbox mode always charges KES 1 so testers can exercise the full STK
    # flow on a real phone without moving the actual booking amount.
    amount =
      if config[:environment] == :sandbox do
        Decimal.new(1)
      else
        amount
      end

    with {:ok, token} <- access_token(config),
         {:ok, body} <- do_stk_push(config, token, phone, amount, account_ref, description) do
      {:ok,
       %{
         checkout_request_id: body["CheckoutRequestID"],
         merchant_request_id: body["MerchantRequestID"],
         customer_message: body["CustomerMessage"],
         response_payload: body
       }}
    end
  end

  defp token_key(config) do
    {__MODULE__, :token, config[:base_url], config[:consumer_key]}
  end

  @doc """
  Queries an STK Push result. Used as a fallback when Safaricom's callback does
  not reach the app, so a completed payment can still be reconciled.
  """
  def query_stk(checkout_request_id) do
    config = VirtualStage.Integrations.payment_config()

    with {:ok, token} <- access_token(config) do
      timestamp =
        Calendar.strftime(DateTime.add(DateTime.utc_now(), 3 * 3600, :second), "%Y%m%d%H%M%S")

      password = Base.encode64("#{config[:shortcode]}#{config[:passkey]}#{timestamp}")

      payload = %{
        BusinessShortCode: config[:shortcode],
        Password: password,
        Timestamp: timestamp,
        CheckoutRequestID: checkout_request_id
      }

      case Req.post(config[:base_url] <> "/mpesa/stkpushquery/v1/query",
             json: payload,
             headers: [{"Authorization", "Bearer " <> token}],
             receive_timeout: 20_000,
             connect_options: [transport_opts: [cacertfile: ca_bundle()]]
           ) do
        {:ok, %{status: 200, body: body}} when is_map(body) ->
          case body["ResultCode"] do
            nil ->
              {:error, :query_pending}

            code ->
              {:ok,
               %{
                 result_code: parse_result_code(code),
                 result_desc: body["ResultDesc"] || "",
                 raw: body
               }}
          end

        {:ok, %{status: status, body: body}} ->
          Logger.warning("[M-PESA] STK query failed (#{status}): #{inspect(body)}")
          {:error, {:query_failed, status, body}}

        {:error, reason} ->
          Logger.warning("[M-PESA] STK query error: #{inspect(reason)}")
          {:error, reason}
      end
    end
  end

  defp parse_result_code(code) when is_integer(code), do: code

  defp parse_result_code(code) when is_binary(code) do
    case Integer.parse(code) do
      {value, _} -> value
      :error -> -1
    end
  end

  defp parse_result_code(_), do: -1

  defp access_token(config) do
    now = System.monotonic_time(:second)
    token_key = token_key(config)

    case :persistent_term.get(token_key, nil) do
      %{token: token, expires_at: expires_at} when expires_at > now ->
        {:ok, token}

      _ ->
        fetch_token(config, token_key)
    end
  end

  defp fetch_token(config, token_key) do
    auth = Base.encode64("#{config[:consumer_key]}:#{config[:consumer_secret]}")

    case Req.get(config[:base_url] <> "/oauth/v1/generate?grant_type=client_credentials",
           headers: [{"Authorization", "Basic " <> auth}],
           receive_timeout: 15_000,
           connect_options: [transport_opts: [cacertfile: ca_bundle()]]
         ) do
      {:ok, %{status: 200, body: body}} ->
        token = body["access_token"]

        expires_in =
          case body["expires_in"] do
            value when is_integer(value) -> value
            value when is_binary(value) -> String.to_integer(value)
            _ -> 3_599
          end

        :persistent_term.put(token_key, %{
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

  defp normalize_msisdn(phone) do
    digits = String.replace(to_string(phone), ~r/[^0-9]/, "")

    cond do
      String.starts_with?(digits, "0") and byte_size(digits) == 10 ->
        "254" <> String.slice(digits, 1, 9)

      String.starts_with?(digits, "254") and byte_size(digits) == 12 ->
        digits

      String.starts_with?(digits, "7") and byte_size(digits) == 9 ->
        "254" <> digits

      true ->
        digits
    end
  end

  defp ca_bundle do
    [
      System.get_env("CA_BUNDLE_PATH"),
      System.get_env("SSL_CERT_FILE"),
      Path.expand(".runtime/git/ucrt64/etc/ssl/certs/ca-bundle.crt"),
      "/etc/ssl/certs/ca-certificates.crt",
      "/etc/pki/tls/certs/ca-bundle.crt",
      "/usr/local/etc/openssl/cert.pem"
    ]
    |> Enum.find(fn path -> is_binary(path) and path != "" and File.exists?(path) end)
  end

  defp do_stk_push(config, token, phone, amount, account_ref, description) do
    # Daraja expects the timestamp in East Africa Time and the MSISDN as
    # 2547XXXXXXXX without a leading plus.
    timestamp =
      Calendar.strftime(DateTime.add(DateTime.utc_now(), 3 * 3600, :second), "%Y%m%d%H%M%S")

    msisdn = normalize_msisdn(phone)

    password =
      Base.encode64("#{config[:shortcode]}#{config[:passkey]}#{timestamp}")

    payload = %{
      BusinessShortCode: config[:shortcode],
      Password: password,
      Timestamp: timestamp,
      TransactionType: config[:transaction_type] || "CustomerPayBillOnline",
      Amount: VirtualStage.Services.Payments.format_kes(amount),
      PartyA: msisdn,
      PartyB: config[:party_b] || config[:shortcode],
      PhoneNumber: msisdn,
      CallBackURL: config[:callback_url],
      AccountReference: account_ref,
      TransactionDesc: description
    }

    case Req.post(config[:base_url] <> "/mpesa/stkpush/v1/processrequest",
           json: payload,
           headers: [{"Authorization", "Bearer " <> token}],
           receive_timeout: 20_000,
           connect_options: [transport_opts: [cacertfile: ca_bundle()]]
         ) do
      {:ok, %{status: 200, body: %{"ResponseCode" => "0"} = body}} ->
        {:ok, body}

      {:ok, %{status: status, body: body}} when is_map(body) ->
        Logger.error("[M-PESA] STK rejected (#{status}): #{inspect(body)}")

        {:error,
         {:stk_rejected,
          %{
            http_status: status,
            error_code: body["errorCode"] || body["ResponseCode"] || to_string(status),
            error_message: body["errorMessage"] || body["ResponseDescription"] || "STK rejected",
            request_id: body["requestId"] || body["MerchantRequestID"],
            response_payload: body
          }}}

      {:ok, %{status: status, body: body}} ->
        Logger.error("[M-PESA] STK request failed (#{status}): #{inspect(body)}")

        {:error,
         {:stk_failed,
          %{
            http_status: status,
            error_code: to_string(status),
            error_message: to_string(body)
          }}}

      {:error, reason} ->
        Logger.error("[M-PESA] STK request error: #{inspect(reason)}")

        {:error,
         {:stk_failed,
          %{
            error_code: "transport",
            error_message: inspect(reason)
          }}}
    end
  end
end
