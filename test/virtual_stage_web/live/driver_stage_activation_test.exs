defmodule VirtualStageWeb.DriverStageActivationTest do
  use VirtualStageWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest

  alias VirtualStage.{Billing, Fixtures, Repo}

  defp sign_in_driver(conn, user) do
    Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => "driver"})
  end

  test "a published stage stays pending until its fee is activated", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "Stage Driver",
        kyc_status: :verified,
        pochi_phone_number: "+254712345000"
      })

    _vehicle = Fixtures.vehicle!(driver)
    Fixtures.settings!()

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/driver/create")

    render_click(view, "toggle_women_only")
    html = render_submit(view, "create_trip", %{"fuel_share" => "150"})

    assert html =~ "Stage saved - activate to go live"
    assert has_element?(view, "#activate-stage-wallet")

    trip = Repo.one!(from(t in VirtualStage.Transit.Trip, where: t.driver_id == ^driver.id))
    assert trip.status == :pending_activation

    html = view |> element("#activate-stage-wallet") |> render_click()

    assert html =~ "Stage is live"
    assert Repo.get!(VirtualStage.Transit.Trip, trip.id).status == :open
  end

  test "driver can edit the M-Pesa number and retry the stage STK", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "M-Pesa Stage Driver",
        kyc_status: :verified,
        pochi_phone_number: "+254712345001"
      })

    _vehicle = Fixtures.vehicle!(driver)
    Fixtures.settings!()

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/driver/create")

    render_click(view, "toggle_women_only")
    render_submit(view, "create_trip", %{"fuel_share" => "150"})

    assert has_element?(view, "#stage-mpesa-phone")

    render_change(view, "stage_phone", %{"value" => "+254712345678"})
    assert view |> element("#stage-mpesa-phone") |> render() =~ "+254712345678"
    html = view |> element("#activate-stage-mpesa") |> render_click()

    assert html =~ "STK push sent"
    assert html =~ "Complete your M-Pesa payment"
    assert has_element?(view, "#mpesa-progress")
    assert has_element?(view, "#stage-stk-resend-form")

    trip = Repo.one!(from(t in VirtualStage.Transit.Trip, where: t.driver_id == ^driver.id))
    assert trip.status == :pending_activation
    assert trip.stage_fee_checkout_id

    checkout =
      Repo.one!(
        from(r in VirtualStage.Billing.MpesaCheckoutRequest, where: r.trip_id == ^trip.id)
      )

    assert {:ok, _} =
             Billing.fail_checkout(checkout.checkout_request_id, %{
               "ResultCode" => 1037,
               "ResultDesc" => "DS timeout user cannot be reached"
             })

    assert render(view) =~ "M-Pesa could not complete"
  end

  test "a successful STK activates the stage and ends the progress card", %{conn: conn} do
    driver =
      Fixtures.user!(%{
        full_name: "STK Success Driver",
        kyc_status: :verified,
        pochi_phone_number: "+254712345002"
      })

    _vehicle = Fixtures.vehicle!(driver)
    Fixtures.settings!()

    {:ok, view, _html} = live(sign_in_driver(conn, driver), "/driver/create")

    render_click(view, "toggle_women_only")
    render_submit(view, "create_trip", %{"fuel_share" => "150"})

    view |> element("#activate-stage-mpesa") |> render_click()

    trip = Repo.one!(from(t in VirtualStage.Transit.Trip, where: t.driver_id == ^driver.id))

    checkout =
      Repo.one!(
        from(r in VirtualStage.Billing.MpesaCheckoutRequest, where: r.trip_id == ^trip.id)
      )

    assert {:ok, _} = Billing.confirm_checkout(checkout.checkout_request_id, "TESTRECEIPT")
    assert Repo.get!(VirtualStage.Transit.Trip, trip.id).status == :open
    assert render(view) =~ "Stage is live"
    refute render(view) =~ "Complete your M-Pesa payment"
  end
end
