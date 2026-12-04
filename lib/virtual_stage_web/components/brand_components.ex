defmodule VirtualStageWeb.BrandComponents do
  @moduledoc """
  Vroom brand lockups. The wordmark renders the "oo" as an infinity road: a
  thick slate road loop with cyan dashed lane markers at the centre.
  """

  use VirtualStageWeb, :html

  attr :class, :any, default: nil
  attr :name, :string, default: nil

  def wordmark(assigns) do
    name = assigns.name || VirtualStage.Cms.app_name()
    assigns = assign(assigns, :name, name)
    assigns = assign(assigns, :vroom?, String.downcase(String.trim(name)) == "vroom")

    ~H"""
    <.vroom_wordmark :if={@vroom?} class={@class} name={@name} />

    <span
      :if={!@vroom?}
      class={[
        "inline-flex items-center gap-2 font-display font-black uppercase tracking-tight leading-none",
        @class
      ]}
    >
      <span class="grid size-[1.35em] place-items-center rounded-[0.3em] bg-brand-cyan font-display text-[0.55em] font-black text-white">
        {String.first(@name) |> String.upcase()}
      </span>
      <span aria-hidden="true">{String.upcase(@name)}</span>
      <span class="sr-only">{@name}</span>
    </span>
    """
  end

  defp vroom_wordmark(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center font-display font-black uppercase tracking-tight leading-none",
      @class
    ]}>
      <span class="sr-only">{@name}</span>
      <span aria-hidden="true">VR</span>
      <svg
        aria-hidden="true"
        viewBox="-6 0 112 68"
        class="mx-[0.07em] h-[0.8em] w-auto"
        fill="none"
      >
        <path
          d="M50 34C38 6 5 8 5 34C5 60 38 62 50 34C62 6 95 8 95 34C95 60 62 62 50 34Z"
          stroke="currentColor"
          stroke-width="15"
          stroke-linecap="round"
          stroke-linejoin="round"
        />
        <path
          d="M50 34C38 6 5 8 5 34C5 60 38 62 50 34"
          stroke="var(--color-brand-cyan)"
          stroke-width="5.2"
          stroke-dasharray="5.5 9"
          stroke-linecap="round"
        />
        <path
          d="M50 34C62 6 95 8 95 34C95 60 62 62 50 34"
          stroke="var(--color-brand-cyan)"
          stroke-width="5.2"
          stroke-dasharray="5.5 9"
          stroke-linecap="round"
        />
      </svg>
      <span aria-hidden="true">M</span>
    </span>
    """
  end
end
