defmodule VirtualStage.BillingTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.{Billing, Fixtures, Repo}
  alias VirtualStage.Accounts.User
  alias VirtualStage.Billing.{MpesaCheckoutRequest, WalletTransaction}

  setup do
    Fixtures.settings!()
    :ok
  end

  describe "fees" do
    test "traveler fee scales with seats and the virtual-stage fee is per stage" do
      assert Decimal.equal?(Billing.traveler_fee(1), Decimal.new("30.00"))
      assert Decimal.equal?(Billing.traveler_fee(3), Decimal.new("90.00"))
      assert Decimal.equal?(Billing.stage_fee(), Decimal.new("50.00"))

      Fixtures.settings!(%{traveler_stage_fee_kes: "45.50", driver_stage_fee_kes: "80.00"})
      assert Decimal.equal?(Billing.traveler_fee(2), Decimal.new("91.00"))
      assert Decimal.equal?(Billing.stage_fee(), Decimal.new("80.00"))
    end
  end

  describe "wallet top ups" do
    test "create_topup stores a pending checkout request" do
      user = Fixtures.user!()

      assert {:ok, %MpesaCheckoutRequest{} = request} =
               Billing.create_topup(user, Decimal.new("500"))

      assert request.status == :pending
      assert request.purpose == :wallet_topup
      assert Decimal.equal?(request.amount_kes, Decimal.new("500.00"))
      assert request.checkout_request_id =~ "ws_CO_SIM_"
    end

    test "confirm_checkout credits the wallet exactly once (idempotent webhook)" do
      user = Fixtures.user!(%{wallet_balance_kes: Decimal.new("100.00")})
      {:ok, request} = Billing.create_topup(user, Decimal.new("250.00"))

      assert {:ok, %{already_processed: false}} =
               Billing.confirm_checkout(request.checkout_request_id, "RCPT1")

      assert Decimal.equal?(
               Billing.wallet_summary(Repo.get!(User, user.id)).balance,
               Decimal.new("350.00")
             )

      assert {:ok, %{already_processed: true}} =
               Billing.confirm_checkout(request.checkout_request_id, "RCPT1")

      assert Decimal.equal?(
               Billing.wallet_summary(Repo.get!(User, user.id)).balance,
               Decimal.new("350.00")
             )

      transactions =
        Repo.all(from t in WalletTransaction, where: t.user_id == ^user.id and t.type == :topup)

      assert length(transactions) == 1
      assert Decimal.equal?(hd(transactions).amount_kes, Decimal.new("250.00"))
    end

    test "unknown checkout requests are rejected" do
      assert {:error, :unknown_checkout_request} = Billing.confirm_checkout("nope")
    end

    test "failed checkouts can be marked failed without crediting" do
      user = Fixtures.user!(%{wallet_balance_kes: Decimal.new("0.00")})
      {:ok, request} = Billing.create_topup(user, Decimal.new("100.00"))

      assert {:ok, %MpesaCheckoutRequest{status: :failed}} =
               Billing.fail_checkout(request.checkout_request_id)

      assert {:error, {:checkout_failed, _}} =
               Billing.confirm_checkout(request.checkout_request_id)

      assert Decimal.equal?(
               Billing.wallet_summary(Repo.get!(User, user.id)).balance,
               Decimal.new("0.00")
             )
    end

    test "a late success callback after expiry is reconciled as a wallet refund (R5)" do
      user = Fixtures.user!(%{wallet_balance_kes: Decimal.new("0.00")})
      {:ok, request} = Billing.create_topup(user, Decimal.new("100.00"))

      # The payment window expires: the checkout is failed before Daraja replies.
      assert {:ok, %MpesaCheckoutRequest{status: :failed}} =
               Billing.fail_checkout(request.checkout_request_id, %{
                 "errorCode" => "EXPIRED",
                 "errorDesc" => "window expired"
               })

      # The money nevertheless reached the account; the late callback must not
      # be dropped - it credits the wallet instead of charging a cancelled booking.
      assert {:ok, %{reconciled: true}} =
               Billing.confirm_checkout(request.checkout_request_id, "RCPT-LATE")

      reconciled = Repo.get!(MpesaCheckoutRequest, request.id)
      assert reconciled.status == :success
      assert reconciled.receipt == "RCPT-LATE"

      assert Decimal.equal?(
               Billing.wallet_summary(Repo.get!(User, user.id)).balance,
               Decimal.new("100.00")
             )

      # Idempotent on webhook retry: no second credit.
      assert {:ok, %{already_processed: true}} =
               Billing.confirm_checkout(request.checkout_request_id, "RCPT-LATE")

      assert Decimal.equal?(
               Billing.wallet_summary(Repo.get!(User, user.id)).balance,
               Decimal.new("100.00")
             )
    end

    test "minimum top up is enforced" do
      user = Fixtures.user!()
      assert {:error, :minimum_topup} = Billing.create_topup(user, Decimal.new("5"))
    end
  end

  describe "settings" do
    test "singleton settings can be updated with validation" do
      settings = Billing.get_settings()
      assert settings.id == 1

      {:error, changeset} = Billing.update_settings(settings, %{traveler_stage_fee_kes: "-5"})
      assert changeset.errors[:traveler_stage_fee_kes]

      {:ok, updated} = Billing.update_settings(settings, %{ai_features_enabled: false})
      refute updated.ai_features_enabled
    end
  end
end
