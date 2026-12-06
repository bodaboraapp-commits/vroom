defmodule VirtualStage.Impact do
  @moduledoc """
  Carbon & Impact engine (PROJECT_SPEC-v2 Section 11).

  Turns a completed shared ride into an immutable per-booking impact receipt and
  lifetime counters on the traveler and driver:

    * `segment_distance_km` â€” PostGIS `ST_Distance(pickup, dropoff)` on the
      geography columns (`/1000` for km), with a Haversine fallback and a 1 km
      floor.
    * `co2_saved_kg` â€” `distance Ã— seats_booked Ã— co2_factor_kg_per_km`, using
      `Decimal` for the database write.
    * `humanize_impact/1` â€” cumulative kg into Kenyan-friendly metaphors
      (Karura trees, litres of petrol, solo cars off the road).

  Nothing here mutates booking status; the atomic credit lives inside
  `VirtualStage.Transit.complete_booking/2`.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Repo
  alias VirtualStage.RouteCatalog
  alias VirtualStage.Transit.Booking

  @min_segment_km 1.0
  @tree_kg Decimal.new("20.0")
  @petrol_kg_per_litre 2.31

  @doc """
  Distance of the booked pickup â†’ dropoff segment in kilometres.

  Primary source is PostGIS on the `GEOGRAPHY` columns (metres / 1000). If the
  points are identical (distance 0) it falls back to a straight-line Haversine
  and everything is clamped to a minimum of `1.0` km.
  """
  def segment_distance_km(%Booking{id: booking_id} = booking) do
    distance_km =
      case postgis_distance_km(booking_id) do
        km when is_number(km) and km > 0.0 -> km
        _ -> haversine_km(booking.pickup_point, booking.dropoff_point)
      end

    max(distance_km, @min_segment_km)
    |> round_to(2)
  end

  @doc """
  COâ‚‚ avoided in kg for a segment: distance Ã— seats Ã— platform factor.
  """
  def co2_saved_kg(distance_km, seats_booked, %Decimal{} = factor) do
    distance_km
    |> to_decimal()
    |> Decimal.mult(Decimal.new(max(seats_booked || 1, 1)))
    |> Decimal.mult(factor)
    |> Decimal.round(2)
  end

  def co2_saved_kg(distance_km, seats_booked, factor) when is_number(factor) do
    co2_saved_kg(distance_km, seats_booked, Decimal.from_float(factor / 1))
  end

  @doc """
  Cumulative impact into relatable local milestones plus the next tree target.

  Accepts a `%User{}` or any map with `total_co2_saved_kg` / `total_shared_rides`.
  """
  def humanize_impact(%{total_co2_saved_kg: kg, total_shared_rides: rides}) do
    kg = kg || Decimal.new("0.00")
    rides = rides || 0
    kg_float = Decimal.to_float(kg)
    trees_fractional = trees_equivalent(kg)
    trees = kg |> Decimal.div(@tree_kg) |> Decimal.round(0, :floor) |> Decimal.to_integer()

    remainder_kg = :math.fmod(kg_float, Decimal.to_float(@tree_kg))
    progress = round(remainder_kg / Decimal.to_float(@tree_kg) * 100)
    kg_to_next = round_to(Decimal.to_float(@tree_kg) - remainder_kg, 2)

    %{
      co2_saved_kg: Decimal.round(kg, 2),
      trees_equivalent: trees,
      trees_equivalent_fractional: trees_fractional,
      trees_equivalent_label: trees_label(kg),
      fuel_liters_saved: Float.round(kg_float / @petrol_kg_per_litre, 1),
      cars_off_road: rides,
      tree_progress_percent: min(max(progress, 0), 100),
      kg_to_next_tree: kg_to_next,
      next_tree_kg: round_to((trees + 1) * Decimal.to_float(@tree_kg), 2)
    }
  end

  @doc """
  Fractional Karura-tree equivalent (20 kg COâ‚‚ per mature tree), rounded to
  four decimal places.
  """
  def trees_equivalent(kg, decimals \\ 4) do
    kg
    |> to_decimal()
    |> Decimal.div(@tree_kg)
    |> Decimal.round(decimals)
  end

  @doc "Karura-tree equivalent as a fixed four-decimal label, e.g. `0.1350`."
  def trees_label(kg) do
    kg
    |> trees_equivalent()
    |> Decimal.to_float()
    |> :erlang.float_to_binary(decimals: 4)
  end

  @doc "Human COâ‚‚ label, e.g. `2.7 kg`."
  def co2_label(%Decimal{} = kg), do: "#{Decimal.round(kg, 2)} kg"
  def co2_label(kg) when is_number(kg), do: "#{Float.round(kg / 1, 2)} kg"
  def co2_label(_), do: "0 kg"

  @doc """
  Pre-formatted WhatsApp Status / social share text for a completed ride.
  Contains no PII â€” only the route, COâ‚‚, tree equivalent and app link.
  """
  def share_text(origin, destination, co2_kg) do
    """
    ðŸŒ± I shared a ride from #{origin} to #{destination} on Vroom and saved #{co2_label(co2_kg)} of COâ‚‚ today â€” about #{trees_label(co2_kg)} Karura tree(s) worth of clean air. ðŸš—âž¡ï¸ðŸ¤

    Commute together. Split the fare. Help Nairobi breathe.
    https://virtualstage.co.ke
    """
    |> String.trim()
  end

  # Three decimals: an early platform at a few kg of COâ‚‚ would otherwise round
  # to 0.00 metric tons even though rides have happened.
  def total_tonnes(%Decimal{} = kg), do: kg |> Decimal.div(Decimal.new(1000)) |> Decimal.round(3)
  def total_tonnes(kg) when is_number(kg), do: Float.round(kg / 1000, 3)

  def litres_saved(%Decimal{} = kg),
    do: kg |> Decimal.to_float() |> Kernel./(@petrol_kg_per_litre) |> Float.round(1)

  def min_segment_km, do: @min_segment_km
  def tree_kg, do: @tree_kg
  def petrol_kg_per_litre, do: @petrol_kg_per_litre

  defp postgis_distance_km(booking_id) do
    Repo.one(
      from b in Booking,
        where: b.id == ^booking_id,
        select: fragment("ST_Distance(?, ?) / 1000.0", b.pickup_point, b.dropoff_point)
    )
  end

  defp haversine_km(%Geo.Point{coordinates: {lng_a, lat_a}}, %Geo.Point{
         coordinates: {lng_b, lat_b}
       }) do
    RouteCatalog.haversine({lat_a, lng_a}, {lat_b, lng_b}) / 1000.0
  end

  defp haversine_km(_pickup, _dropoff), do: 0.0

  defp to_decimal(value) when is_float(value), do: Decimal.from_float(value)
  defp to_decimal(%Decimal{} = value), do: value
  defp to_decimal(value) when is_integer(value), do: Decimal.new(value)

  defp round_to(value, decimals) when is_float(value) do
    Float.round(value, decimals)
  end

  defp round_to(value, _decimals), do: value
end
