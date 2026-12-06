defmodule VirtualStage.Billing do
  @moduledoc """
  Vroom fees only. The platform never holds traveler fuel money: it debits
  its own fixed stage fee from free credits, the in-app wallet or an M-Pesa STK
  push, and refunds declined bookings straight back to the wallet.
  """

  import Ecto.Query, warn: false

  require Logger

  alias VirtualStage.Repo
  alias VirtualStage.Accounts.User
  alias VirtualStage.Billing.{MpesaCheckoutRequest, PlatformSetting, WalletTransaction}
  alias VirtualStage.Services
  alias VirtualStage.Transit.Trip

  ## Platform settings

  @settings_cache_key {__MODULE__, :platform_settings}

  def get_settings do
    VirtualStage.Cache.fetch(@settings_cache_key, 60_000, fn ->
      Repo.get(PlatformSetting, 1) || %PlatformSetting{id: 1}
    end)
  end

  def update_settings(%PlatformSetting{} = settings, attrs) do
    VirtualStage.Cache.invalidate(@settings_cache_key)

    settings
    |> PlatformSetting.changeset(attrs)
    |> Repo.insert_or_update()
  end

  def change_settings(%PlatformSetting{} = settings, attrs \\ %{}) do
    PlatformSetting.changeset(settings, attrs)
  end

  def traveler_fee(seats_count) do
    get_settings().traveler_stage_fee_kes
    |> Decimal.mult(seats_count)
    |> Decimal.round(2)
  end

  def driver_fee do
    get_settings().driver_stage_fee_kes
  end

  def stage_fee, do: driver_fee()

  ## Charging (always executed inside a Repo.transaction/Ecto.Multi)

  @doc """
  Charges the traveler stage fee using strict funding priority:
  free credits, then wallet, then M-Pesa STK.

  Returns `{:ok, %{source: :free_credit | :wallet | :mpesa_stk, paid: Decimal}}`
  or `{:error, {:insufficient_funds, amount, wallet_balance}}`.
  """
  def charge_traveler(
        repo,
        %User{id: user_id},
        fee,
        %VirtualStage.Transit.Booking{id: booking_id},
        source
      ) do
    user = lock_user(repo, user_id)
    fee = Decimal.round(fee, 2)

    cond do
      source in [:auto, :free_credit] and user.free_traveler_credits > 0 ->
        repo.update_all(from(u in User, where: u.id == ^user_id),
          inc: [free_traveler_credits: -1]
        )

        {:ok, %{source: :free_credit, paid: Decimal.new("0.00")}}

      source in [:auto, :wallet] and Decimal.compare(user.wallet_balance_kes, fee) != :lt ->
        debit_wallet!(repo, user, fee, booking_id, "Rider booking fee")
        {:ok, %{source: :wallet, paid: fee}}

      source == :mpesa ->
        {:ok, %{source: :mpesa_stk, paid: fee}}

      true ->
        {:error, {:insufficient_funds, fee, user.wallet_balance_kes, :traveler}}
    end
  end

  @doc """
  Refunds a declined or expired booking. Free promo swipes are restored as
  credits; real money returns to the wallet with a ledger row.
  """
  def refund_traveler(repo, %VirtualStage.Transit.Booking{} = booking) do
    user = lock_user(repo, booking.traveler_id)

    case booking.payment_source do
      :free_credit ->
        repo.update_all(from(u in User, where: u.id == ^user.id), inc: [free_traveler_credits: 1])

        {:ok, %{refunded_to: :free_credit}}

      :wallet when booking.traveler_fee_paid_kes in [nil, 0] ->
        {:ok, %{refunded_to: :nothing}}

      _ ->
        amount = booking.traveler_fee_paid_kes || Decimal.new("0.00")

        repo.update_all(from(u in User, where: u.id == ^user.id),
          inc: [wallet_balance_kes: amount]
        )

        repo.insert!(
          WalletTransaction.changeset(%WalletTransaction{}, %{
            user_id: user.id,
            booking_id: booking.id,
            amount_kes: amount,
            type: :decline_refund_credit,
            description: "Refund: booking cancelled, declined or expired"
          })
        )

        {:ok, %{refunded_to: :wallet, amount: amount}}
    end
  end

  defp debit_wallet!(repo, user, amount, booking_id, description) do
    repo.update_all(from(u in User, where: u.id == ^user.id),
      inc: [wallet_balance_kes: Decimal.negate(amount)]
    )

    repo.insert!(
      WalletTransaction.changeset(%WalletTransaction{}, %{
        user_id: user.id,
        booking_id: booking_id,
        amount_kes: Decimal.negate(amount),
        type: :stage_fee_debit,
        description: description
      })
    )
  end

  def lock_user(repo, user_id) do
    repo.one(from u in User, where: u.id == ^user_id, lock: "FOR UPDATE")
  end

  ## Wallet

  def list_transactions(%User{id: user_id}, limit \\ 50) do
    Repo.all(
      from t in WalletTransaction,
        where: t.user_id == ^user_id,
        order_by: [desc: t.inserted_at],
        limit: ^limit
    )
  end

  def wallet_summary(%User{} = user) do
    %{
      balance: user.wallet_balance_kes,
      free_traveler_credits: user.free_traveler_credits,
      free_driver_credits: user.free_driver_credits
    }
  end

  def credit_wallet(%User{} = user, amount, type, description, opts \\ []) do
    amount = Decimal.round(amount, 2)

    Repo.transaction(fn ->
      user = lock_user(Repo, user.id)

      Repo.update_all(from(u in User, where: u.id == ^user.id),
        inc: [wallet_balance_kes: amount]
      )

      Repo.insert!(
        WalletTransaction.changeset(%WalletTransaction{}, %{
          user_id: user.id,
          booking_id: opts[:booking_id],
          amount_kes: amount,
          type: type,
          description: description
        })
      )
    end)
    |> case do
      {:ok, _} ->
        broadcast_wallet(user.id)
        {:ok, get_user_balance(user.id)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp get_user_balance(user_id) do
    Repo.one!(from u in User, where: u.id == ^user_id, select: u.wallet_balance_kes)
  end

  defp broadcast_wallet(user_id) do
    Phoenix.PubSub.broadcast(VirtualStage.PubSub, "wallet:#{user_id}", {:wallet_updated, user_id})
  end

  def broadcast_wallet_update(user_id), do: broadcast_wallet(user_id)

  ## M-Pesa STK top ups

  @doc """
  Starts a wallet top-up STK push. The pending checkout request is persisted so
  the Daraja callback can be applied exactly once.
  """
  def create_topup(%User{} = user, amount, payer_phone \\ nil) do
    amount = Decimal.round(amount, 2)

    payer_phone =
      VirtualStage.Accounts.normalize_phone(payer_phone) || user.saved_mpesa_phone ||
        user.phone_number

    if Decimal.compare(amount, Decimal.new("10")) == :lt do
      {:error, :minimum_topup}
    else
      account_ref = "FOR VROOM"

      case Services.Payments.stk_push(
             payer_phone,
             amount,
             account_ref,
             "FOR VROOM"
           ) do
        {:ok, %{checkout_request_id: checkout_id} = checkout} ->
          Logger.info(
            "[M-PESA] wallet top-up STK accepted for #{mask_phone(user.phone_number)} (checkout #{checkout_id})"
          )

          %MpesaCheckoutRequest{}
          |> MpesaCheckoutRequest.changeset(%{
            user_id: user.id,
            purpose: :wallet_topup,
            amount_kes: amount,
            checkout_request_id: checkout_id,
            merchant_request_id: checkout[:merchant_request_id],
            response_payload: Map.get(checkout, :response_payload),
            initiated_at: DateTime.utc_now()
          })
          |> Repo.insert()
          |> case do
            {:ok, request} -> {:ok, request}
            {:error, changeset} -> {:error, changeset}
          end

        {:error, reason} ->
          Logger.error(
            "[M-PESA] wallet top-up STK failed for #{mask_phone(user.phone_number)}: #{inspect(reason)}"
          )

          record_failed_checkout(user.id, :wallet_topup, amount, nil, reason)
          {:error, reason}
      end
    end
  end

  @doc """
  Registers a traveler stage fee STK push against a pending booking.
  """
  def create_traveler_fee_checkout(
        %User{} = user,
        %VirtualStage.Transit.Booking{} = booking,
        phone \\ nil
      ) do
    # Default to the traveler's own line, but allow an explicitly supplied
    # payer number (e.g. someone else paying the STK push). In sandbox the
    # amount is overridden to KES 1 inside the Daraja client.
    phone =
      if is_binary(phone) and String.trim(phone) != "" do
        phone
      else
        traveler_phone(booking, user)
      end

    account_ref = "FOR VROOM"

    case Services.Payments.stk_push(
           phone,
           booking.traveler_fee_paid_kes,
           account_ref,
           "FOR VROOM"
         ) do
      {:ok, %{checkout_request_id: checkout_id} = checkout} ->
        Logger.info(
          "[M-PESA] booking STK accepted for #{mask_phone(phone)} on booking #{booking.id} (checkout #{checkout_id})"
        )

        %MpesaCheckoutRequest{}
        |> MpesaCheckoutRequest.changeset(%{
          user_id: user.id,
          booking_id: booking.id,
          purpose: :traveler_fee,
          amount_kes: booking.traveler_fee_paid_kes,
          checkout_request_id: checkout_id,
          merchant_request_id: checkout[:merchant_request_id],
          response_payload: Map.get(checkout, :response_payload),
          initiated_at: DateTime.utc_now()
        })
        |> Repo.insert()
        |> case do
          {:ok, request} -> {:ok, request}
          {:error, changeset} -> {:error, changeset}
        end

      {:error, reason} ->
        Logger.error(
          "[M-PESA] booking STK failed for #{mask_phone(phone)} on booking #{booking.id}: #{inspect(reason)}"
        )

        record_failed_checkout(
          user.id,
          :traveler_fee,
          booking.traveler_fee_paid_kes,
          booking.id,
          reason
        )

        {:error, reason}
    end
  end

  @doc """
  Starts the non-refundable virtual-stage fee checkout for a published stage.
  The stage remains `pending_activation` until the callback activates it.
  """
  def create_stage_fee_checkout(%User{} = user, %Trip{} = trip, phone \\ nil) do
    phone = if is_binary(phone) and String.trim(phone) != "", do: phone, else: user.phone_number
    account_ref = "VS-STAGE-" <> String.slice(trip.id, 0, 8)

    case Services.Payments.stk_push(
           phone,
           stage_fee(),
           account_ref,
           "Vroom virtual stage fee"
         ) do
      {:ok, %{checkout_request_id: checkout_id} = checkout} ->
        Logger.info(
          "[M-PESA] stage STK accepted for #{mask_phone(phone)} on trip #{trip.id} (checkout #{checkout_id})"
        )

        %MpesaCheckoutRequest{}
        |> MpesaCheckoutRequest.changeset(%{
          user_id: user.id,
          trip_id: trip.id,
          purpose: :stage_fee,
          amount_kes: stage_fee(),
          checkout_request_id: checkout_id,
          merchant_request_id: checkout[:merchant_request_id],
          response_payload: Map.get(checkout, :response_payload),
          initiated_at: DateTime.utc_now()
        })
        |> Repo.insert()
        |> case do
          {:ok, request} -> {:ok, request}
          {:error, changeset} -> {:error, changeset}
        end

      {:error, reason} ->
        Logger.error(
          "[M-PESA] stage STK failed for #{mask_phone(phone)} on trip #{trip.id}: #{inspect(reason)}"
        )

        record_failed_checkout(user.id, :stage_fee, stage_fee(), nil, reason)
        {:error, reason}
    end
  end

  defp traveler_phone(%{traveler: %{phone_number: phone}}, _user)
       when is_binary(phone) and phone != "",
       do: phone

  defp traveler_phone(_booking, %User{phone_number: phone}), do: phone

  @doc """
  Applies a successful STK push exactly once. Idempotent under webhook retries.
  """
  def confirm_checkout(checkout_request_id, receipt \\ nil) do
    result =
      Repo.transaction(fn ->
        request =
          Repo.one!(
            from r in MpesaCheckoutRequest,
              where: r.checkout_request_id == ^checkout_request_id,
              lock: "FOR UPDATE"
          )

        case request.status do
          :success ->
            {:already_processed, request}

          :failed ->
            # R5: a success callback that arrives after the payment window
            # expired (booking cancelled + checkout failed) must not silently
            # charge a cancelled booking. Credit the received amount back to the
            # wallet and record the reconciliation on the checkout.
            if receipt in [nil, ""] do
              {:failed, request}
            else
              reconciled = reconcile_late_success(request, receipt)
              {:reconciled, reconciled}
            end

          :pending ->
            request = mark_checkout_success(request, receipt)
            user = lock_user(Repo, request.user_id)

            case request.purpose do
              :wallet_topup ->
                Repo.update_all(from(u in User, where: u.id == ^user.id),
                  inc: [wallet_balance_kes: request.amount_kes]
                )

                Repo.insert!(
                  WalletTransaction.changeset(%WalletTransaction{}, %{
                    user_id: user.id,
                    amount_kes: request.amount_kes,
                    type: :topup,
                    description: "M-Pesa top up"
                  })
                )

                {:topup, request}

              :stage_fee ->
                {:trip_stage_fee, request}

              purpose when purpose in [:traveler_fee, :driver_fee] ->
                {:stage_fee, request}
            end
        end
      end)

    case result do
      {:ok, {:topup, request}} ->
        broadcast_wallet(request.user_id)
        {:ok, %{request: request, purpose: :wallet_topup, already_processed: false}}

      {:ok, {:already_processed, request}} ->
        {:ok, %{request: request, purpose: request.purpose, already_processed: true}}

      {:ok, {:failed, request}} ->
        {:error, {:checkout_failed, request}}

      {:ok, {:reconciled, request}} ->
        broadcast_wallet(request.user_id)

        {:ok,
         %{
           request: request,
           purpose: request.purpose,
           reconciled: true,
           already_processed: false
         }}

      {:ok, {:trip_stage_fee, request}} ->
        case VirtualStage.Transit.activate_stk_trip(request.trip_id, request.amount_kes) do
          {:ok, trip} ->
            {:ok,
             %{
               request: request,
               purpose: :stage_fee,
               trip: trip,
               already_processed: false
             }}

          {:error, reason} ->
            {:error, reason}
        end

      {:ok, {:stage_fee, request}} ->
        # Move the booking forward now that the platform fee has been received.
        case VirtualStage.Transit.confirm_stk_booking(request.booking_id, request.amount_kes) do
          {:ok, booking} ->
            {:ok,
             %{
               request: request,
               purpose: request.purpose,
               booking: booking,
               already_processed: false
             }}

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  rescue
    Ecto.NoResultsError -> {:error, :unknown_checkout_request}
  end

  @doc """
  Marks a pending checkout as failed, storing the Daraja/webhook failure detail.
  Accepts the raw callback map (optional) so `error_code`/`error_message` and
  `response_payload` explain the failure.
  """
  def fail_checkout(checkout_request_id, details \\ %{}) do
    case Repo.get_by(MpesaCheckoutRequest, checkout_request_id: checkout_request_id) do
      nil ->
        {:error, :unknown_checkout_request}

      request ->
        attrs =
          %{status: :failed}
          |> Map.merge(failure_attrs(details))

        request
        |> MpesaCheckoutRequest.changeset(attrs)
        |> Repo.update()
        |> case do
          {:ok, failed} = result ->
            notify_stage_failure(failed)
            result

          error ->
            error
        end
    end
  end

  defp notify_stage_failure(
         %MpesaCheckoutRequest{purpose: :stage_fee, user_id: user_id} = request
       ) do
    Phoenix.PubSub.broadcast(
      VirtualStage.PubSub,
      "driver:#{user_id}",
      {:stage_payment_failed, request}
    )
  end

  defp notify_stage_failure(_request), do: :ok

  @doc """
  Best-effort audit row for an STK push that Daraja rejected before issuing a
  checkout id (Daraja returns `requestId`/`errorCode`/`errorMessage` instead).
  """
  def record_failed_checkout(user_id, purpose, amount_kes, booking_id \\ nil, reason) do
    {error_code, error_message, request_id, payload} = failure_details(reason)

    %MpesaCheckoutRequest{}
    |> MpesaCheckoutRequest.changeset(%{
      user_id: user_id,
      booking_id: booking_id,
      purpose: purpose,
      amount_kes: amount_kes,
      status: :failed,
      merchant_request_id: request_id,
      error_code: error_code,
      error_message: error_message,
      response_payload: payload,
      initiated_at: DateTime.utc_now()
    })
    |> Repo.insert()
  rescue
    _ -> {:error, :record_failed_checkout}
  end

  defp failure_details({:stk_rejected, %{} = details}) do
    {
      details[:error_code],
      details[:error_message],
      details[:request_id],
      details[:response_payload]
    }
  end

  defp failure_details({:stk_failed, %{} = details}) do
    {
      details[:error_code],
      details[:error_message],
      details[:request_id],
      details[:response_payload]
    }
  end

  defp failure_details(:mpesa_auth_failed) do
    {"auth", "Could not obtain a Daraja OAuth token", nil, nil}
  end

  defp failure_details(reason) do
    {nil, inspect(reason), nil, nil}
  end

  defp mask_phone(phone) when is_binary(phone) do
    digits = String.replace(phone, ~r/[^0-9]/, "")

    case String.length(digits) do
      length when length >= 7 ->
        String.slice(digits, 0, 5) <> "****" <> String.slice(digits, -2, 2)

      _ ->
        "phone"
    end
  end

  defp mask_phone(_), do: "phone"

  defp failure_attrs(%{} = details) do
    error_code = details["errorCode"] || details["ResultCode"] || details["error_code"]
    error_message = details["errorMessage"] || details["ResultDesc"] || details["error_message"]

    %{
      error_code: coerce_string(error_code),
      error_message: coerce_string(error_message),
      response_payload: details
    }
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Map.new()
  end

  defp coerce_string(nil), do: nil
  defp coerce_string(value) when is_binary(value), do: value
  defp coerce_string(value), do: to_string(value)

  defp mark_checkout_success(request, receipt) do
    request
    |> Ecto.Changeset.change(status: :success, receipt: receipt)
    |> Repo.update!()
  end

  @doc false
  def reconcile_late_success(%MpesaCheckoutRequest{} = request, receipt) do
    user = lock_user(Repo, request.user_id)
    now = DateTime.utc_now()

    payload =
      Map.merge(request.response_payload || %{}, %{
        "reconciled" => true,
        "reconciled_at" => DateTime.to_iso8601(now)
      })

    reconciled =
      request
      |> Ecto.Changeset.change(%{
        status: :success,
        receipt: receipt,
        error_code: nil,
        error_message: nil,
        response_payload: payload
      })
      |> Repo.update!()

    Repo.update_all(from(u in User, where: u.id == ^user.id),
      inc: [wallet_balance_kes: reconciled.amount_kes]
    )

    Repo.insert!(
      WalletTransaction.changeset(%WalletTransaction{}, %{
        user_id: user.id,
        amount_kes: reconciled.amount_kes,
        type: :decline_refund_credit,
        description: "Late M-Pesa payment reconciled after expiry"
      })
    )

    reconciled
  end

  def get_checkout_request(checkout_request_id) do
    Repo.get_by(MpesaCheckoutRequest, checkout_request_id: checkout_request_id)
  end

  @doc """
  Reconciles a pending STK checkout by asking Daraja for its result. This keeps
  payments flowing when Safaricom's callback is delayed or never reaches the app.
  """
  def reconcile_checkout(checkout_request_id) do
    case get_checkout_request(checkout_request_id) do
      nil ->
        {:error, :unknown_checkout_request}

      %{status: :success} = request ->
        {:ok, request}

      %{status: :failed} = request ->
        {:error, {:checkout_failed, request}}

      %{status: :pending} = request ->
        if VirtualStage.Integrations.payment_configured?() do
          case Services.Payments.Daraja.query_stk(checkout_request_id) do
            {:ok, %{result_code: 0}} ->
              confirm_checkout(checkout_request_id, request.receipt)

            {:ok, %{result_code: code, result_desc: description}} ->
              {:error, {:mpesa_result, code, description}}

            {:error, reason} ->
              {:error, reason}
          end
        else
          {:error, :payments_not_configured}
        end
    end
  end

  def mark_request_status(request, status) do
    request
    |> Ecto.Changeset.change(status: status)
    |> Repo.update()
  end
end
