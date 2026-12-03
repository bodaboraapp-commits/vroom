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
      "inline-flex items-baseline font-display font-black uppercase tracking-tight leading-none",
      @class
    ]}>
      <span class="sr-only">Vroom</span>
      <span aria-hidden="true">VR</span>
      <svg
        aria-hidden="true"
        viewBox="0 0 100 68"
        class="mx-[0.06em] h-[1.05em] w-auto self-center"
        fill="none"
      >
        <path
          d="M50 34C38 6 5 8 5 34C5 60 38 62 50 34C62 6 95 8 95 34C95 60 62 62 50 34Z"
          stroke="currentColor"
          stroke-width="10"
          stroke-linecap="round"
          stroke-linejoin="round"
        />
        <path
          d="M50 34C38 6 5 8 5 34C5 60 38 62 50 34C62 6 95 8 95 34C95 60 62 62 50 34Z"
          stroke="#6EC6E2"
          stroke-width="4.5"
          stroke-dasharray="5 8"
          stroke-linecap="round"
        />
      </svg>
      <span aria-hidden="true">M</span>
    </span>
    """
  end
end
