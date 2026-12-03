defmodule VirtualStage.Services.AI.Local do
  @moduledoc """
  Deterministic, on-device heuristics used when no LLM API key is configured or
  when a provider call times out. Each function returns the same structured shape
  as its LLM counterpart so the UI never needs to know the difference.
  """

  alias VirtualStage.RouteCatalog

  ## Feature 1 - vehicle photo extraction (cannot be done offline)

  def extract_vehicle_details(_photo_url) do
    {:ok,
     %{
       "make_model" => nil,
       "color" => nil,
       "license_plate" => nil,
       "is_clear_photo" => false,
       "confidence" => 0.0
     }}
  end

  ## Feature 2 - safe stage & fuel split

  def suggest_stage_and_fuel(origin, destination, distance_km) do
    distance = max(distance_km * 1.0, 1.0)
    min_kes = max(round(distance * 8), 60)
    max_kes = max(round(distance * 14), min_kes + 40)

    {:ok,
     %{
       "recommended_fuel_min_kes" => min_kes,
       "recommended_fuel_max_kes" => max_kes,
       "safe_landmarks" => RouteCatalog.safe_landmarks(origin, destination)
     }}
  end

  ## Feature 3 - WhatsApp share copy

  def generate_whatsapp_copy(trip) do
    departure = trip[:departure_time] || "soon"
    link = trip[:link] || ""

    message =
      """
      🚗 *Virtual Stage* — #{trip[:origin_name]} ➜ #{trip[:destination_name]}
      🕢 #{departure} · #{trip[:seats]} seat(s) open · KES #{trip[:fuel_share_price_kes]}/seat fuel split
      👤 #{trip[:driver_name]} · #{trip[:car]}#{vibe_suffix(trip[:vibe_tags])}
      Book your seat and pick your spot: #{link}
      """
      |> String.trim()

    {:ok, %{"whatsapp_message" => message}}
  end

  defp vibe_suffix(tags) when is_list(tags) and tags != [],
    do: "\n✨ " <> Enum.join(tags, " · ")

  defp vibe_suffix(_), do: ""

  ## Feature 4 - natural language commute parser

  def parse_commute_query(text) do
    downcased = String.downcase(text || "")

    origin = detect_stage(downcased, :origin)
    destination = detect_stage(downcased, :destination)

    {date_offset, date_phrases} =
      cond do
        String.contains?(downcased, ["tomorrow", "kesho"]) -> {1, ["tomorrow", "kesho"]}
        String.contains?(downcased, ["today", "leo"]) -> {0, ["today", "leo"]}
        true -> {0, []}
      end

    text_without_dates =
      Enum.reduce(date_phrases, downcased, fn phrase, acc -> String.replace(acc, phrase, "") end)

    time_window = detect_time(text_without_dates)
    seats = detect_seats(downcased)

    women_only =
      String.contains?(downcased, ["women", "ladies", "female", "wanawake"]) or
        String.contains?(downcased, "women-only")

    {:ok,
     %{
       "origin_query" => origin,
       "destination_query" => destination,
       "date_offset_days" => date_offset,
       "time_window" => time_window,
       "seats_needed" => seats,
       "women_only" => women_only
     }}
  end

  defp detect_stage(text, role) do
    from_match =
      case Regex.run(
             ~r/from\s+([a-z0-9\s]+?)\s+(?:to|going to|->|➜)\s+([a-z0-9\s]+?)(?:\s+(?:today|tomorrow|at|by|kesho|leo)|$)/,
             text
           ) do
        [_, from, to] -> if role == :origin, do: from, else: to
        _ -> nil
      end

    direct = ranked_stage_mentions(text)

    cond do
      from_match not in [nil, ""] ->
        String.trim(from_match) |> titleize()

      role == :origin and length(direct) >= 2 ->
        direct |> Enum.at(0) |> elem(0)

      role == :destination and length(direct) >= 2 ->
        direct |> Enum.at(-1) |> elem(0)

      role == :origin and length(direct) == 1 ->
        Enum.at(direct, 0) |> elem(0)

      true ->
        nil
    end
  end

  # Returns [{stage_name, position}] sorted by where they appear in the text.
  defp ranked_stage_mentions(text) do
    RouteCatalog.stages()
    |> Enum.flat_map(fn stage ->
      name = String.downcase(stage.name)
      area = String.downcase(stage.area)

      cond do
        String.contains?(text, name) -> [{stage.name, index_of(text, name)}]
        String.contains?(text, area) -> [{stage.name, index_of(text, area)}]
        true -> []
      end
    end)
    |> Enum.uniq_by(&elem(&1, 0))
    |> Enum.sort_by(&elem(&1, 1))
  end

  defp index_of(text, needle) do
    case :binary.match(text, needle) do
      {index, _length} -> index
      :nomatch -> 0
    end
  end

  defp titleize(value) do
    value
    |> String.split()
    |> Enum.map_join(" ", &String.capitalize/1)
  end

  defp detect_time(text) do
    case Regex.run(~r/(?<!\d)(\d{1,2})[:.](\d{2})\s*(am|pm)?/, text) do
      [_, hour, minute] -> format_time(hour, minute, nil)
      [_, hour, minute, meridiem] -> format_time(hour, minute, meridiem)
      _ -> nil
    end
  end

  defp format_time(hour, minute, meridiem) do
    hour = String.to_integer(hour)
    minute = String.to_integer(minute)

    hour =
      cond do
        meridiem in ["pm", "PM"] and hour < 12 -> hour + 12
        meridiem in ["am", "AM"] and hour == 12 -> 0
        true -> hour
      end

    "#{String.pad_leading(Integer.to_string(hour), 2, "0")}:#{String.pad_leading(Integer.to_string(minute), 2, "0")}"
  end

  defp detect_seats(text) do
    case Regex.run(~r/(\d)\s*(?:passenger|passengers|people|pax|seats?|watu)/, text) do
      [_, count] -> count |> String.to_integer() |> min(4) |> max(1)
      _ -> 1
    end
  end

  ## Feature 5 - review summary

  def summarize_reviews(reviews, vibe_tags) when is_list(reviews) do
    count = length(reviews)

    tag_phrase =
      case vibe_tags do
        [] ->
          "a dependable commute"

        tags ->
          "a " <> (tags |> Enum.take(2) |> Enum.join(" · ") |> String.downcase()) <> " ride"
      end

    summary =
      cond do
        count == 0 -> "New on Virtual Stage - help others by leaving the first review."
        count < 3 -> "Early riders describe #{tag_phrase}. Verified driver on Kenyan corridors."
        true -> "Known for #{tag_phrase}; regularly praised for punctuality and a calm commute."
      end

    {:ok, %{"one_line_summary" => String.slice(summary, 0, 120)}}
  end

  ## Feature 6 - anti-bypass chat guard

  @phone_pattern ~r/(?:\+?254|0)\s?[17]\d{2}[\s.\-]?\d{3}[\s.\-]?\d{3}/
  @long_digit_run ~r/\d(?:[\s.\-]?\d){8,}/

  def screen_chat_message(content) when is_binary(content) do
    sanitized =
      content
      |> then(fn text -> Regex.replace(@phone_pattern, text, "[number hidden until meetup]") end)
      |> then(fn text ->
        Regex.replace(@long_digit_run, text, fn match ->
          digits = String.replace(match, ~r/[^0-9]/, "")

          if String.length(digits) >= 9 and String.match?(digits, ~r/^(?:\+?254|0)?[17]\d{8}$/) do
            "[number hidden until meetup]"
          else
            match
          end
        end)
      end)

    contains = sanitized != content

    %{
      "contains_contact_info" => contains,
      "sanitized_content" => sanitized,
      "warning_banner" =>
        if(contains,
          do: "Phone numbers are hidden until you meet and confirm the handshake PIN.",
          else: nil
        )
    }
  end

  ## Feature 7 - daily demand digest

  def route_demand_digest(stats) do
    corridors = Map.get(stats, :corridors, [])

    top =
      corridors
      |> Enum.sort_by(&(&1[:gap] || 0), :desc)
      |> Enum.take(3)

    summary =
      case top do
        [] ->
          "## Route demand & supply gap\n\nNo unmatched route alerts were recorded today. Supply is keeping up with demand across all corridors."

        top ->
          lines =
            Enum.map_join(top, "\n", fn corridor ->
              "- **#{corridor[:name]}** — #{corridor[:demand]} unfulfilled searches vs #{corridor[:supply]} open trips (gap #{corridor[:gap]})"
            end)

          """
          ## Route demand & supply gap

          #{lines}

          **Recommended promo actions**
          1. Push a driver incentive on the largest gap corridor for tomorrow's morning peak.
          2. Notify waiting travelers when a driver lists a matching stage today.
          """
      end

    {:ok,
     %{
       "summary_markdown" => String.trim(summary),
       "top_corridors" =>
         Enum.map(top, fn corridor ->
           %{
             "name" => corridor[:name],
             "demand" => corridor[:demand],
             "supply" => corridor[:supply],
             "gap" => corridor[:gap]
           }
         end)
     }}
  end

  ## Feature 8 - dispute dossier

  def dispute_dossier(context) do
    attempts = Map.get(context, :pin_attempts, 0) || 0
    gps = Map.get(context, :gps_mismatch_meters, 0) || 0
    redactions = Map.get(context, :chat_redactions, 0) || 0

    risk =
      cond do
        attempts >= 5 or gps > 500 -> "high"
        attempts >= 3 or redactions > 0 -> "medium"
        true -> "low"
      end

    timeline =
      "Booking #{Map.get(context, :booking_ref, "n/a")}: #{attempts} failed PIN attempt(s), " <>
        "GPS mismatch #{trunc(gps)}m, #{redactions} redacted chat message(s)."

    action =
      case risk do
        "high" ->
          "Hold the stage fee, review GPS and chat logs, contact both commuters before releasing funds."

        "medium" ->
          "Monitor: warn the driver to verify the plate and selfie at the stage; re-check on next report."

        _ ->
          "No action needed: typical pre-meetup retries."
      end

    {:ok, %{"risk_level" => risk, "timeline_summary" => timeline, "recommended_action" => action}}
  end
end
