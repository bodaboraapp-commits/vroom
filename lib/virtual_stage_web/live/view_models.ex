defmodule VirtualStageWeb.ViewModels do
  @moduledoc """
  Maps domain structs onto the presentational shapes used by
  `VirtualStageWeb.PreviewComponents` (lifted into the production LiveViews).

  Keeping the mapping here means the components stay pure/presentational and the
  contexts stay free of UI concerns.
  """

  alias VirtualStage.{RouteCatalog, Transit}

  @tone_cycle [:cyan, :violet, :amber, :rose, :green, :slate]

  def money(%Decimal{} = amount), do: amount |> Decimal.round(0) |> Decimal.to_string(:normal)
  def money(nil), do: "0"
  def money(value) when is_integer(value), do: Integer.to_string(value)
  def money(value) when is_binary(value), do: value

  def kes(%Decimal{} = amount), do: "KES " <> money(amount)
  def kes(value), do: "KES " <> money(value)

  def initials(nil), do: "VS"

  def initials(name) do
    name
    |> String.split()
    |> Enum.take(2)
    |> Enum.map_join(&String.first/1)
    |> String.upcase()
  end

  def tone_for(id) do
    index = :erlang.phash2(id, length(@tone_cycle))
    Enum.at(@tone_cycle, index)
  end

  def time_hhmm(%DateTime{} = datetime) do
    datetime
    |> DateTime.add(3 * 3600, :second)
    |> Calendar.strftime("%-I:%M %p")
  end

  def time_hhmm(_), do: "--:--"

  def date_label(%DateTime{} = datetime) do
    datetime
    |> DateTime.add(3 * 3600, :second)
    |> Calendar.strftime("%a %-d %b")
  end

  def date_label(_), do: ""

  def driver_view(%{driver: driver}) when not is_nil(driver) do
    %{
      name: driver.full_name,
      initials: initials(driver.full_name),
      tone: tone_for(driver.id),
      rating: decimal_to_float(driver.rating_avg),
      rides: driver.rating_count,
      verified: driver.kyc_status == :verified,
      ai_summary: driver.ai_review_summary,
      co2_saved_kg: Decimal.round(driver.total_co2_saved_kg || Decimal.new("0.00"), 1),
      shared_rides: driver.total_shared_rides || 0,
      eco?:
        Decimal.compare(
          driver.total_co2_saved_kg || Decimal.new("0.00"),
          Decimal.new("0")
        ) == :gt
    }
  end

  def driver_view(_), do: driver_view(%{driver: nil})

  def vehicle_view(nil), do: %{make_model: "Vehicle", color: "", plate: ""}

  def vehicle_view(vehicle) do
    %{
      make_model: vehicle.make_model,
      color: vehicle.color,
      plate: vehicle.license_plate
    }
  end

  @doc """
  Builds the swipe-card view model from a `%Trip{}` with driver + vehicle
  preloaded. `opts` carries the traveler's search context (pickup/dropoff names,
  seats needed, women_only preference) so the card can show match details.
  """
  def trip_card(%Transit.Trip{} = trip, opts \\ %{}) do
    driver = driver_view(%{driver: trip.driver})
    vehicle = vehicle_view(trip.vehicle)

    pickup = Map.get(opts, :pickup_name) || trip.origin_name
    dropoff = Map.get(opts, :dropoff_name) || trip.destination_name
    via = corridor_label(trip.origin_name, trip.destination_name)
    distance = RouteCatalog.distance_km(trip.origin_point, trip.destination_point)

    impact = Map.get(opts, :impact) || %{co2_kg: Decimal.new("0.00"), rides: 0}

    %{
      id: trip.id,
      driver: driver,
      vehicle: vehicle,
      co2_saved_kg: impact.co2_kg,
      shared_rides: impact.rides,
      layout: if(length(trip.open_seat_positions) <= 3, do: :hatch, else: :sedan),
      total_seats: trip.total_seats,
      seat_note: seat_note(trip),
      origin: trip.origin_name,
      destination: trip.destination_name,
      via: via,
      departure: time_hhmm(trip.departure_time),
      arrival: time_hhmm(DateTime.add(trip.departure_time, round(distance / 25 * 3600), :second)),
      duration: "#{max(round(distance / 25 * 60), 5)} min",
      pickup: pickup,
      dropoff: dropoff,
      price: money(trip.fuel_share_price_kes),
      seats_left: trip.available_seats,
      match: match_percent(trip, opts),
      women_only: trip.women_only,
      vibes: driver_vibes(trip),
      ai_summary: driver.ai_summary || "Verified driver on this route.",
      ai_tip: ai_tip(trip),
      landmarks: RouteCatalog.safe_landmarks(trip.origin_name, trip.destination_name),
      stops: stops(trip),
      raw: trip
    }
  end

  defp driver_vibes(%{driver: %{vibe_tags: tags}}) when is_list(tags), do: Enum.take(tags, 3)
  defp driver_vibes(_), do: []

  defp seat_note(trip) do
    case length(trip.open_seat_positions) do
      0 -> "Full"
      count -> "#{count} seat#{if count == 1, do: "", else: "s"} open · RHD"
    end
  end

  defp ai_tip(trip) do
    case RouteCatalog.safe_landmarks(trip.origin_name, trip.destination_name) do
      [] -> "Meet at the lit stage shelter and confirm the plate before boarding."
      [landmark | _] -> "Meet at #{landmark} — well lit and easy to find."
    end
  end

  defp stops(trip) do
    corridor =
      case RouteCatalog.corridor(trip.origin_name, trip.destination_name) do
        {:ok, names} -> names
        :error -> [trip.origin_name, trip.destination_name]
      end

    total = length(corridor)
    distance = RouteCatalog.distance_km(trip.origin_point, trip.destination_point)

    corridor
    |> Enum.with_index()
    |> Enum.map(fn {name, index} ->
      fraction = if total <= 1, do: 0.0, else: index / (total - 1)
      eta = round(distance / 25 * 3600 * fraction)

      %{name: name, time: time_hhmm(DateTime.add(trip.departure_time, eta, :second))}
    end)
  end

  defp corridor_label(origin, destination) do
    case RouteCatalog.corridor_key(origin, destination) do
      nil -> "shortest route"
      "ruiru-cbd" -> "Thika Road"
      "juja-cbd" -> "Thika Superhighway"
      "ruaka-westlands" -> "Limuru Road"
      "kikuyu-cbd" -> "Waiyaki Way"
      "karen-cbd" -> "Ngong Road"
      "rongai-cbd" -> "Magadi Road"
      "mlolongo-cbd" -> "Mombasa Road"
      "southb-westlands" -> "Mombasa Road / Westlands"
      _ -> "shortest route"
    end
  end

  defp match_percent(trip, opts) do
    women_bonus = if opts[:women_only] && trip.women_only, do: 6, else: 0
    seats_bonus = if trip.available_seats >= Map.get(opts, :seats_needed, 1), do: 4, else: 0
    base = 82 + women_bonus + seats_bonus + :erlang.phash2(trip.id, 9)
    min(base, 99)
  end

  @doc "The seat selection view model for `PreviewComponents.seat_map/1`."
  def seat_state(%Transit.Trip{} = trip) do
    %{open: trip.open_seat_positions, booked: MapSet.to_list(Transit.seats_state(trip).booked)}
  end

  def chat_bubble(message, current_user_id) do
    from =
      cond do
        message.sender_id == nil ->
          :ai

        message.was_redacted_by_ai and String.starts_with?(message.content, "Suggested meetup") ->
          :ai

        message.sender_id == current_user_id ->
          :traveler

        true ->
          :driver
      end

    %{
      from: from,
      text: message.content,
      at: message.inserted_at && time_hhmm(message.inserted_at)
    }
  end

  def avatar_view(user) do
    %{initials: initials(user.full_name), tone: tone_for(user.id)}
  end

  defp decimal_to_float(nil), do: 5.0
  defp decimal_to_float(%Decimal{} = value), do: value |> Decimal.to_float() |> Float.round(1)
  defp decimal_to_float(value) when is_number(value), do: value * 1.0
end
