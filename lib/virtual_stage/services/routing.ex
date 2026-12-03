defmodule VirtualStage.Services.Routing do
  @moduledoc """
  Route geometry provider. Google Directions returns the encoded road polyline;
  the offline provider builds corridor-shaped lines from `VirtualStage.RouteCatalog`.
  """

  @callback route(origin :: Geo.Point.t(), destination :: Geo.Point.t()) ::
              {:ok, Geo.LineString.t()} | {:error, term()}

  def route(origin, destination) do
    VirtualStage.Services.impl(:routing).route(origin, destination)
  end

  @doc """
  Decodes a Google encoded polyline into `{lng, lat}` coordinates.
  """
  def decode_polyline(polyline) when is_binary(polyline) do
    do_decode(polyline, 0, 0, [])
  end

  defp do_decode("", _lat, _lng, acc), do: Enum.reverse(acc)

  defp do_decode(polyline, lat, lng, acc) do
    {lat_delta, rest} = decode_value(polyline)
    {lng_delta, rest} = decode_value(rest)
    lat = lat + lat_delta
    lng = lng + lng_delta
    do_decode(rest, lat, lng, [{lng / 100_000, lat / 100_000} | acc])
  end

  defp decode_value(string), do: decode_value(string, 0, 0)

  defp decode_value(<<byte, rest::binary>>, result, shift) do
    result = result + Bitwise.band(byte, 0x1F) * Bitwise.bsl(1, shift)

    if byte >= 0x20 do
      decode_value(rest, result, shift + 5)
    else
      value =
        if Bitwise.band(result, 1) == 1, do: -Bitwise.bsr(result, 1), else: Bitwise.bsr(result, 1)

      {value, rest}
    end
  end
end

defmodule VirtualStage.Services.Routing.Offline do
  @moduledoc false
  @behaviour VirtualStage.Services.Routing

  @impl true
  def route(origin, destination), do: {:ok, VirtualStage.RouteCatalog.route(origin, destination)}
end

defmodule VirtualStage.Services.Routing.GoogleDirections do
  @moduledoc """
  Google Directions client. Falls back to the offline corridor route when no API
  key is configured or the upstream call fails, so trip creation never dead-ends.
  """

  @behaviour VirtualStage.Services.Routing

  require Logger

  @impl true
  def route(origin, destination) do
    config = Application.get_env(:virtual_stage, :google_maps, [])
    key = config[:api_key]

    if key in [nil, ""] do
      VirtualStage.Services.Routing.Offline.route(origin, destination)
    else
      fetch_route(origin, destination, key)
    end
  end

  defp fetch_route(origin, destination, key) do
    {lng1, lat1} = origin.coordinates
    {lng2, lat2} = destination.coordinates

    case Req.get("https://maps.googleapis.com/maps/api/directions/json",
           params: %{
             origin: "#{lat1},#{lng1}",
             destination: "#{lat2},#{lng2}",
             mode: "driving",
             key: key
           },
           receive_timeout: 10_000
         ) do
      {:ok, %{status: 200, body: %{"status" => "OK", "routes" => [route | _]}}} ->
        case get_in(route, ["overview_polyline", "points"]) do
          nil ->
            VirtualStage.Services.Routing.Offline.route(origin, destination)

          encoded ->
            coordinates = VirtualStage.Services.Routing.decode_polyline(encoded)
            {:ok, %Geo.LineString{coordinates: coordinates, srid: 4326}}
        end

      {:ok, %{body: %{"status" => status}}} ->
        Logger.warning("[ROUTING] Google Directions returned #{status}; using offline corridor")
        VirtualStage.Services.Routing.Offline.route(origin, destination)

      {:error, reason} ->
        Logger.warning(
          "[ROUTING] Google Directions failed (#{inspect(reason)}); using offline corridor"
        )

        VirtualStage.Services.Routing.Offline.route(origin, destination)
    end
  end
end
