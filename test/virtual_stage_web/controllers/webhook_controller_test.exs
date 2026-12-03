defmodule VirtualStageWeb.WebhookControllerTest do
  # These tests mutate application env (provider secrets) so they are not async.
  use VirtualStageWeb.ConnCase, async: false

  alias VirtualStage.{Accounts, Billing, Fixtures, Repo}
  alias VirtualStage.Accounts.User

  describe "POST /webhooks/mpesa" do
    test "confirms a wallet top up exactly once for retried callbacks", %{conn: conn} do
      user = Fixtures.user!(%{wallet_balance_kes: Decimal.new("100.00")})
      {:ok, request} = Billing.create_topup(user, Decimal.new("200.00"))

      payload = %{
        "Body" => %{
          "stkCallback" => %{
            "CheckoutRequestID" => request.checkout_request_id,
            "ResultCode" => 0,
            "CallbackMetadata" => %{
              "Item" => [%{"Name" => "MpesaReceiptNumber", "Value" => "QK12ABC34"}]
            }
          }
        }
      }

      conn = post(conn, "/webhooks/mpesa", payload)
      assert json_response(conn, 200)["ResultCode"] == 0
      assert Decimal.equal?(Repo.get!(User, user.id).wallet_balance_kes, Decimal.new("300.00"))

      # Retried webhook must not double credit.
      conn2 = post(build_conn(), "/webhooks/mpesa", payload)
      assert json_response(conn2, 200)["ResultCode"] == 0
      assert Decimal.equal?(Repo.get!(User, user.id).wallet_balance_kes, Decimal.new("300.00"))
    end

    test "records a failed checkout without crediting", %{conn: conn} do
      user = Fixtures.user!(%{wallet_balance_kes: Decimal.new("0.00")})
      {:ok, request} = Billing.create_topup(user, Decimal.new("100.00"))

      payload = %{
        "Body" => %{
          "stkCallback" => %{
            "CheckoutRequestID" => request.checkout_request_id,
            "ResultCode" => 1032
          }
        }
      }

      conn = post(conn, "/webhooks/mpesa", payload)
      assert json_response(conn, 200)["ResultCode"] == 0
      assert Decimal.equal?(Repo.get!(User, user.id).wallet_balance_kes, Decimal.new("0.00"))
      assert Billing.get_checkout_request(request.checkout_request_id).status == :failed
    end

    test "unknown checkout ids are acknowledged so Daraja stops retrying", %{conn: conn} do
      conn =
        post(conn, "/webhooks/mpesa", %{
          "Body" => %{"stkCallback" => %{"CheckoutRequestID" => "ws_UNKNOWN", "ResultCode" => 0}}
        })

      assert json_response(conn, 200)["ResultCode"] == 0
    end
  end

  describe "POST /webhooks/kyc" do
    setup do
      previous = Application.get_env(:virtual_stage, :smile_id)

      Application.put_env(:virtual_stage, :smile_id,
        api_key: "test-secret",
        partner_id: "partner-1"
      )

      on_exit(fn ->
        if previous do
          Application.put_env(:virtual_stage, :smile_id, previous)
        else
          Application.delete_env(:virtual_stage, :smile_id)
        end
      end)

      :ok
    end

    test "a correctly signed payload verifies the user", %{conn: conn} do
      user = Fixtures.user!(%{kyc_status: :unverified})
      body = Jason.encode!(%{"user_id" => user.id, "status" => "verified", "job_id" => "job-42"})

      signature =
        :crypto.mac(:hmac, :sha256, "test-secret", body) |> Base.encode16(case: :lower)

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-signature", signature)
        |> post("/webhooks/kyc", body)

      assert json_response(conn, 200)["status"] == "ok"
      assert Repo.get!(User, user.id).kyc_status == :verified
    end

    test "an unsigned payload is rejected", %{conn: conn} do
      user = Fixtures.user!(%{kyc_status: :unverified})
      body = Jason.encode!(%{"user_id" => user.id, "status" => "verified"})

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-signature", "deadbeef")
        |> post("/webhooks/kyc", body)

      assert json_response(conn, 401)["error"] == "invalid_signature"
      assert Repo.get!(User, user.id).kyc_status == :unverified
    end
  end

  describe "OTP login flow through the accounts context" do
    test "send_otp then verify_otp signs a new user in" do
      phone = "+254712999888"
      {:ok, code} = Accounts.send_otp(phone)
      assert {:ok, %User{phone_number: ^phone}} = Accounts.verify_otp(phone, code)
    end
  end
end
