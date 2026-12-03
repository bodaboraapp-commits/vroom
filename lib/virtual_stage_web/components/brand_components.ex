defmodule VirtualStageWeb.BrandComponents do
  @moduledoc """
  Vroom brand lockups. The wordmark renders the "oo" as an infinity road: a
  thick slate road loop with cyan dashed lane markers at the centre.
  """

  use VirtualStageWeb, :html

  attr :class, :any, default: nil

  def wordmark(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-baseline font-display font-extrabold tracking-tight leading-none",
      @class
    ]}>
      <span class="sr-only">Vroom</span>
      <span aria-hidden="true">Vr</span>
      <svg
        aria-hidden="true"
        viewBox="0 0 96 46"
        class="mx-[0.04em] h-[0.78em] w-auto self-center"
        fill="none"
      >
        <path
          d="M12 23C12 11 25 7 35 16C43 23 53 23 61 16C71 7 84 11 84 23C84 35 71 39 61 30C53 23 43 23 35 30C25 39 12 35 12 23Z"
          stroke="currentColor"
          stroke-width="9"
          stroke-linecap="round"
          stroke-linejoin="round"
        />
        <path
          d="M12 23C12 11 25 7 35 16C43 23 53 23 61 16C71 7 84 11 84 23C84 35 71 39 61 30C53 23 43 23 35 30C25 39 12 35 12 23Z"
          stroke="var(--color-brand-cyan)"
          stroke-width="1.8"
          stroke-dasharray="1.6 5.2"
          stroke-linecap="round"
        />
      </svg>
      <span aria-hidden="true">m</span>
    </span>
    """
  end
end
