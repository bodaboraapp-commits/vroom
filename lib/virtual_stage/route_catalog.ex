defmodule VirtualStage.RouteCatalog do
  @moduledoc """
  The Kenyan commuter corridor graph used when Google Maps is unavailable and as
  the seed data for demo trips.

  Every "Virtual Stage" is a named, well known pickup landmark with a coordinate.
  Corridors give the ordered waypoints a route should follow so PostGIS
  `ST_LineLocatePoint` matching behaves like the real road, not a straight line.
  """

  @stages [
    %{name: "Ruiru Stage", area: "Ruiru", lat: -1.1468, lng: 36.9612},
    %{name: "Kahawa Wendani", area: "Thika Road", lat: -1.1932, lng: 36.9306},
    %{name: "Kasarani Stage", area: "Thika Road", lat: -1.2217, lng: 36.8977},
    %{name: "Thika Road Mall", area: "Thika Road", lat: -1.2170, lng: 36.8900},
    %{name: "Juja Stage", area: "Juja", lat: -1.1018, lng: 37.0144},
    %{name: "Githurai 45", area: "Thika Road", lat: -1.2090, lng: 36.9290},
    %{name: "Muthaiga Stage", area: "Muthaiga", lat: -1.2470, lng: 36.8400},
    %{name: "Afya Centre CBD", area: "Nairobi CBD", lat: -1.2864, lng: 36.8230},
    %{name: "Railways Stage CBD", area: "Nairobi CBD", lat: -1.2920, lng: 36.8260},
    %{name: "Westlands Stage", area: "Westlands", lat: -1.2650, lng: 36.8030},
    %{name: "Kangemi Stage", area: "Waiyaki Way", lat: -1.2680, lng: 36.7480},
    %{name: "Waiyaki Way Stage", area: "Waiyaki Way", lat: -1.2640, lng: 36.7900},
    %{name: "South B Stage", area: "Mombasa Road", lat: -1.3167, lng: 36.8333},
    %{name: "Nyayo Stadium", area: "Mombasa Road", lat: -1.3040, lng: 36.8230},
    %{name: "Mlolongo Stage", area: "Mombasa Road", lat: -1.3940, lng: 36.9430},
    %{name: "Karen Stage", area: "Karen", lat: -1.3190, lng: 36.7070},
    %{name: "Rongai Stage", area: "Rongai", lat: -1.3950, lng: 36.7490},
    %{name: "Ruaka Stage", area: "Kiambu Road", lat: -1.2050, lng: 36.7800},
    %{name: "Kikuyu Stage", area: "Kikuyu", lat: -1.2460, lng: 36.6680}
  ]

  @corridors %{
    "ruiru-cbd" => [
      "Ruiru Stage",
      "Kahawa Wendani",
      "Kasarani Stage",
      "Muthaiga Stage",
      "Afya Centre CBD"
    ],
    "juja-cbd" => [
      "Juja Stage",
      "Githurai 45",
      "Kasarani Stage",
      "Muthaiga Stage",
      "Afya Centre CBD"
    ],
    "ruaka-westlands" => ["Ruaka Stage", "Waiyaki Way Stage", "Westlands Stage"],
    "kikuyu-cbd" => [
      "Kikuyu Stage",
      "Kangemi Stage",
      "Waiyaki Way Stage",
      "Westlands Stage",
      "Afya Centre CBD"
    ],
    "karen-cbd" => ["Karen Stage", "South B Stage", "Nyayo Stadium", "Railways Stage CBD"],
    "rongai-cbd" => ["Rongai Stage", "Nyayo Stadium", "Railways Stage CBD"],
    "mlolongo-cbd" => ["Mlolongo Stage", "Nyayo Stadium", "Railways Stage CBD"],
    "southb-westlands" => ["South B Stage", "Nyayo Stadium", "Westlands Stage"]
  }

  @safe_landmarks %{
    "ruiru-cbd" => [
      "Shell petrol station forecourt, Ruiru",
      "Kahawa Wendani footbridge (well lit)",
      "Kasarani Stadium security post"
    ],
    "juja-cbd" => [
      "JKUAT main gate",
      "Githurai 45 pedestrian bridge",
      "Kasarani Stadium security post"
    ],
    "ruaka-westlands" => ["Ruaka Two Rivers mall pickup bay", "Waiyaki Way ABC Place forecourt"],
    "kikuyu-cbd" => ["Kikuyu stage shed", "Kangemi Shell forecourt", "Westlands Sarit Centre bay"],
    "karen-cbd" => [
      "Karen Hub mall bay",
      "South B Capital Centre forecourt",
      "Nyayo Stadium gate"
    ],
    "rongai-cbd" => ["Rongai Tuskys bay", "Nyayo Stadium gate"],
    "mlolongo-cbd" => ["Mlolongo stage shed", "Nyayo Stadium gate"],
    "southb-westlands" => [
      "South B Capital Centre forecourt",
      "Nyayo Stadium gate",
      "Westlands Sarit Centre bay"
    ]
  }

  def stages, do: @stages

  def stage_names, do: Enum.map(@stages, & &1.name)

  def find_stage(name) when is_binary(name) do
    normalized = String.downcase(String.trim(name))

    Enum.find(@stages, fn stage ->
      String.downcase(stage.name) == normalized or
        String.downcase(stage.area) == normalized or
        String.contains?(String.downcase(stage.name), normalized)
    end)
  end

  def find_stage(_), do: nil

  def nearest_stage(%Geo.Point{coordinates: {lng, lat}}) do
    Enum.min_by(@stages, fn stage -> haversine({lat, lng}, {stage.lat, stage.lng}) end)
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
    from = nearest_stage(origin)
    to = nearest_stage(destination)

    waypoints =
      case corridor(from.name, to.name) do
        {:ok, names} ->
          names
          |> Enum.map(&find_stage/1)
          |> snap_ends(origin, destination)

        :error ->
          [
            %{
              name: from.name,
              lat: origin.coordinates |> elem(1),
              lng: origin.coordinates |> elem(0)
            },
            %{
              name: to.name,
              lat: (from.lat + to.lat) / 2,
              lng: (from.lng + to.lng) / 2
            },
            %{
              name: to.name,
              lat: destination.coordinates |> elem(1),
              lng: destination.coordinates |> elem(0)
            }
          ]
      end

    %Geo.LineString{coordinates: Enum.map(waypoints, &{&1.lng * 1.0, &1.lat * 1.0}), srid: 4326}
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
    Enum.find_value(@corridors, :error, fn {_key, names} ->
      cond do
        List.last(names) == from_name and hd(names) == to_name -> {:ok, names}
        hd(names) == from_name and List.last(names) == to_name -> {:ok, Enum.reverse(names)}
        true -> nil
      end
    end)
  end

  def corridor_key(from_name, to_name) do
    cond do
      corridor(from_name, to_name) != :error ->
        Enum.find_value(@corridors, fn {key, names} ->
          if (hd(names) == from_name and List.last(names) == to_name) or
               (hd(names) == to_name and List.last(names) == from_name) do
            key
          end
        end)

      true ->
        nil
    end
  end

  def safe_landmarks(from_name, to_name) do
    case corridor_key(from_name, to_name) do
      nil -> ["Petrol station forecourt near the stage", "Lit footbridge or mall entrance"]
      key -> Map.get(@safe_landmarks, key, [])
    end
  end

  @doc """
  Approximate road distance in km between two points, scaled by 1.28 to account
  for the difference between straight line and Nairobi road geometry.
  """
  def distance_km(%Geo.Point{} = a, %Geo.Point{} = b) do
    haversine(coord_pair(a), coord_pair(b)) * 1.28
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
