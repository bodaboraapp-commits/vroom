defmodule VirtualStageWeb.AdminLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.{Billing, Fixtures}

  setup do
    Fixtures.settings!()

    admin =
      Fixtures.user!(%{
        full_name: "Virtual Stage Admin",
        phone_number: "+254700000001",
        role: :admin
      })

    traveler = Fixtures.user!(%{full_name: "Wanjiku Kamau", gender: :female})
    %{admin: admin, traveler: traveler}
  end

  defp sign_in(conn, user) do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id})
  end

  test "admin settings update fees and the AI toggle", %{conn: conn, admin: admin} do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin")

    assert html =~ "Platform settings"
    assert has_element?(view, "#platform-settings-form")

    view
    |> form("#platform-settings-form", %{
      settings: %{
        traveler_stage_fee_kes: "40",
        driver_stage_fee_kes: "70",
        launch_offer_active: "true",
        launch_free_traveler_swipes: "5",
        launch_free_driver_matches: "4",
        ai_features_enabled: "true"
      }
    })
    |> render_submit()

    settings = Billing.get_settings()
    assert Decimal.equal?(settings.traveler_stage_fee_kes, Decimal.new("40.00"))
    assert Decimal.equal?(settings.driver_stage_fee_kes, Decimal.new("70.00"))
    assert settings.launch_free_traveler_swipes == 5
  end

  test "the admin console only shows admin modules until a view is picked", %{conn: conn, admin: admin} do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin")

    assert html =~ "Administrator"
    assert html =~ "Platform analytics"
    assert has_element?(view, "a[href='/choose-role']")

    # Rider/driver modules stay out of the admin shell.
    refute html =~ "Find a stage"
    refute html =~ "Driver dashboard"
    refute html =~ "Offer a seat"
    refute html =~ "Wallet"
  end

  test "non admins are bounced back to their own view", %{conn: conn, traveler: traveler} do
    conn =
      Plug.Test.init_test_session(conn, %{"user_id" => traveler.id, "role" => "traveler"})

    assert {:error, {:redirect, %{to: target}}} = live(conn, "/admin")
    assert target in ["/explore", "/onboarding?role=traveler"]
  end

  test "platform analytics renders the KPIs, funnel, money and switch view", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/analytics")

    assert html =~ "Platform analytics"
    assert html =~ "Marketplace"
    assert html =~ "Supply &amp; demand"
    assert html =~ "Booking funnel"
    assert html =~ "Stage-fee money"
    assert html =~ "Trust &amp; safety"
    assert html =~ "Last 7 days"

    # The admin section keeps the rider/driver switch available.
    assert has_element?(view, "a[href='/choose-role']")
    assert has_element?(view, "a[href='/admin/analytics']")
    assert has_element?(view, "a[href='/admin/insights']")
  end

  test "admin settings and insights keep the view switch", %{conn: conn, admin: admin} do
    {:ok, settings_view, _html} = live(sign_in(conn, admin), "/admin")
    assert has_element?(settings_view, "a[href='/choose-role']")
    assert has_element?(settings_view, "a[href='/admin/analytics']")

    {:ok, insights_view, _html} = live(sign_in(conn, admin), "/admin/insights")
    assert has_element?(insights_view, "a[href='/choose-role']")
    assert has_element?(insights_view, "a[href='/admin/analytics']")
  end

  test "AI insights render the digest, corridor gaps and flagged bookings", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/insights")

    assert html =~ "Demand intelligence"
    assert html =~ "Route demand vs supply"
    assert html =~ "Flagged bookings"

    html = render_click(view, "generate")
    assert html =~ "Generating" or html =~ "Daily digest"
  end
end
