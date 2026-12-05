defmodule VirtualStage.RouteCatalog do
  @moduledoc """
  The Kenyan commuter corridor graph used when Google Maps is unavailable and as
  the seed data for demo trips.

  Every "Vroom" is a named, well known pickup landmark with a coordinate.
  Corridors give the ordered waypoints a route should follow so PostGIS
  `ST_LineLocatePoint` matching behaves like the real road, not a straight line.

  **Strictly database-hosted (2026-12-04):** stages, corridors and the corridor
  safe-landmark copy are read from the `stages` / `routes` tables on every call.
  There are no hardcoded lists in this module anymore — the database (seeded by
  migration `20261204170000`, landmarks by `20261204210000`) is the single source
  of truth. Add a stage/corridor with a migration; do not hardcode it here.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Repo

  @default_safe_landmarks [
    "Petrol station forecourt near the stage",
    "Lit footbridge or mall entrance"
  ]

  @doc "Every stage (pickup landmark) currently registered in the database."
  def stages do
    Repo.all(
      from s in "stages",
        select: %{name: s.name, area: s.area, lat: s.lat, lng: s.lng},
        order_by: [asc: s.name]
    )
  end

  def stage_names, do: Enum.map(stages(), & &1.name)

  def find_stage(name) when is_binary(name) do
    normalized = String.downcase(String.trim(name))

    stages()
    |> Enum.find(fn stage ->
      String.downcase(stage.name) == normalized or
        String.downcase(stage.area) == normalized or
        String.contains?(String.downcase(stage.name), normalized)
    end)
  end

  def find_stage(_), do: nil

  def nearest_stage(%Geo.Point{coordinates: {lng, lat}}) do
    stages()
    |> Enum.min_by(fn stage -> haversine({lat, lng}, {stage.lat, stage.lng}) end, fn -> nil end)
  end

  def to_point(%{lat: lat, lng: lng}), do: %Geo.Point{coordinates: {lng, lat}, srid: 4326}

  def point_from_lat_lng(lat, lng) when is_number(lat) and is_number(lng) do
    %Geo.Point{coordinates: {lng * 1.0, lat * 1.0}, srid: 4326}
  end

  @doc """
  Builds a line string for a commute. If both endpoints map to known stages on a
  known corridor the real corridor waypoints are used, otherwise the line falls
  back to a small elbow between the two points.
  """
  def route(%Geo.Point{} = origin, %Geo.Point{} = destination) do
    case {nearest_stage(origin), nearest_stage(destination)} do
      {%{name: from_name}, %{name: to_name} = to} ->
        case corridor(from_name, to_name) do
          {:ok, names} ->
            names
            |> Enum.map(&find_stage/1)
            |> Enum.reject(&is_nil/1)
            |> snap_ends(origin, destination)

          :error ->
            elbow(origin, destination, nearest_stage(origin), to)
        end

      _ ->
        elbow(origin, destination, nil, nil)
    end
    |> then(fn waypoints ->
      %Geo.LineString{
        coordinates: Enum.map(waypoints, &{&1.lng * 1.0, &1.lat * 1.0}),
        srid: 4326
      }
    end)
  end

  defp elbow(origin, destination, from, to) do
    {origin_lng, origin_lat} = origin.coordinates
    {dest_lng, dest_lat} = destination.coordinates
    mid_lat = if from && to, do: (from.lat + to.lat) / 2, else: (origin_lat + dest_lat) / 2
    mid_lng = if from && to, do: (from.lng + to.lng) / 2, else: (origin_lng + dest_lng) / 2

    [
      %{
        name: (from && from.name) || "Origin",
        lat: origin_lat,
        lng: origin_lng
      },
      %{name: (to && to.name) || "Waypoint", lat: mid_lat, lng: mid_lng},
      %{
        name: (to && to.name) || "Destination",
        lat: dest_lat,
        lng: dest_lng
      }
    ]
  end

  defp snap_ends(stages, origin, destination) do
    {first_lng, first_lat} = origin.coordinates
    {last_lng, last_lat} = destination.coordinates
    first = %{name: "Origin", lat: first_lat, lng: first_lng}
    last = %{name: "Destination", lat: last_lat, lng: last_lng}

    [first | stages] ++ [last]
  end

  @doc """
  Finds the corridor that connects two stage names (in either direction).
  """
  def corridor(from_name, to_name) do
    Enum.find_value(route_rows(), :error, fn %{stage_names: names} ->
      cond do
        List.last(names) == from_name and hd(names) == to_name -> {:ok, names}
        hd(names) == from_name and List.last(names) == to_name -> {:ok, Enum.reverse(names)}
        true -> nil
      end
    end)
  end

  def corridor_key(from_name, to_name) do
    Enum.find_value(route_rows(), fn %{key: key, origin: origin, destination: destination} ->
      if (origin == from_name and destination == to_name) or
           (origin == to_name and destination == from_name) do
        key
      end
    end)
  end

  def safe_landmarks(from_name, to_name) do
    case corridor_key(from_name, to_name) do
      nil ->
        @default_safe_landmarks

      key ->
        case Enum.find(route_rows(), &(&1.key == key)) do
          %{safe_landmarks: landmarks} when is_list(landmarks) and landmarks != [] -> landmarks
          _ -> []
        end
    end
  end

  # Every corridor with its endpoint stage names and database-hosted landmarks.
  defp route_rows do
    Repo.all(
      from r in "routes",
        join: origin_stage in "stages",
        on: origin_stage.id == r.origin_stage_id,
        join: destination_stage in "stages",
        on: destination_stage.id == r.destination_stage_id,
        select: %{
          key: r.key,
          origin: origin_stage.name,
          destination: destination_stage.name,
          stage_names: r.stage_names,
          safe_landmarks: r.safe_landmarks
        },
        order_by: [asc: r.key]
    )
  end

  @doc """
  Approximate road distance in km between two points, scaled by 1.28 to account
  for the difference between straight line and Nairobi road geometry.
  """
  def distance_km(%Geo.Point{} = a, %Geo.Point{} = b) do
    haversine(coord_pair(a), coord_pair(b)) * 1.28 / 1000
  end

  defp coord_pair(%Geo.Point{coordinates: {lng, lat}}), do: {lat, lng}

  def haversine({lat1, lng1}, {lat2, lng2}) do
    r = 6_371_000
    d_lat = deg2rad(lat2 - lat1)
    d_lng = deg2rad(lng2 - lng1)

    a =
      :math.sin(d_lat / 2) ** 2 +
        :math.cos(deg2rad(lat1)) * :math.cos(deg2rad(lat2)) * :math.sin(d_lng / 2) ** 2

    r * 2 * :math.atan2(:math.sqrt(a), :math.sqrt(1 - a))
  end

  defp deg2rad(deg), do: deg * :math.pi() / 180.0
end
