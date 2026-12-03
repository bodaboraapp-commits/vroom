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
      |> assign(:last_point, last_point)
      |> assign(:show?, length(values) >= 2)

    ~H"""
    <svg
      :if={@show?}
      viewBox={"0 0 100 " <> Integer.to_string(@height)}
      preserveAspectRatio="none"
      class={["mt-2 h-8 w-full overflow-visible", @class]}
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
  Larger area trend chart for the analytics "Trend review" section. Shows the
  selected period as an area + line with the latest point highlighted.
  """
  attr :values, :list, required: true
  attr :label, :string, required: true
  attr :value, :string, required: true
  attr :delta, :string, default: nil
  attr :delta_class, :string, default: "text-muted"
  attr :class, :any, default: nil

  def trend_chart(assigns) do
    values = Enum.map(assigns.values || [], &to_float/1)
    {line, area, last_point} = chart_geometry(values)

    assigns =
      assigns
      |> assign(:line, line)
      |> assign(:area, area)
      |> assign(:last_point, last_point)
      |> assign(:show?, length(values) >= 2)

    ~H"""
    <div class={["rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100", @class]}>
      <div class="flex items-start justify-between gap-2">
        <p class="text-[11px] font-semibold text-muted">{@label}</p>
        <p class="font-display text-lg font-extrabold tabular-nums text-brand-slate">{@value}</p>
      </div>

      <p :if={@delta} class={["text-[11px] font-semibold", @delta_class]}>{@delta}</p>

      <svg
        :if={@show?}
        viewBox="0 0 200 64"
        preserveAspectRatio="none"
        class="mt-3 h-20 w-full text-brand-cyan-deep"
        role="img"
        aria-label={"Trend chart for " <> @label}
      >
        <polygon points={@area} fill="currentColor" fill-opacity="0.12" />
        <polyline
          fill="none"
          stroke="currentColor"
          stroke-width="2"
          stroke-linecap="round"
          stroke-linejoin="round"
          points={@line}
        />
        <circle :if={@last_point} cx={@last_point.x} cy={@last_point.y} r="2.5" fill="currentColor" />
      </svg>

      <div class="mt-1 flex items-center justify-between text-[10px] text-muted">
        <span>start</span>
        <span>latest</span>
      </div>
    </div>
    """
  end

  defp chart_geometry([]), do: {"", "", nil}

  defp chart_geometry(values) do
    count = length(values)
    min = Enum.min(values)
    max = Enum.max(values)
    range = max - min

    points =
      values
      |> Enum.with_index()
      |> Enum.map(fn {value, index} ->
        x = if count == 1, do: 0, else: index / (count - 1) * 200

        y =
          if range == 0 do
            62
          else
            62 - (value - min) / range * 56
          end

        %{x: Float.round(x / 1, 1), y: Float.round(y / 1, 1)}
      end)

    line = Enum.map_join(points, " ", fn point -> "#{point.x},#{point.y}" end)
    area = "0,64 " <> line <> " 200,64"

    {line, area, List.last(points)}
  end

end
