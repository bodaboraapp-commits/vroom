defmodule VirtualStage.AccountsTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.{Accounts, Repo}
  alias VirtualStage.Accounts.{PhoneOtp, User}

  describe "normalize_phone/1" do
    test "normalises the common Kenyan formats" do
      assert Accounts.normalize_phone("0712 345 678") == "+254712345678"
      assert Accounts.normalize_phone("254712345678") == "+254712345678"
      assert Accounts.normalize_phone("+254712345678") == "+254712345678"
      assert Accounts.normalize_phone("712345678") == "+254712345678"
      assert Accounts.normalize_phone("not a phone") == ""
    end

    test "valid_phone?/1 only accepts E.164 Kenya" do
      assert Accounts.valid_phone?("+254712345678")
      refute Accounts.valid_phone?("0712345678")
      refute Accounts.valid_phone?(nil)
    end
  end

  describe "phone OTP login" do
    setup do
      VirtualStage.Fixtures.settings!(%{launch_offer_active: true})
      :ok
    end

    test "send_otp stores only a hash and verify_otp creates the account with launch credits" do
      {:ok, code} = Accounts.send_otp("0712 000 111")

      assert %PhoneOtp{} = otp = Repo.get_by(PhoneOtp, phone_number: "+254712000111")
      refute otp.otp_hash == code
      assert DateTime.compare(otp.expires_at, DateTime.utc_now()) == :gt

      assert {:ok, %User{} = user} = Accounts.verify_otp("+254712000111", code)
      assert user.phone_number == "+254712000111"
      assert user.free_traveler_credits == 3
      assert user.free_driver_credits == 3
      refute Repo.get_by(PhoneOtp, phone_number: "+254712000111")
    end

    test "wrong code increments attempts and locks after 5 failures" do
      {:ok, _code} = Accounts.send_otp("0712 000 222")

      assert {:error, :invalid_code, 4} = Accounts.verify_otp("+254712000222", "000000")
      assert {:error, :invalid_code, 3} = Accounts.verify_otp("+254712000222", "000000")
      assert {:error, :invalid_code, 2} = Accounts.verify_otp("+254712000222", "000000")
      assert {:error, :invalid_code, 1} = Accounts.verify_otp("+254712000222", "000000")
      assert {:error, :invalid_code, 0} = Accounts.verify_otp("+254712000222", "000000")

      assert {:error, :too_many_attempts} = Accounts.verify_otp("+254712000222", "000000")
    end

    test "expired codes are rejected" do
      {:ok, code} = Accounts.send_otp("0712 000 333")

      {1, _} =
        Repo.update_all(PhoneOtp,
          set: [expires_at: DateTime.add(DateTime.utc_now(), -60, :second)]
        )

      assert {:error, :expired} = Accounts.verify_otp("+254712000333", code)
    end

    test "verify without request is rejected" do
      assert {:error, :not_requested} = Accounts.verify_otp("+254799999999", "123456")
    end
  end

  describe "profile and KYC" do
    test "profile validation rejects unknown vibe tags and invalid pochi numbers" do
      user = VirtualStage.Fixtures.user!()

      {:error, changeset} =
        Accounts.update_profile(user, %{
          full_name: "Wanjiku Kamau",
          vibe_tags: ["Loud"],
          pochi_phone_number: "abc"
        })

      errors = VirtualStage.DataCase.errors_on(changeset)
      assert errors.vibe_tags
      assert errors.pochi_phone_number
    end

    test "apply_kyc_webhook marks a user verified and broadcasts" do
      user = VirtualStage.Fixtures.user!(%{kyc_status: :unverified})
      Phoenix.PubSub.subscribe(VirtualStage.PubSub, "kyc:#{user.id}")

      assert {:ok, updated} =
               Accounts.apply_kyc_webhook(%{
                 "user_id" => user.id,
                 "status" => "verified",
                 "job_id" => "job-1"
               })

      assert updated.kyc_status == :verified
      assert updated.kyc_provider_ref == "job-1"
      assert_receive {:kyc_updated, %User{id: id}}
      assert id == user.id
    end
  end
end
