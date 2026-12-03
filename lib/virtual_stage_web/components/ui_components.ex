defmodule VirtualStageWeb.UiComponents do
  @moduledoc """
  Small reusable UI atoms shared across the commuter screens (SPEC Section 11):
  eco-impact badges/pills that hide themselves for users with no saved CO₂.
  """

  use VirtualStageWeb, :html

  @doc "Cumulative CO₂ badge for a profile header; renders only when > 0 kg."
  attr :user, :map, required: true
  attr :class, :any, default: nil

  def eco_badge(assigns) do
    kg = Map.get(assigns.user, :total_co2_saved_kg) || Decimal.new("0.00")

    assigns =
      assign(assigns, :kg, kg) |> assign(:show?, Decimal.compare(kg, Decimal.new("0")) == :gt)

    ~H"""
    <span
      :if={@show?}
      class={[
        "inline-flex items-center gap-1 rounded-full bg-brand-cyan-soft px-2.5 py-1 text-xs font-semibold text-brand-cyan-deep ring-1 ring-brand-cyan/25",
        @class
      ]}
    >
      🌱 {Decimal.round(@kg, 1)} kg CO₂ saved
    </span>
    """
  end

  @doc """
  Compact inline trend sparkline for the admin KPI cards. `values` is an ordered
  numeric series; the component normalises it into an SVG polyline.
  """
  attr :values, :list, required: true
  attr :class, :any, default: nil
  attr :height, :integer, default: 34

  def sparkline(assigns) do
    values = Enum.map(assigns.values || [], &to_float/1)
    points = sparkline_points(values, assigns.height)
    last_point = List.last(points)
    point_string = Enum.map_join(points, " ", fn point -> "#{point.x},#{point.y}" end)

    assigns =
      assigns
      |> assign(:points, point_string)
      |> assign(
        :area,
        "0," <>
          Integer.to_string(assigns.height - 2) <>
          " " <> point_string <> " 100," <> Integer.to_string(assigns.height - 2)
      )
      |> assign(:last_point, last_point)
      |> assign(:show?, length(values) >= 2)

    ~H"""
    <svg
      :if={@show?}
      viewBox={"0 0 100 " <> Integer.to_string(@height)}
      preserveAspectRatio="none"
      class={["w-full overflow-visible", @class]}
      role="img"
      aria-label="KPI trend"
    >
      <line
        x1="0"
        y1={Integer.to_string(@height - 2)}
        x2="100"
        y2={Integer.to_string(@height - 2)}
        stroke="currentColor"
        stroke-opacity="0.12"
        stroke-width="1"
      />
      <polygon points={@area} fill="currentColor" fill-opacity="0.12" />
      <polyline
        fill="none"
        stroke="currentColor"
        stroke-width="2"
        stroke-linecap="round"
        stroke-linejoin="round"
        points={@points}
      />
      <circle :if={@last_point} cx={@last_point.x} cy={@last_point.y} r="2.2" fill="currentColor" />
    </svg>
    """
  end

  defp sparkline_points([], _height), do: []

  defp sparkline_points(values, height) do
    count = length(values)
    min = Enum.min(values)
    max = Enum.max(values)
    range = max - min

    values
    |> Enum.with_index()
    |> Enum.map(fn {value, index} ->
      x = if count == 1, do: 0, else: index / (count - 1) * 100

      y =
        if range == 0 do
          height - 2
        else
          height - 2 - (value - min) / range * (height - 6)
        end

      %{x: Float.round(x / 1, 1), y: Float.round(y / 1, 1)}
    end)
  end

  defp to_float(value) when is_float(value), do: value
  defp to_float(value) when is_integer(value), do: value / 1

  defp to_float(%Decimal{} = value), do: Decimal.to_float(value)

  defp to_float(_value), do: 0.0

  @doc "Compact eco pill for swipe cards."
  attr :kg, :any, required: true
  attr :class, :any, default: nil

  def eco_pill(assigns) do
    kg = assigns.kg || Decimal.new("0.00")

    assigns =
      assign(assigns, :kg, kg) |> assign(:show?, Decimal.compare(kg, Decimal.new("0")) == :gt)

    ~H"""
    <span
      :if={@show?}
      class={[
        "inline-flex items-center gap-1 rounded-full bg-brand-cyan-soft px-2 py-0.5 text-[11px] font-semibold text-brand-cyan-deep ring-1 ring-brand-cyan/25",
        @class
      ]}
    >
      🌱 {Decimal.round(@kg, 1)} kg CO₂ saved
    </span>
    """
  end

  @doc """
  Trend chart for the analytics dashboard. Supports bar, line and area
  presentations so additive metrics (counts, money) use columns while rates use
  lines and continuous quantities use an area. Includes a y-axis scale, zero
  baseline, gridlines and date labels for start/middle/latest buckets.
  """
  attr :values, :list, required: true
  attr :labels, :list, default: []
  attr :label, :string, required: true
  attr :value, :string, required: true
  attr :delta, :string, default: nil
  attr :delta_class, :string, default: "text-muted"
  attr :axis_prefix, :string, default: ""
  attr :axis_suffix, :string, default: ""
  attr :type, :atom, default: :line, values: [:bar, :line, :area]
  attr :class, :any, default: nil

  def trend_chart(assigns) do
    values = Enum.map(assigns.values || [], &to_float/1)
    labels = assigns.labels || []
    max = nice_max(Enum.max(values ++ [0.0]))
    geometry = chart_geometry(values, max, assigns.type)

    assigns =
      assigns
      |> assign(:line, geometry.line)
      |> assign(:area, geometry.area)
      |> assign(:bars, geometry.bars)
      |> assign(:bar_width, geometry.bar_width)
      |> assign(:points, geometry.points)
      |> assign(:last_point, geometry.last_point)
      |> assign(:show?, length(values) >= 2)
      |> assign(:y_max, axis_label(max, assigns.axis_prefix, assigns.axis_suffix))
      |> assign(:y_mid, axis_label(max / 2, assigns.axis_prefix, assigns.axis_suffix))
      |> assign(:x_first, List.first(labels) || "start")
      |> assign(:x_mid, Enum.at(labels, div(length(labels), 2)) || "")
      |> assign(:x_last, List.last(labels) || "latest")

    ~H"""
    <div class={["rounded-2xl border border-slate-200/70 bg-slate-50/50 p-4", @class]}>
      <div class="flex items-start justify-between gap-3">
        <div class="min-w-0">
          <p class="text-xs font-semibold text-slate-500">{@label}</p>
          <p class="mt-1 font-display text-2xl font-extrabold tabular-nums text-brand-slate">
            {@value}
          </p>
        </div>
        <p
          :if={@delta}
          class={[
            "shrink-0 rounded-full bg-white px-2.5 py-1 text-[11px] font-semibold ring-1 ring-slate-200",
            @delta_class
          ]}
        >
          {@delta}
        </p>
      </div>

      <div :if={@show?} class="mt-4 grid grid-cols-[40px_1fr] gap-2">
        <div class="flex h-32 flex-col justify-between text-right text-[10px] tabular-nums text-slate-400">
          <span>{@y_max}</span>
          <span>{@y_mid}</span>
          <span>0</span>
        </div>
        <div class="min-w-0">
          <div class="h-32">
            <svg
              viewBox="0 0 100 100"
              preserveAspectRatio="none"
              class="h-full w-full overflow-visible text-brand-cyan-deep"
              role="img"
              aria-label={"Trend chart for " <> @label}
              data-chart-type={@type}
            >
              <line
                :for={y <- [4, 28, 52, 76, 100]}
                x1="0"
                y1={y}
                x2="100"
                y2={y}
                stroke="#E2E8F0"
                stroke-width="0.6"
              />

              <g :if={@type == :bar}>
                <rect
                  :for={bar <- @bars}
                  x={bar.x}
                  y={bar.y}
                  width={@bar_width}
                  height={bar.height}
                  rx="1.2"
                  fill="currentColor"
                  fill-opacity="0.8"
                />
              </g>

              <g :if={@type in [:line, :area]}>
                <polygon :if={@type == :area} points={@area} fill="currentColor" fill-opacity="0.12" />
                <polyline
                  fill="none"
                  stroke="currentColor"
                  stroke-width="2"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  vector-effect="non-scaling-stroke"
                  points={@line}
                />
                <circle
                  :for={point <- @points}
                  :if={@type == :line and point.value > 0}
                  cx={point.x}
                  cy={point.y}
                  r="1.4"
                  fill="currentColor"
                />
                <circle
                  :if={@last_point}
                  cx={@last_point.x}
                  cy={@last_point.y}
                  r="2.2"
                  fill="currentColor"
                />
              </g>
            </svg>
          </div>
          <div class="mt-1.5 flex justify-between gap-2 text-[10px] text-slate-400">
            <span>{@x_first}</span>
            <span class="truncate">{@x_mid}</span>
            <span>{@x_last}</span>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp chart_geometry([], _max, _type) do
    %{line: "", area: "", bars: [], bar_width: 1, points: [], last_point: nil}
  end

  defp chart_geometry(values, max, _type) do
    count = length(values)
    slot = 100 / count
    bar_width = slot * 0.55

    points =
      values
      |> Enum.with_index()
      |> Enum.map(fn {value, index} ->
        x = if count == 1, do: 50, else: 2 + index / (count - 1) * 96
        y = 100 - value / max * 96

        %{
          x: Float.round(x / 1, 1),
          y: Float.round(y / 1, 1),
          value: value
        }
      end)

    bars =
      values
      |> Enum.with_index()
      |> Enum.map(fn {value, index} ->
        y = 100 - value / max * 96
        x = slot * index + (slot - bar_width) / 2

        %{
          x: Float.round(x / 1, 2),
          y: Float.round(y / 1, 2),
          height: Float.round(100 - y, 2)
        }
      end)

    line = Enum.map_join(points, " ", fn point -> "#{point.x},#{point.y}" end)
    area = "0,100 " <> line <> " 100,100"

    %{
      line: line,
      area: area,
      bars: bars,
      bar_width: Float.round(bar_width / 1, 2),
      points: points,
      last_point: List.last(points)
    }
  end

  defp nice_max(max) when max <= 0, do: 1.0

  defp nice_max(max) do
    magnitude = :math.pow(10, :math.floor(:math.log10(max)))
    normalized = max / magnitude

    step =
      cond do
        normalized <= 1 -> 1
        normalized <= 2 -> 2
        normalized <= 5 -> 5
        true -> 10
      end

    step * magnitude
  end

  defp axis_label(value, prefix, suffix) do
    number =
      if value == Float.round(value, 0) do
        Integer.to_string(trunc(value))
      else
        :erlang.float_to_binary(value / 1, decimals: 1)
      end

    prefix <> number <> suffix
  end
end
