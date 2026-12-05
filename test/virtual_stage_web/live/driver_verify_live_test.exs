defmodule VirtualStageWeb.DriverVerifyLiveTest do
  use VirtualStageWeb.ConnCase

  import Phoenix.LiveViewTest

  alias VirtualStage.{Accounts, Fixtures, Verifications}

  defp sign_in(conn, user, role \\ nil) do
    conn
    |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => role})
  end

  test "the ID mockup card shows front then flips to the back", %{conn: conn} do
    driver = Fixtures.user!(%{full_name: "Flip Driver"})

    {:ok, view, html} = live(sign_in(conn, driver, "driver"), "/driver/verify")

    assert html =~ "Take a photo of ID"
    assert html =~ "[FRONT]"
    assert html =~ "Front not added"
    assert html =~ "View back instead"
    assert has_element?(view, "#id-front-face")
    assert has_element?(view, "#id-back-face")

    html = render_click(view, "flip_id")
    assert html =~ "View front instead"
    assert html =~ "[BACK]"
  end

  test "a driver can submit the demo verification and an admin can AI-approve it", %{conn: conn} do
    driver = Fixtures.user!(%{full_name: "Demo Driver"})
    admin = Fixtures.user!(%{full_name: "Vroom Admin", role: :admin})

    {:ok, view, _html} = live(sign_in(conn, driver, "driver"), "/driver/verify")

    assert has_element?(view, "#verification-form")
    assert has_element?(view, "button", "Use sample demo photos")

    render_click(view, "use_demo")
    assert render(view) =~ "Submit for AI review"

    render_click(view, "submit")
    assert render(view) =~ "Verification submitted"

    verification = Verifications.latest_for_user(driver.id)
    assert verification.status == :pending
    assert Accounts.get_user(driver.id).kyc_status == :pending

    {:ok, admin_view, _html} =
      live(sign_in(conn, admin), "/admin/verifications")

    assert has_element?(admin_view, "#verification-#{verification.id}")
    render_click(admin_view, "run_ai", %{"id" => verification.id})
    send(admin_view.pid, {:ai_review, verification.id})

    html = render(admin_view)
    assert html =~ "AI findings"
    assert html =~ "Approve driver"

    render_click(admin_view, "approve", %{"id" => verification.id})

    assert Verifications.get_verification!(verification.id).status == :approved
    assert Accounts.get_user(driver.id).kyc_status == :verified
  end

  test "deleting a submission removes it and resets the driver's open verification page", %{
    conn: conn
  } do
    driver = Fixtures.user!(%{full_name: "Reset Driver"})
    admin = Fixtures.user!(%{full_name: "Vroom Admin", role: :admin})

    {:ok, verification} =
      Verifications.submit(driver, %{
        "id_front" => <<1>>,
        "id_front_type" => "image/png",
        "liveness" => %{"left" => true, "right" => true}
      })

    {:ok, driver_view, _html} = live(sign_in(conn, driver, "driver"), "/driver/verify")
    assert render(driver_view) =~ "Verification submitted"

    {:ok, admin_view, _html} = live(sign_in(conn, admin), "/admin/verifications")
    render_click(admin_view, "ask_delete", %{"id" => verification.id})

    assert {:error, {:live_redirect, %{to: "/admin/verifications"}}} =
             render_click(admin_view, "delete_docs", %{"id" => verification.id})

    assert Verifications.list_verifications() == []
    assert Accounts.get_user(driver.id).kyc_status == :unverified
    assert render(driver_view) =~ "verification was reset"
  end
end
