defmodule VirtualStage.Services.AITest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.{Fixtures, RouteCatalog}
  alias VirtualStage.Services.AI

  setup do
    Fixtures.settings!(%{ai_features_enabled: true})
    :ok
  end

  test "natural language commute parser extracts the corridor, date, time and preferences" do
    assert {:ok, result} =
             AI.parse_commute_query(
               "Women-only ride from Kahawa Wendani to Westlands tomorrow at 7:30 AM for 2 passengers"
             )

    assert result["women_only"] == true
    assert result["date_offset_days"] == 1
    assert result["time_window"] == "07:30"
    assert result["seats_needed"] == 2
    assert result["origin_query"] =~ "Kahawa"
  end

  test "natural language parser handles today and no preferences" do
    assert {:ok, result} = AI.parse_commute_query("Ruiru to CBD today at 6:15")

    assert result["date_offset_days"] == 0
    assert result["time_window"] == "06:15"
    refute result["women_only"]
  end

  test "anti-bypass chat guard masks Kenyan phone formats" do
    for text <- [
          "call me 0712 345 678",
          "mine is +254 722 000 222",
          "254733000333 works",
          "reach me on 0112-345-678"
        ] do
      result = AI.screen_chat_message(text)
      assert result["contains_contact_info"], "expected to mask #{inspect(text)}"
      refute result["sanitized_content"] =~ ~r/\d{3}/
    end

    safe = AI.screen_chat_message("I will be at the Shell stage at 7")
    refute safe["contains_contact_info"]
    assert safe["sanitized_content"] == "I will be at the Shell stage at 7"
  end

  test "safe stage and fuel advisor returns a sensible range and landmarks" do
    assert {:ok, result} = AI.suggest_stage_and_fuel("Ruiru Stage", "Afya Centre CBD", 18.0)

    assert result["recommended_fuel_min_kes"] >= 60
    assert result["recommended_fuel_max_kes"] > result["recommended_fuel_min_kes"]
    assert is_list(result["safe_landmarks"])
    assert result["safe_landmarks"] != []
  end

  test "WhatsApp copy is generated with the route, price and link" do
    assert {:ok, result} =
             AI.generate_whatsapp_copy(%{
               origin_name: "Ruiru Stage",
               destination_name: "Afya Centre CBD",
               departure_time: "7:30 AM",
               seats: 3,
               fuel_share_price_kes: "150.00",
               driver_name: "Brian",
               car: "Silver Toyota Axio",
               vibe_tags: ["Chatty", "Music On"],
               link: "http://localhost:4000/trip/abc"
             })

    message = result["whatsapp_message"]
    assert message =~ "Ruiru Stage"
    assert message =~ "Afya Centre CBD"
    assert message =~ "150"
    assert message =~ "http://localhost:4000/trip/abc"
  end

  test "review summariser produces a one line summary" do
    assert {:ok, result} =
             AI.summarize_reviews(["Great ride", "Very punctual", "Quiet car"], ["Quiet Ride"])

    assert is_binary(result["one_line_summary"])
    assert String.length(result["one_line_summary"]) <= 120
  end

  test "daily demand digest highlights the biggest gaps" do
    stats = %{
      date: "2026-12-03",
      corridors: [
        %{name: "Juja → CBD", demand: 12, supply: 2, gap: 10},
        %{name: "Mlolongo → CBD", demand: 5, supply: 4, gap: 1}
      ],
      unmatched_alerts: 17,
      open_trips: 6
    }

    assert {:ok, result} = AI.route_demand_digest(stats)
    assert result["summary_markdown"] =~ "Juja"
    assert [%{"gap" => 10} | _] = result["top_corridors"]
  end

  test "dispute dossier escalates a locked PIN with GPS mismatch" do
    assert {:ok, result} =
             AI.dispute_dossier(%{
               booking_ref: "abc123",
               status: :accepted,
               pin_attempts: 5,
               gps_mismatch_meters: 1200,
               chat_redactions: 2,
               traveler: "Wanjiku",
               driver: "Brian"
             })

    assert result["risk_level"] == "high"
    assert result["timeline_summary"] =~ "5 failed PIN"
    assert result["recommended_action"] =~ "Hold"
  end

  test "AI can be switched off by the admin toggle" do
    Fixtures.settings!(%{ai_features_enabled: false})
    refute AI.enabled?()
  end

  test "offline route catalog exposes Kenyan stages and corridors" do
    assert RouteCatalog.find_stage("Ruiru Stage")
    assert RouteCatalog.find_stage("ruiru")
    assert "Afya Centre CBD" in RouteCatalog.stage_names()

    assert %Geo.LineString{} =
             RouteCatalog.route(
               Fixtures.stage_point("Ruiru Stage"),
               Fixtures.stage_point("Afya Centre CBD")
             )
  end
end
