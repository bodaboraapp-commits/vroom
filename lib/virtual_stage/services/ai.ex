defmodule VirtualStage.Services.AI do
  @moduledoc """
  Applied AI layer. Every feature returns structured JSON, is bounded by a strict
  timeout and fails over to a deterministic local heuristic so AI latency or an
  outage can never block a booking, payment or meetup.

  The provider (OpenAI compatible) is configured under `config :virtual_stage, :ai`.
  When no API key is present the local heuristics run instead - the UI still
  offers the same features, just computed on device.
  """

  require Logger

  alias VirtualStage.{RouteCatalog, Services}

  @interactive_timeout 5_000
  @background_timeout 15_000

  ## Public features

  @doc "Feature 1 - extract make, model, colour and plate from a car photo."
  def extract_vehicle_details(photo_url, opts \\ []) do
    prompt = """
    You are inspecting a photo of a car submitted by a Kenyan rideshare driver.
    Extract the vehicle make/model, colour and Kenyan license plate (format ABC 123X).
    Respond ONLY with JSON: {"make_model": string|null, "color": string|null,
    "license_plate": string|null, "is_clear_photo": boolean, "confidence": number}
    photo_url: #{photo_url}
    """

    run(
      "You are a precise vehicle inspection assistant. Output JSON only.",
      prompt,
      Map.merge(%{timeout: @interactive_timeout, images: [photo_url]}, Map.new(opts)),
      fn -> VirtualStage.Services.AI.Local.extract_vehicle_details(photo_url) end
    )
  end

  @doc "Feature 2 - suggest safe stage landmarks and a fair fuel split per seat."
  def suggest_stage_and_fuel(origin, destination, distance_km, opts \\ []) do
    prompt = """
    A Kenyan commuter carpool runs from #{origin} to #{destination}, about
    #{Float.round(distance_km * 1.0, 1)} km. Suggest 3 well-lit safe pickup
    landmarks along this corridor and a fair fuel split per seat in KES
    (total fuel divided between 3-4 seats, Nairobi petrol prices).
    Respond ONLY with JSON: {"recommended_fuel_min_kes": number,
    "recommended_fuel_max_kes": number, "safe_landmarks": [string]}
    """

    run(
      "You are a Nairobi commuter safety and cost expert. Output JSON only.",
      prompt,
      Enum.into(opts, %{timeout: @interactive_timeout}),
      fn ->
        VirtualStage.Services.AI.Local.suggest_stage_and_fuel(origin, destination, distance_km)
      end
    )
  end

  @doc "Feature 3 - viral WhatsApp group copy for a trip."
  def generate_whatsapp_copy(trip, _opts \\ []) do
    prompt = """
    Write a short WhatsApp message inviting colleagues to share a commuter ride.
    Trip: origin=#{trip[:origin_name]}, destination=#{trip[:destination_name]},
    departure=#{trip[:departure_time]}, open seats=#{trip[:seats]},
    fuel split=#{trip[:fuel_share_price_kes]} KES per seat, driver=#{trip[:driver_name]},
    car=#{trip[:car]}, vibe tags=#{Enum.join(List.wrap(trip[:vibe_tags]), ", ")}.
    Kenya carpool, friendly, 3 short lines with emojis, ends with the link #{trip[:link]}.
    Respond ONLY with JSON: {"whatsapp_message": string}
    """

    run(
      "You write punchy Kenyan WhatsApp group invitations. Output JSON only.",
      prompt,
      %{timeout: @interactive_timeout},
      fn -> VirtualStage.Services.AI.Local.generate_whatsapp_copy(trip) end
    )
  end

  @doc "Feature 4 - parse a natural language commute request."
  def parse_commute_query(text, _opts \\ []) do
    prompt = """
    Parse this Kenyan commuter request into structured fields. Stage names include:
    #{Enum.join(RouteCatalog.stage_names(), ", ")}.
    Query: "#{text}"
    Respond ONLY with JSON: {"origin_query": string|null, "destination_query": string|null,
    "date_offset_days": number, "time_window": string|null, "seats_needed": number,
    "women_only": boolean}
    """

    run(
      "You extract structured commute search filters. Output JSON only.",
      prompt,
      %{timeout: @interactive_timeout},
      fn -> VirtualStage.Services.AI.Local.parse_commute_query(text) end
    )
  end

  @doc "Feature 5 - one line trust summary from recent reviews (Oban background)."
  def summarize_reviews(reviews, vibe_tags, opts \\ []) do
    prompt = """
    Summarize this driver's recent reviews into one friendly line (max 110 chars)
    that helps a traveler decide, staying honest and specific.
    Vibe tags: #{Enum.join(vibe_tags, ", ")}
    Reviews: #{Enum.map_join(reviews, " | ", & &1)}
    Respond ONLY with JSON: {"one_line_summary": string}
    """

    run(
      "You summarize commuter reviews into one line. Output JSON only.",
      prompt,
      Map.merge(%{timeout: @background_timeout}, Map.new(opts)),
      fn -> VirtualStage.Services.AI.Local.summarize_reviews(reviews, vibe_tags) end
    )
  end

  @doc """
  Feature 6 - anti-bypass chat guard. Regex runs first and is authoritative for
  the obvious cases; the LLM only adds judgement for obfuscated numbers.
  """
  def screen_chat_message(content, _opts \\ []) do
    local = VirtualStage.Services.AI.Local.screen_chat_message(content)

    if local["contains_contact_info"] do
      local
    else
      prompt = """
      Detect attempts to share a phone number or M-Pesa/Pochi number in this
      commuter chat message. Mask any detected digits. Respond ONLY with JSON:
      {"contains_contact_info": boolean, "sanitized_content": string,
      "warning_banner": string|null}
      Message: "#{content}"
      """

      case run(
             "You protect a Kenyan carpool platform from fee bypass. Output JSON only.",
             prompt,
             %{timeout: 400},
             fn -> local end
           ) do
        {:ok, result} -> Map.merge(local, result)
        _ -> local
      end
    end
  end

  @doc "Feature 7 - daily route demand and supply gap digest (Oban cron)."
  def route_demand_digest(stats, opts \\ []) do
    prompt = """
    You are the operations analyst for a Kenyan commuter carpooling platform.
    Data for #{stats[:date]}: unmatched searches and supply per corridor:
    #{inspect(stats[:corridors])}
    Write a short markdown digest actionable for the ops team: highlight the top
    underserved corridors, and recommend 2 promo actions.
    Respond ONLY with JSON: {"summary_markdown": string, "top_corridors": [map]}
    """

    run(
      "You are a Nairobi transit operations analyst. Output JSON only.",
      prompt,
      Map.merge(%{timeout: @background_timeout}, Map.new(opts)),
      fn -> VirtualStage.Services.AI.Local.route_demand_digest(stats) end
    )
  end

  @doc "Feature 8 - dispute dossier for a PIN lock or GPS anomaly."
  def dispute_dossier(context, opts \\ []) do
    prompt = """
    Build a dispute dossier for a carpool booking with a PIN lock.
    Context: #{inspect(context)}
    Respond ONLY with JSON: {"risk_level": "low"|"medium"|"high",
    "timeline_summary": string, "recommended_action": string}
    """

    run(
      "You are a fraud analyst. Output JSON only.",
      prompt,
      Map.merge(%{timeout: @background_timeout}, Map.new(opts)),
      fn -> VirtualStage.Services.AI.Local.dispute_dossier(context) end
    )
  end

  ## Infrastructure

  @doc """
  True when the admin toggle is on. UI chips and AI actions are hidden when off.
  """
  def enabled? do
    VirtualStage.Billing.get_settings().ai_features_enabled
  end

  def configured? do
    config()[:api_key] not in [nil, ""]
  end

  def provider do
    config()[:provider] || VirtualStage.Services.AI.OpenAI
  end

  defp config, do: Application.get_env(:virtual_stage, :ai, [])

  defp run(system, user, opts, fallback) do
    enabled = Map.get(opts, :enabled, nil)

    if is_nil(enabled) do
      run(system, user, Map.put(opts, :enabled, enabled?()), fallback)
    else
      do_run(system, user, opts, enabled, fallback)
    end
  end

  defp do_run(system, user, opts, enabled, fallback) do
    if enabled and configured?() do
      messages = [
        %{role: "system", content: system},
        %{role: "user", content: user}
      ]

      try do
        case provider().complete(messages, opts) do
          {:ok, map} when is_map(map) -> {:ok, map}
          {:error, reason} -> log_fallback(reason, fallback)
          _ -> log_fallback(:unexpected_response, fallback)
        end
      rescue
        error ->
          Logger.warning("[AI] provider raised #{inspect(error)}, using local heuristic")
          fallback.()
      catch
        kind, reason ->
          Logger.warning("[AI] provider #{kind} #{inspect(reason)}, using local heuristic")
          fallback.()
      end
    else
      fallback.()
    end
  end

  defp log_fallback(reason, fallback) do
    Logger.warning("[AI] provider unavailable (#{inspect(reason)}), using local heuristic")
    fallback.()
  end

  @doc false
  def normalize_map(value) when is_map(value), do: value
  def normalize_map(_), do: %{}

  @doc false
  def fetch_float(map, key, default) do
    case map[key] do
      value when is_number(value) -> value * 1.0
      value when is_binary(value) -> value |> Float.parse() |> elem(0)
      _ -> default
    end
  end

  @doc false
  def fetch_int(map, key, default) do
    case map[key] do
      value when is_integer(value) -> value
      value when is_float(value) -> trunc(value)
      value when is_binary(value) -> value |> Integer.parse() |> elem(0)
      _ -> default
    end
  end

  @doc false
  def fetch_bool(map, key, default) do
    case map[key] do
      value when is_boolean(value) -> value
      "true" -> true
      "false" -> false
      _ -> default
    end
  end

  @doc false
  def fetch_string(map, key) do
    case map[key] do
      value when is_binary(value) and value != "" -> value
      _ -> nil
    end
  end

  @doc false
  def http_timeout(opts) do
    Map.get(opts, :timeout, @interactive_timeout)
  end

  @doc false
  def services, do: Services
end
