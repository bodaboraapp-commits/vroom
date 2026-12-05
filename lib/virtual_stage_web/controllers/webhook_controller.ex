defmodule VirtualStageWeb.WebhookController do
  @moduledoc """
  Provider webhooks. Both handlers are idempotent and signature/`CheckoutRequestID`
  verified, so retried callbacks can never double credit a wallet, double charge
  a stage fee or confirm a booking twice.
  """

  use VirtualStageWeb, :controller

  require Logger

  alias VirtualStage.{Accounts, Billing}

  @doc """
  Smile ID selfie KYC callback.

  Signature: `x-signature` header = lowercase hex HMAC-SHA256 of the raw body.
  Payload is normalised before it reaches `Accounts.apply_kyc_webhook/1`.
  """
  def smile_id(conn, _params) do
    raw_body = conn.assigns[:raw_body] || ""
    signature = get_req_header(conn, "x-signature") |> List.first()

    with :ok <- verify_signature(raw_body, signature),
         {:ok, payload} <- decode_json(raw_body),
         {:ok, normalized} <- normalize_kyc(payload),
         {:ok, _user} <- Accounts.apply_kyc_webhook(normalized) do
      json(conn, %{status: "ok"})
    else
      {:error, :invalid_signature} ->
        Logger.warning("[KYC] rejected webhook with bad signature")
        conn |> put_status(:unauthorized) |> json(%{error: "invalid_signature"})

      {:error, reason} ->
        Logger.warning("[KYC] webhook failed: #{inspect(reason)}")
        conn |> put_status(:unprocessable_entity) |> json(%{error: to_string(reason)})
    end
  end

  defp verify_signature(raw_body, signature) do
    if Application.get_env(:virtual_stage, :smile_id, [])[:api_key] in [nil, ""] do
      # No Smile ID credentials configured (dev/simulated): accept the callback.
      :ok
    else
      # Always verify with the Smile ID implementation itself. The behaviour
      # dispatch would route to the simulator in dev/test and silently accept
      # forged signatures.
      VirtualStage.Services.Kyc.SmileId.verify_webhook(raw_body, signature)
    end
  end

  defp decode_json(""), do: {:error, :empty_body}

  defp decode_json(raw_body) do
    case Jason.decode(raw_body) do
      {:ok, payload} when is_map(payload) -> {:ok, payload}
      _ -> {:error, :invalid_json}
    end
  end

  defp normalize_kyc(payload) do
    user_id =
      payload["user_id"] ||
        get_in(payload, ["PartnerParams", "user_id"]) ||
        get_in(payload, ["partner_params", "user_id"])

    status =
      payload["status"] ||
        payload["result"] ||
        approved_from_actions(payload["Actions"])

    cond do
      is_nil(user_id) ->
        {:error, :missing_user_id}

      is_nil(status) ->
        {:error, :missing_status}

      true ->
        {:ok,
         %{
           "user_id" => user_id,
           "status" => status,
           "job_id" => payload["job_id"] || payload["JobID"]
         }}
    end
  end

  defp approved_from_actions(nil), do: nil

  defp approved_from_actions(actions) when is_list(actions) do
    names = Enum.map(actions, &(&1["name"] || &1["action"]))

    if Enum.any?(
         names,
         &(&1 in [
             "Verify_ID",
             "Human_Review_Compare",
             "Selfie_Provided",
             "SmartSelfie Comparison"
           ])
       ),
       do: "verified"
  end

  defp approved_from_actions(_), do: nil

  @doc """
  Daraja STK Push callback.

  `ResultCode == 0` confirms the checkout exactly once (the booking moves to
  `pending_driver` and the 15 minute expiry job is scheduled). Any other code
  marks the checkout failed and the pending booking is left for the traveler to
  retry.
  """
  def mpesa_stk(conn, params) do
    callback = get_in(params, ["Body", "stkCallback"]) || params

    checkout_request_id =
      callback["CheckoutRequestID"] || callback["checkout_request_id"] ||
        params["checkout_request_id"]

    if checkout_request_id in [nil, ""] do
      conn
      |> put_status(:bad_request)
      |> json(%{ResultCode: 1, ResultDesc: "missing checkout id"})
    else
      result_code = parse_result_code(callback["ResultCode"] || params["status"] || 0)
      receipt = extract_receipt(callback)

      if result_code == 0 do
        case Billing.confirm_checkout(checkout_request_id, receipt) do
          {:ok, _result} ->
            json(conn, %{ResultCode: 0, ResultDesc: "Accepted"})

          {:error, :unknown_checkout_request} ->
            # Return 200 so Daraja does not retry an unknown request forever.
            Logger.warning("[M-PESA] callback for unknown checkout #{checkout_request_id}")
            json(conn, %{ResultCode: 0, ResultDesc: "Ignored"})

          {:error, reason} ->
            Logger.error("[M-PESA] confirm failed: #{inspect(reason)}")

            conn
            |> put_status(:service_unavailable)
            |> json(%{ResultCode: 1, ResultDesc: "Retry"})
        end
      else
        Billing.fail_checkout(checkout_request_id, callback)
        json(conn, %{ResultCode: 0, ResultDesc: "Failed checkout recorded"})
      end
    end
  end

  defp parse_result_code(code) when is_integer(code), do: code
  defp parse_result_code("success"), do: 0
  defp parse_result_code("failed"), do: 1

  defp parse_result_code(code) when is_binary(code) do
    case Integer.parse(code) do
      {value, _} -> value
      :error -> 1
    end
  end

  defp parse_result_code(_), do: 1

  defp extract_receipt(%{"CallbackMetadata" => %{"Item" => items}}) when is_list(items) do
    Enum.find_value(items, fn item ->
      if item["Name"] == "MpesaReceiptNumber", do: item["Value"]
    end)
  end

  defp extract_receipt(params), do: params["receipt"]
end
