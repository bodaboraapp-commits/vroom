defmodule VirtualStageWeb.PageHTML do
  @moduledoc """
  Public marketing/landing pages rendered by PageController.
  """
  use VirtualStageWeb, :html

  alias VirtualStageWeb.PreviewComponents

  embed_templates "page_html/*"

  @doc "Flat human avatar illustration used for the public team cards."
  attr :label, :string, required: true
  attr :gradient_id, :string, required: true
  attr :bg_from, :string, default: "#38BDF8"
  attr :bg_to, :string, default: "#075985"
  attr :skin, :string, required: true
  attr :hair, :string, required: true
  attr :shirt, :string, required: true
  attr :hair_path, :string, required: true
  attr :glasses, :boolean, default: false
  attr :beard, :boolean, default: false
  attr :earrings, :boolean, default: false
  attr :class, :any, default: "size-16 shrink-0 rounded-full shadow-sm ring-2 ring-white"

  def team_avatar(assigns) do
    ~H"""
    <svg
      viewBox="0 0 96 96"
      class={@class}
      role="img"
      aria-label={@label}
    >
      <defs>
        <linearGradient id={@gradient_id} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stop-color={@bg_from} />
          <stop offset="1" stop-color={@bg_to} />
        </linearGradient>
      </defs>

      <circle cx="48" cy="48" r="48" fill={"url(##{@gradient_id})"} />
      <path fill={@shirt} d="M8 96c5-22 22-31 40-31s35 9 40 31z" />
      <rect x="41" y="53" width="14" height="14" rx="6" fill={@skin} />
      <circle cx="29" cy="42" r="4" fill={@skin} />
      <circle cx="67" cy="42" r="4" fill={@skin} />
      <ellipse cx="48" cy="40" rx="19" ry="21" fill={@skin} />
      <path fill={@hair} d={@hair_path} />

      <circle cx="41" cy="40" r="2" fill="#1F2937" />
      <circle cx="55" cy="40" r="2" fill="#1F2937" />
      <path
        d="M43 49c2 2.2 8 2.2 10 0"
        fill="none"
        stroke="#1F2937"
        stroke-width="1.6"
        stroke-linecap="round"
      />

      <g :if={@glasses} fill="none" stroke="#1F2937" stroke-width="1.5">
        <rect x="33" y="35" width="12" height="9" rx="3" />
        <rect x="51" y="35" width="12" height="9" rx="3" />
        <path d="M45 39h6" />
      </g>

      <path
        :if={@beard}
        d="M31 43c0 12 7 20 17 20s17-8 17-20c-3 6-9 9-17 9s-14-3-17-9z"
        fill={@hair}
        opacity="0.9"
      />
      <circle :if={@earrings} cx="29" cy="50" r="2.2" fill="#FBBF24" />
      <circle :if={@earrings} cx="67" cy="50" r="2.2" fill="#FBBF24" />
    </svg>
    """
  end

  @doc "Standard section eyebrow: outlined icon tile + uppercase label."
  attr :label, :string, required: true
  attr :icon, :string, default: "hero-sparkles"
  attr :tone, :atom, default: :cyan, values: [:cyan, :emerald, :amber, :violet, :sky, :glass]
  attr :carbon, :boolean, default: false
  attr :class, :any, default: nil

  def section_badge(assigns) do
    {tile, label} =
      case assigns.tone do
        :emerald ->
          {"bg-emerald-100 text-emerald-700 ring-emerald-200", "text-emerald-700"}

        :amber ->
          {"bg-amber-50 text-amber-700 ring-amber-200", "text-amber-700"}

        :violet ->
          {"bg-violet-50 text-violet-700 ring-violet-200", "text-violet-700"}

        :sky ->
          {"bg-sky-50 text-sky-700 ring-sky-200", "text-sky-700"}

        :glass ->
          {"bg-white/10 text-brand-cyan ring-white/15", "text-brand-cyan"}

        _ ->
          {"bg-brand-cyan-soft text-brand-cyan-deep ring-brand-cyan/20", "text-brand-cyan-deep"}
      end

    assigns = assigns |> assign(:tile_classes, tile) |> assign(:label_classes, label)

    ~H"""
    <div class={["flex items-center gap-3", @class]}>
      <span
        class={[
          "grid size-14 shrink-0 place-items-center rounded-2xl ring-1",
          @tile_classes
        ]}
        aria-hidden="true"
      >
        <.carbon_icon :if={@carbon} class="size-9" />
        <.icon :if={!@carbon} name={@icon} class="size-6" />
      </span>
      <p class={["text-xs font-bold tracking-[0.18em] uppercase", @label_classes]}>
        {@label}
      </p>
    </div>
    """
  end

  @doc "Line-art CO₂ cloud icon used by the carbon & climate section."
  attr :class, :any, default: "size-5"

  def carbon_icon(assigns) do
    ~H"""
    <svg
      viewBox="0 0 512 512"
      class={@class}
      fill="none"
      stroke="currentColor"
      stroke-width="18"
      stroke-linecap="round"
      stroke-linejoin="round"
      aria-hidden="true"
    >
      <path d="M96 356c-36 0-60-28-60-64 0-42 32-74 74-80 14-58 64-100 126-100 64 0 116 44 126 104 46 6 80 42 80 86 0 32-24 54-54 54z" />
      <text
        x="248"
        y="302"
        fill="currentColor"
        stroke="none"
        text-anchor="middle"
        font-family="Lufga, sans-serif"
        font-size="132"
        font-weight="800"
        letter-spacing="-2"
      >
        CO<tspan baseline-shift="sub" font-size="82">2</tspan>
      </text>
      <g stroke-width="16">
        <path d="M150 356v76" />
        <path d="M120 404l30 30 30-30" />
        <path d="M256 356v96" />
        <path d="M222 420l34 34 34-34" />
        <path d="M362 356v76" />
        <path d="M332 404l30 30 30-30" />
      </g>
      <circle cx="372" cy="76" r="20" />
      <circle cx="470" cy="58" r="20" />
      <circle cx="436" cy="154" r="20" />
    </svg>
    """
  end

  @doc "Social link icon for a team member's contact card."
  attr :network, :atom, required: true, values: [:linkedin, :x, :instagram]
  attr :href, :string, required: true
  attr :label, :string, required: true

  def team_social(assigns) do
    ~H"""
    <a
      href={@href}
      target="_blank"
      rel="noopener noreferrer"
      aria-label={@label}
      class="grid size-9 place-items-center rounded-full bg-white/10 text-white ring-1 ring-white/20 transition hover:bg-white hover:text-callout-navy active:scale-95"
    >
      <svg viewBox="0 0 24 24" class="size-4" fill="currentColor" aria-hidden="true">
        <path
          :if={@network == :linkedin}
          d="M4.98 3.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5zM3 9h4v12H3zM9.5 9h3.8v1.6h.1c.5-1 1.8-2 3.7-2 4 0 4.9 2.6 4.9 5.9V21h-4v-5.7c0-1.4 0-3.1-1.9-3.1s-2.2 1.4-2.2 2.9V21h-4z"
        />
        <path
          :if={@network == :x}
          d="M18.9 2H22l-6.8 7.8L23 22h-6.3l-4.9-6.4L6.2 22H3l7.3-8.4L1 2h6.5l4.4 5.8L18.9 2zm-1.1 18h1.7L6.3 3.9H4.5z"
        />
        <g :if={@network == :instagram} fill="none" stroke="currentColor" stroke-width="1.8">
          <rect x="3" y="3" width="18" height="18" rx="5" />
          <circle cx="12" cy="12" r="4" />
          <circle cx="17.5" cy="6.5" r="1" fill="currentColor" stroke="none" />
        </g>
      </svg>
    </a>
    """
  end
end
