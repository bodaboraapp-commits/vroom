defmodule VirtualStage.VerificationsTest do
  use VirtualStageWeb.ConnCase

  alias VirtualStage.{Accounts, Fixtures, Verifications}

  test "a driver submission enters pending review and approval verifies the driver" do
    driver = Fixtures.user!(%{full_name: "Demo Driver"})
    admin = Fixtures.user!(%{full_name: "Vroom Admin", role: :admin})

    attrs = %{
      "id_front" => <<1, 2, 3>>,
      "id_front_type" => "image/png",
      "id_back" => <<4, 5, 6>>,
      "id_back_type" => "image/png",
      "selfie" => <<7, 8, 9>>,
      "selfie_type" => "image/png",
      "car_plate" => <<10, 11, 12>>,
      "car_plate_type" => "image/png",
      "liveness" => %{"left" => true, "right" => true}
    }

    assert {:ok, verification} = Verifications.submit(driver, attrs)
    assert verification.status == :pending
    assert Accounts.get_user(driver.id).kyc_status == :pending
    assert Verifications.latest_for_user(driver.id).id == verification.id
    assert length(Verifications.list_verifications()) == 1

    assert {:ok, _verification} =
             Verifications.save_ai_review(verification, %{"id_match" => true}, 0.96)

    verification = Verifications.get_verification!(verification.id)
    assert {:ok, approved} = Verifications.approve(verification, admin)
    assert approved.status == :approved
    assert approved.reviewer_id == admin.id
    assert Accounts.get_user(driver.id).kyc_status == :verified
  end

  test "deleting driver documents resets KYC and forces re-verification" do
    driver = Fixtures.user!(%{full_name: "Reset Driver", kyc_status: :verified})
    admin = Fixtures.user!(%{role: :admin})
    vehicle = Fixtures.vehicle!(driver)

    attrs = %{
      "id_front" => <<1>>,
      "id_front_type" => "image/png",
      "id_back" => <<2>>,
      "id_back_type" => "image/png",
      "selfie" => <<3>>,
      "selfie_type" => "image/png",
      "car_plate" => <<4>>,
      "car_plate_type" => "image/png",
      "liveness" => %{"left" => true, "right" => true}
    }

    {:ok, verification} = Verifications.submit(driver, attrs)
    assert {:ok, _} = Verifications.approve(verification, admin)

    assert {:ok, deleted, updated_user} = Verifications.delete_docs_for_user(driver.id)
    assert deleted == 1
    assert updated_user.kyc_status == :unverified
    assert updated_user.kyc_provider_ref == nil
    assert Verifications.latest_for_user(driver.id) == nil
    assert Verifications.list_verifications() == []

    vehicle = VirtualStage.Repo.get!(VirtualStage.Transit.Vehicle, vehicle.id)
    assert vehicle.car_photo_url == "/images/logo.svg"
    refute vehicle.ai_verified_plate
    assert VirtualStage.Accounts.get_user(driver.id).kyc_status == :unverified
  end

  test "rejecting a submission marks the driver as failed" do
    driver = Fixtures.user!()
    admin = Fixtures.user!(%{role: :admin})

    {:ok, verification} = Verifications.submit(driver, %{})
    assert {:ok, rejected} = Verifications.reject(verification, admin)
    assert rejected.status == :rejected
    assert Accounts.get_user(driver.id).kyc_status == :failed
  end

  test "deleting a driver's documents removes the submission and resets onboarding" do
    driver = Fixtures.user!(%{full_name: "Reset Driver"})
    vehicle = Fixtures.vehicle!(driver)

    {:ok, _verification} =
      Verifications.submit(driver, %{
        "id_front" => <<1>>,
        "id_front_type" => "image/png",
        "liveness" => %{"left" => true, "right" => true}
      })

    assert {:ok, deleted, updated_user} = Verifications.delete_docs_for_user(driver.id)
    assert deleted == 1
    assert updated_user.kyc_status == :unverified
    assert Verifications.list_verifications() == []

    assert VirtualStage.Repo.get!(VirtualStage.Transit.Vehicle, vehicle.id).car_photo_url ==
             "/images/logo.svg"
  end
end
