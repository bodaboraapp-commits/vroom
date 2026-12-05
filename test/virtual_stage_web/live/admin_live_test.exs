defmodule VirtualStageWeb.AdminLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.{Billing, Cms, Crypto, Fixtures, Integrations, Transit}

  setup do
    Fixtures.settings!()

    admin =
      Fixtures.user!(%{
        full_name: "Vroom Admin",
        phone_number: "+254700000001",
        role: :admin
      })

    traveler = Fixtures.user!(%{full_name: "Wanjiku Kamau", gender: :female})
    %{admin: admin, traveler: traveler}
  end

  defp seed_trips(driver, vehicle, count) do
    tomorrow = Date.add(Date.utc_today(), 1)
    base = DateTime.new!(tomorrow, ~T[04:30:00], "Etc/UTC")

    for index <- 1..count do
      Fixtures.trip!(driver, vehicle, %{
        departure_time: DateTime.add(base, index * 10, :minute)
      })
    end
  end

  defp sign_in(conn, user) do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id})
  end

  test "the dashboard is the admin landing page and only shows admin modules", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin")

    assert html =~ "Dashboard"
    assert html =~ "Administrator"
    refute html =~ "Admin modules"
    assert has_element?(view, "a[href='/admin/insights']")
    assert has_element?(view, "a[href='/choose-role']")
    assert has_element?(view, "a[href='/admin/analytics']")
    assert has_element?(view, "a[href='/admin/co2-reduction']")
    assert has_element?(view, "a[href='/admin/routes']")
    assert has_element?(view, "a[href='/admin/stages']")
    assert has_element?(view, "a[href='/admin/driving']")
    assert has_element?(view, "a[href='/admin/vehicles']")
    assert has_element?(view, "a[href='/admin/riding']")
    assert has_element?(view, "a[href='/admin/payments']")
    assert has_element?(view, "a[href='/admin/settings']")
    assert has_element?(view, "a[href='/admin/integrations']")
    assert has_element?(view, "a[href='/admin/insights']")
    assert html =~ "CO₂ Reduction"
    assert html =~ "AI operations"

    # Rider/driver modules stay out of the admin shell.
    refute html =~ "Find a stage"
    refute html =~ "Driver dashboard"
    refute html =~ "Offer a seat"
  end

  test "settings updates stage fees and the launch offer", %{conn: conn, admin: admin} do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/settings")

    assert html =~ "Stage fees"
    assert has_element?(view, "#platform-settings-form")

    view
    |> form("#platform-settings-form", %{
      settings: %{
        traveler_stage_fee_kes: "40",
        driver_stage_fee_kes: "70",
        launch_offer_active: "true",
        launch_free_traveler_swipes: "5",
        launch_free_driver_matches: "4"
      }
    })
    |> render_submit()

    settings = Billing.get_settings()
    assert Decimal.equal?(settings.traveler_stage_fee_kes, Decimal.new("40.00"))
    assert Decimal.equal?(settings.driver_stage_fee_kes, Decimal.new("70.00"))
    assert settings.launch_free_traveler_swipes == 5
    assert settings.launch_free_driver_matches == 4
  end

  test "payments page shows the stage-fee ledger and its KPIs", %{
    conn: conn,
    admin: admin
  } do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()
    trip = Fixtures.trip!(driver, vehicle)
    traveler = Fixtures.user!(%{wallet_balance_kes: Decimal.new("500.00")})
    {:ok, _} = Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/payments")

    assert html =~ "Payments"
    assert has_element?(view, "#admin-payments-table")
    assert has_element?(view, "#payments-table-search")
    assert html =~ "Collected"
    assert html =~ "M-Pesa payments"
    assert html =~ "Wallet payments"
    assert html =~ "Free credits used"
    assert length(Regex.scan(~r/id="admin-payment-/, html)) >= 1
  end

  test "settings toggles the AI features switch", %{conn: conn, admin: admin} do
    {:ok, _} = Billing.update_settings(Billing.get_settings(), %{"ai_features_enabled" => false})

    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/settings")
    assert has_element?(view, "#platform-settings-form")

    view
    |> form("#platform-settings-form", %{settings: %{ai_features_enabled: "true"}})
    |> render_submit()

    assert Billing.get_settings().ai_features_enabled == true
    assert render(view) =~ "Saved."
  end

  test "driving and riding pages list the marketplace", %{
    conn: conn,
    admin: admin,
    traveler: traveler
  } do
    %{driver: _driver} = Fixtures.driver!(%{full_name: "Brian Mwangi"})

    {:ok, driving_view, driving_html} = live(sign_in(conn, admin), "/admin/driving")
    assert driving_html =~ "Driving"
    assert driving_html =~ "Brian Mwangi"
    assert driving_html =~ "Toyota Axio"
    assert has_element?(driving_view, "#driving-table-search")
    assert driving_html =~ "admin-driver-"
    assert has_element?(driving_view, "a[href='/choose-role']")

    {:ok, riding_view, riding_html} = live(sign_in(conn, admin), "/admin/riding")
    assert riding_html =~ "Riding"
    assert riding_html =~ traveler.full_name
    assert has_element?(riding_view, "a[href='/choose-role']")
  end

  test "integrations lists every provider and its mode", %{conn: conn, admin: admin} do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/integrations")

    assert html =~ "Integration"
    assert html =~ "Africa&#39;s Talking SMS" or html =~ "Africa's Talking SMS"
    assert html =~ "Safaricom Daraja"
    assert html =~ "Smile ID KYC"
    assert html =~ "Web Push"
    assert html =~ "Google Maps / Directions"
    assert html =~ "AI provider"
    assert html =~ "Sandbox"
    refute html =~ "Simulated"
    assert has_element?(view, "a[href='/choose-role']")
  end

  test "admin saves sandbox/production keys and toggles the active environment", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/integrations")

    render_submit(view, "save_google_maps", %{
      "integration" => %{
        "sandbox_key" => "sandbox-maps-key",
        "production_key" => "production-maps-key",
        "active_environment" => "sandbox"
      }
    })

    status = Integrations.key_status(:google_maps)
    assert status.sandbox and status.production
    assert Integrations.active_environment(:google_maps) == :sandbox
    assert render(view) =~ "Sandbox active"

    view
    |> element("button[phx-value-provider='google_maps'][phx-value-environment='production']")
    |> render_click()

    assert Integrations.active_environment(:google_maps) == :production
    assert Integrations.google_maps_api_key() == "production-maps-key"
    assert render(view) =~ "Production active"
    assert render(view) =~ "Google Maps now uses Production credentials."
  end

  test "platform analytics shows only the recommended KPIs", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/analytics")

    assert html =~ "Platform analytics"
    assert has_element?(view, "#kpi-dashboard")
    assert html =~ "Marketplace health"

    # The old all-time detail sections were removed to keep the page clean.
    refute html =~ "Supply &amp; demand"
    refute html =~ "Booking funnel"
    refute html =~ "Stage-fee money"
    refute html =~ "Trust &amp; safety"
    refute html =~ "Last 7 days"

    assert has_element?(view, "a[href='/choose-role']")
    assert has_element?(view, "a[href='/admin/driving']")
    assert has_element?(view, "a[href='/admin/vehicles']")
    assert has_element?(view, "a[href='/admin/integrations']")
  end

  test "all admin modules keep the role switch available", %{conn: conn, admin: admin} do
    for path <- [
          "/admin",
          "/admin/analytics",
          "/admin/co2-reduction",
          "/admin/routes",
          "/admin/driving",
          "/admin/riding",
          "/admin/pricing",
          "/admin/settings",
          "/admin/cms",
          "/admin/integrations",
          "/admin/insights"
        ] do
      {:ok, view, _html} = live(sign_in(conn, admin), path)
      assert has_element?(view, "a[href='/choose-role']"), "missing switch on #{path}"
    end
  end

  test "an admin previewing a role is locked out of the console", %{
    conn: conn,
    admin: admin
  } do
    conn = Plug.Test.init_test_session(conn, %{"user_id" => admin.id, "role" => "driver"})

    assert {:error, {:redirect, %{to: target}}} = live(conn, "/admin")
    assert target in ["/driver", "/onboarding?role=driver", "/verify?next=driver"]
  end

  test "an admin previewing a role emulates it without admin chrome", %{
    conn: conn,
    admin: admin
  } do
    %{driver: driver} = Fixtures.driver!(%{full_name: "Brian Mwangi"})

    conn =
      Plug.Test.init_test_session(conn, %{"user_id" => driver.id, "role" => "driver"})

    {:ok, _view, html} = live(conn, "/driver")
    assert html =~ "Driver dashboard"
    assert html =~ "Offer a seat"
    refute html =~ "Platform analytics"
    refute html =~ "Administrator"

    admin_conn =
      Plug.Test.init_test_session(conn, %{"user_id" => admin.id, "role" => "traveler"})

    {:ok, view, html} = live(admin_conn, "/explore")
    refute html =~ "Platform analytics"
    refute html =~ "Administrator"
    assert has_element?(view, "a[href='/choose-role']")
  end

  test "non admins are bounced back to their own view", %{conn: conn, traveler: traveler} do
    conn =
      Plug.Test.init_test_session(conn, %{"user_id" => traveler.id, "role" => "traveler"})

    assert {:error, {:redirect, %{to: target}}} = live(conn, "/admin")
    assert target in ["/explore", "/onboarding?role=traveler"]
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

  test "analytics renders the hero KPI dashboard with period switching", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/analytics")

    assert has_element?(view, "#kpi-dashboard")
    assert html =~ "Marketplace health"
    assert html =~ "Last 30 days"
    assert html =~ "Completed rides"
    assert html =~ "Repeat rider rate"

    # Four hero cards carry a CEO trend sparkline at the bottom...
    assert length(Regex.scan(~r/aria-label="KPI trend"/, html)) == 4
    # ...and the page adds a larger trend-review chart for each of the four.
    assert has_element?(view, "#trend-review")
    assert length(Regex.scan(~r/aria-label="Trend chart for /, html)) == 4

    week = render_click(view, "set_range", %{"range" => "7d"})
    assert week =~ "Last 7 days"

    all = render_click(view, "set_range", %{"range" => "all"})
    assert all =~ "All time"
  end

  test "the Stages module lists and filters platform stages", %{
    conn: conn,
    admin: admin
  } do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!(%{full_name: "Brian Mwangi"})
    trip = Fixtures.trip!(driver, vehicle)

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/routes")

    assert html =~ "Routes"
    assert has_element?(view, "#routes-table")
    assert has_element?(view, "#admin-route-#{trip.id}")
    assert html =~ "Ruiru Stage"
    assert html =~ "Brian Mwangi"
    assert has_element?(view, "a[href='/choose-role']")

    empty = render_click(view, "filter", %{"status" => "cancelled"})
    assert empty =~ "No routes match this filter"

    open = render_click(view, "filter", %{"status" => "open"})
    assert open =~ "Ruiru Stage"
  end

  test "the CO2 Reduction module renders the climate ledger and ESG export", %{
    conn: conn,
    admin: admin
  } do
    Fixtures.user!(%{
      full_name: "Green Commuter",
      total_co2_saved_kg: Decimal.new("80.00"),
      total_shared_rides: 4
    })

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/co2-reduction")

    assert html =~ "CO₂ Reduction"
    assert html =~ "Total CO₂ avoided"
    assert html =~ "Top 5 greenest corridors"
    assert html =~ "Emission baseline"
    assert html =~ "Corporate / university ESG"
    assert has_element?(view, "#export-esg-csv")
    assert has_element?(view, "a[href='/choose-role']")
    assert has_element?(view, "a[href='/admin/payments']")

    assert {:error, {:redirect, %{to: "/admin/esg_report.csv"}}} =
             render_click(view, "export_esg_csv")
  end

  test "the dashboard renders climate impact and the ESG export action", %{
    conn: conn,
    admin: admin
  } do
    Fixtures.user!(%{
      full_name: "Green Commuter",
      total_co2_saved_kg: Decimal.new("250.00"),
      total_shared_rides: 10
    })

    {:ok, view, html} = live(sign_in(conn, admin), "/admin")

    assert html =~ "Platform climate"
    assert html =~ "CO₂ avoided"
    assert html =~ "Solo cars removed"
    assert html =~ "Fuel saved"
    assert html =~ "Top 5 greenest corridors"
    assert has_element?(view, "#export-esg-csv")

    assert {:error, {:redirect, %{to: "/admin/esg_report.csv"}}} =
             render_click(view, "export_esg_csv")
  end

  test "the setting page owns the carbon baseline and saves the CO2 factor", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/settings")

    assert html =~ "Carbon baseline"
    assert html =~ "CO₂ factor"
    assert has_element?(view, "#platform-settings-form")

    view
    |> form("#platform-settings-form", %{
      settings: %{ai_features_enabled: "true", co2_factor_kg_per_km: "0.2100"}
    })
    |> render_submit()

    assert Decimal.equal?(Billing.get_settings().co2_factor_kg_per_km, Decimal.new("0.2100"))

    {:ok, pricing_view, pricing_html} = live(sign_in(conn, admin), "/admin/pricing")
    refute pricing_html =~ "Carbon baseline"

    refute has_element?(
             pricing_view,
             "#pricing-form input[name='settings[co2_factor_kg_per_km]']"
           )
  end

  test "the CMS page edits landing copy without a deploy", %{conn: conn, admin: admin} do
    alias VirtualStage.Cms

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/cms")

    assert html =~ "Website"
    assert html =~ "Public site copy"
    assert has_element?(view, "#website-form")
    assert html =~ "Commuter together"

    html =
      render_submit(view, "save", %{
        "contents" => %{"tagline" => "Ride together", "hero_headline_1" => "Move together."}
      })

    assert html =~ "Saved"
    assert Cms.content_map()["tagline"] == "Ride together"
    assert Cms.content_map()["hero_headline_1"] == "Move together."
  end

  test "routes table pages five records and searches", %{conn: conn, admin: admin} do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!(%{full_name: "Brian Mwangi"})
    trips = seed_trips(driver, vehicle, 12)

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/routes")

    assert has_element?(view, "#routes-search")
    assert html =~ "Total routes"
    assert length(Regex.scan(~r/id="admin-route-/, html)) == 10
    assert html =~ "Page 1 of 2"
    assert Enum.any?(trips, &String.contains?(html, &1.id))

    searched = render_change(view, "search", %{"query" => "does-not-exist"})
    assert searched =~ "No routes match your search."

    reset = render_change(view, "search", %{"query" => ""})
    assert length(Regex.scan(~r/id="admin-route-/, reset)) == 10

    second = render_click(view, "page", %{"page" => "2"})
    assert second =~ "Page 2 of 2"
    assert length(Regex.scan(~r/id="admin-route-/, second)) == 2
  end

  test "driving table merges drivers and their latest stage with paging and search", %{
    conn: conn,
    admin: admin
  } do
    # The setup's verified traveler is also included by the admin driver query,
    # so 11 fixture drivers make 12 rows in total (10 + 2 across two pages).
    for index <- 1..11 do
      %{driver: driver, vehicle: vehicle} =
        Fixtures.driver!(%{full_name: "Driver #{index}"})

      Fixtures.trip!(driver, vehicle)
    end

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/driving")

    assert has_element?(view, "#driving-table-search")
    assert html =~ "Drivers"
    assert html =~ "Total stages"
    assert has_element?(view, "button[phx-value-status='open']")
    assert length(Regex.scan(~r/id="admin-driver-/, html)) == 10
    assert html =~ "Page 1 of 2"

    searched = render_change(view, "search", %{"query" => "does-not-exist"})
    assert searched =~ "No drivers match your search."

    render_change(view, "search", %{"query" => ""})
    second = render_click(view, "page", %{"page" => "2"})
    assert second =~ "Page 2 of 2"
    assert length(Regex.scan(~r/id="admin-driver-/, second)) == 2

    empty = render_click(view, "filter", %{"status" => "cancelled"})
    assert empty =~ "No drivers match this filter."

    open = render_click(view, "filter", %{"status" => "open"})
    assert length(Regex.scan(~r/id="admin-driver-/, open)) == 10
  end

  test "riding page lists riders with paging and search", %{
    conn: conn,
    admin: admin
  } do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!(%{full_name: "Brian Mwangi"})
    _trips = seed_trips(driver, vehicle, 12)

    travelers =
      for index <- 1..12 do
        Fixtures.user!(%{
          full_name: "Rider #{index}",
          wallet_balance_kes: Decimal.new("500.00")
        })
      end

    for traveler <- travelers do
      assert traveler.full_name =~ "Rider"
    end

    _pending_rider = Fixtures.user!(%{full_name: "Pending Rider", kyc_status: :pending})

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/riding")

    assert html =~ "Riders"
    assert has_element?(view, "#admin-riders-table")
    refute has_element?(view, "#admin-bookings-table")
    assert has_element?(view, "#riders-table-search")
    assert has_element?(view, "#add-traveller-button")
    assert has_element?(view, "a[href='/admin/bookings']")
    assert length(Regex.scan(~r/id="admin-rider-/, html)) == 10
    assert has_element?(view, "button[phx-value-status='verified']")
    assert has_element?(view, "button[phx-value-status='pending']")

    pending_filter = render_click(view, "rider_filter", %{"status" => "pending"})
    assert pending_filter =~ "Pending Rider"

    render_click(view, "rider_filter", %{"status" => "all"})
    assert html =~ "Page 1 of 2"

    no_riders = render_change(view, "rider_search", %{"query" => "does-not-exist"})
    assert no_riders =~ "No riders match your search."

    render_change(view, "rider_search", %{"query" => ""})
    rider_page_two = render_click(view, "rider_page", %{"page" => "2"})
    assert rider_page_two =~ "Page 2 of 2"
  end

  test "bookings has a standalone page with filters, search and paging", %{
    conn: conn,
    admin: admin
  } do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!(%{full_name: "Brian Mwangi"})
    trips = seed_trips(driver, vehicle, 12)

    travelers =
      for index <- 1..12 do
        Fixtures.user!(%{
          full_name: "Rider #{index}",
          wallet_balance_kes: Decimal.new("500.00")
        })
      end

    for {trip, traveler} <- Enum.zip(trips, travelers) do
      {:ok, _} = Transit.request_booking(traveler, trip.id, Fixtures.booking_params())
    end

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/bookings")

    assert html =~ "Bookings"
    assert has_element?(view, "#admin-bookings-table")
    assert has_element?(view, "#bookings-table-search")
    assert has_element?(view, "button[phx-value-status='pending_driver']")
    assert length(Regex.scan(~r/id="admin-booking-/, html)) == 10
    assert html =~ "Page 1 of 2"

    no_bookings = render_change(view, "search", %{"query" => "does-not-exist"})
    assert no_bookings =~ "No bookings match your search."

    render_change(view, "search", %{"query" => ""})
    booking_page_two = render_click(view, "page", %{"page" => "2"})
    assert booking_page_two =~ "Page 2 of 2"

    empty = render_click(view, "filter", %{"status" => "cancelled"})
    assert empty =~ "No bookings match this filter."
  end

  test "the integration page saves and encrypts Firebase settings", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/integrations")

    assert has_element?(view, "#firebase-form")
    assert html =~ "Firebase rider login"
    assert html =~ "komiuta"

    service_account =
      Jason.encode!(%{
        "type" => "service_account",
        "project_id" => "komiuta",
        "private_key" => "not-shown-back"
      })

    html =
      view
      |> form("#firebase-form", %{
        firebase: %{
          enabled: "true",
          project_id: "komiuta",
          web_api_key: "AIza-test",
          auth_domain: "komiuta.firebaseapp.com",
          app_id: "1:99186909972:web:test",
          service_account_json: service_account
        }
      })
      |> render_submit()

    assert html =~ "Firebase login settings saved"

    setting = Integrations.get_firebase_setting()
    assert setting.project_id == "komiuta"
    assert setting.web_api_key == "AIza-test"
    assert setting.service_account_encrypted
    refute setting.service_account_encrypted =~ "not-shown-back"
    assert {:ok, decrypted} = Crypto.decrypt(setting.service_account_encrypted)
    assert decrypted == service_account
  end

  test "routes page creates a route from the add form", %{conn: conn, admin: admin} do
    %{driver: driver} = Fixtures.driver!(%{full_name: "Brian Mwangi"})

    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/routes")

    render_click(view, "new_route")
    assert has_element?(view, "#route-form-modal")
    assert has_element?(view, "#route-form")

    html =
      view
      |> form("#route-form", %{
        stage: %{
          driver_id: driver.id,
          origin_name: "Ruiru Stage",
          destination_name: "Afya Centre CBD",
          departure_time: "#{Date.add(Date.utc_today(), 1)}T07:30",
          fuel_share_price_kes: "180",
          open_seats: "3",
          women_only: "false"
        }
      })
      |> render_submit()

    assert html =~ "Route Ruiru Stage → Afya Centre CBD created."
    assert html =~ "Ruiru Stage"
    refute has_element?(view, "#route-form-modal")
  end

  test "vehicles page lists linked vehicles with kpis, search and the add form", %{
    conn: conn,
    admin: admin
  } do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!(%{full_name: "Brian Mwangi"})

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/vehicles")

    assert html =~ "Vehicles"
    assert html =~ "Total vehicles"
    assert html =~ "AI verified"
    assert has_element?(view, "#admin-vehicles-table")
    assert has_element?(view, "#vehicles-table-search")
    assert has_element?(view, "#add-vehicle-button")
    assert html =~ driver.full_name
    assert html =~ vehicle.license_plate
    assert has_element?(view, "#admin-vehicle-#{vehicle.id}")

    render_click(view, "new_vehicle")
    assert has_element?(view, "#vehicle-form-modal")

    render_click(view, "close_form")
    refute has_element?(view, "#vehicle-form-modal")
  end

  test "driving page creates a driver only and links a vehicle separately", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/driving")

    phone = "+2547" <> String.pad_leading(to_string(:rand.uniform(99_999_999)), 8, "0")

    render_click(view, "new_driver")
    assert has_element?(view, "#driver-form-modal")

    html =
      view
      |> form("#driver-form", %{
        driver: %{
          full_name: "Admin Added Driver",
          phone_number: phone,
          pochi_phone_number: "",
          gender: "male"
        }
      })
      |> render_submit()

    assert html =~ "Admin Added Driver added as a driver. Link a vehicle next."
    refute has_element?(view, "#driver-form-modal")
    assert html =~ "No vehicle yet"

    driver = VirtualStage.Accounts.get_user_by_phone(phone)

    render_click(view, "new_vehicle")
    assert has_element?(view, "#vehicle-form-modal")

    html =
      view
      |> form("#vehicle-form", %{
        vehicle: %{
          driver_id: driver.id,
          make_model: "Toyota Fielder",
          license_plate: "KDA 456X",
          color: "White",
          max_seats: "4"
        }
      })
      |> render_submit()

    assert html =~ "Toyota Fielder linked to the driver."
    assert html =~ "Toyota Fielder"
    refute has_element?(view, "#vehicle-form-modal")
  end

  test "driving page publishes a stage from the add form", %{conn: conn, admin: admin} do
    %{driver: driver} = Fixtures.driver!(%{full_name: "Brian Mwangi"})

    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/driving")

    render_click(view, "new_stage")
    assert has_element?(view, "#stage-form-modal")

    html =
      view
      |> form("#stage-form", %{
        stage: %{
          driver_id: driver.id,
          origin_name: "Ruiru Stage",
          destination_name: "Afya Centre CBD",
          departure_time: "#{Date.add(Date.utc_today(), 1)}T08:10",
          fuel_share_price_kes: "170",
          open_seats: "3",
          women_only: "false"
        }
      })
      |> render_submit()

    assert html =~ "Stage published and visible on the platform."
    refute has_element?(view, "#stage-form-modal")
  end

  test "riding page creates a traveller from the add form", %{conn: conn, admin: admin} do
    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/riding")

    phone = "+2547" <> String.pad_leading(to_string(:rand.uniform(99_999_999)), 8, "0")

    render_click(view, "new_traveller")
    assert has_element?(view, "#traveller-form-modal")

    html =
      view
      |> form("#traveller-form", %{
        traveller: %{
          full_name: "Admin Added Rider",
          phone_number: phone,
          gender: "female"
        }
      })
      |> render_submit()

    assert html =~ "Admin Added Rider added as a traveller."
    assert html =~ "Admin Added Rider"
    refute has_element?(view, "#traveller-form-modal")
  end

  test "stage module lists and publishes stages", %{conn: conn, admin: admin} do
    %{driver: driver} = Fixtures.driver!(%{full_name: "Brian Mwangi"})

    {:ok, view, html} = live(sign_in(conn, admin), "/admin/stages")

    assert html =~ "Stages"
    assert has_element?(view, "#stages-table")
    assert has_element?(view, "#stages-table-search")
    assert has_element?(view, "#add-stage-button")
    assert has_element?(view, "a[href='/admin/routes']")

    render_click(view, "new_stage")
    assert has_element?(view, "#stage-form-modal")

    html =
      view
      |> form("#stage-form", %{
        stage: %{
          driver_id: driver.id,
          origin_name: "Ruiru Stage",
          destination_name: "Afya Centre CBD",
          departure_time: "#{Date.add(Date.utc_today(), 1)}T09:15",
          fuel_share_price_kes: "160",
          open_seats: "3",
          women_only: "false"
        }
      })
      |> render_submit()

    assert html =~ "Stage Ruiru Stage → Afya Centre CBD published."
    refute has_element?(view, "#stage-form-modal")
  end

  test "website branding lives under Setting and updates app name, tagline and colour", %{
    conn: conn,
    admin: admin
  } do
    {:ok, settings_view, _html} = live(sign_in(conn, admin), "/admin/settings")

    assert has_element?(settings_view, "#website-settings-link")

    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/settings/website")

    assert has_element?(view, "#website-form")
    assert has_element?(view, "input[name='contents[app_name]']")
    assert has_element?(view, "input[name='contents[tagline]']")
    assert has_element?(view, "select[name='contents[colour_scheme]']")

    html =
      render_submit(view, "save", %{
        "contents" => %{
          "app_name" => "Komiuta",
          "tagline" => "Move together",
          "colour_scheme" => "violet"
        }
      })

    assert html =~ "Website settings updated."
    assert Cms.brand().app_name == "Komiuta"
    assert Cms.brand().tagline == "Move together"
    assert Cms.brand().colour_scheme == "violet"
  end

  test "integration page exposes live connection tests", %{conn: conn, admin: admin} do
    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/integrations")

    assert has_element?(view, "#test-provider-sms")
    assert has_element?(view, "#test-provider-payments")
    assert has_element?(view, "#google_maps-test-button")
    assert has_element?(view, "#ai-test-button")
    assert has_element?(view, "#test-firebase-button")
    assert has_element?(view, "#ai-save-button")

    html =
      render_submit(view, "provider_form", %{
        "provider" => "ai",
        "integration" => %{},
        "action" => "test"
      })

    assert html =~ "No AI API key saved."
    assert html =~ "Not working"
  end

  test "payments table uses the standard admin toolbar, filters and paging", %{
    conn: conn,
    admin: admin,
    traveler: traveler
  } do
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!(%{full_name: "Brian Mwangi"})
    [trip | _] = seed_trips(driver, vehicle, 2)
    {:ok, _booking} = Transit.request_booking(traveler, trip.id, Fixtures.booking_params())

    {:ok, view, _html} = live(sign_in(conn, admin), "/admin/pricing")

    assert has_element?(view, "#admin-payments-table")
    assert has_element?(view, "#payments-table-search")
    assert has_element?(view, "button[phx-value-filter='mpesa']")
    assert has_element?(view, "#payment-status-filter")
    assert has_element?(view, "#payments-table-pagination")

    status_filtered =
      render_change(view, "payment_status_filter", %{"status" => "declined"})

    assert status_filtered =~ "No payments match this filter."

    filtered = render_click(view, "payment_filter", %{"filter" => "mpesa"})
    assert filtered =~ "No payments match this filter."
  end

  test "admin can edit Daraja credentials and toggle sandbox/production", %{
    conn: conn,
    admin: admin
  } do
    {:ok, view, html} = live(sign_in(conn, admin), "/admin/integrations")

    assert html =~ "Safaricom Daraja (M-Pesa)"
    assert has_element?(view, "#payments-config-form")
    assert has_element?(view, "#payments-save-button")
    assert has_element?(view, "#payments-activate-production")

    render_submit(view, "save_payments", %{
      "integration" => %{
        "sandbox_key" => "sandbox-key",
        "sandbox_secret" => "sandbox-secret",
        "sandbox_passkey" => "sandbox-passkey",
        "sandbox_shortcode" => "174379",
        "sandbox_party_b" => "174379",
        "sandbox_transaction_type" => "CustomerPayBillOnline",
        "sandbox_callback_url" => "https://example.com/webhooks/mpesa",
        "production_key" => "production-key",
        "production_secret" => "production-secret",
        "production_passkey" => "production-passkey",
        "production_shortcode" => "7084729",
        "production_party_b" => "5145977",
        "production_transaction_type" => "CustomerBuyGoodsOnline",
        "production_callback_url" => "https://example.com/webhooks/mpesa"
      }
    })

    sandbox_config = Integrations.payment_config()
    assert sandbox_config.environment == :sandbox
    assert sandbox_config.shortcode == "174379"
    assert sandbox_config.party_b == "174379"
    assert sandbox_config.transaction_type == "CustomerPayBillOnline"

    render_click(element(view, "#payments-activate-production"))

    assert Integrations.active_environment(:payments) == :production
    production_config = Integrations.payment_config()
    assert production_config.shortcode == "7084729"
    assert production_config.party_b == "5145977"
    assert production_config.transaction_type == "CustomerBuyGoodsOnline"
  end
end
