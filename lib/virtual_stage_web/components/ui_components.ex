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
end
