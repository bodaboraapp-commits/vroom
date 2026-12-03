defmodule VirtualStageWeb.AdminComponents do
  @moduledoc """
  Shared chrome for the platform-admin area: section links and the view switcher.
  """

  use VirtualStageWeb, :html

  attr :active, :atom, required: true

  def admin_links(assigns) do
    ~H"""
    <nav class="mt-4 flex flex-wrap gap-1.5" aria-label="Admin sections">
      <.admin_link
        href="/admin/analytics"
        icon="hero-chart-bar"
        label="Analytics"
        active={@active == :analytics}
      />
      <.admin_link
        href="/admin"
        icon="hero-banknotes"
        label="Fees &amp; settings"
        active={@active == :settings}
      />
      <.admin_link
        href="/admin/insights"
        icon="hero-sparkles"
        label="AI insights"
        active={@active == :insights}
      />
    </nav>
    """
  end

  attr :href, :string, required: true
  attr :icon, :string, required: true
  attr :label, :string, required: true
  attr :active, :boolean, default: false

  defp admin_link(assigns) do
    ~H"""
    <a
      href={@href}
      class={[
        "inline-flex min-h-8 items-center gap-1 rounded-full px-3 text-[11px] font-semibold transition",
        @active && "bg-brand-cyan text-callout-navy",
        !@active && "bg-white/10 text-white/70 hover:bg-white/15 hover:text-white"
      ]}
    >
      <.icon name={@icon} class="size-3.5" /> {@label}
    </a>
    """
  end

  @doc """
  Keeps the rider/driver switch available inside the admin shell. The admin
  section remains in the sidebar, so switching back to the console is one tap.
  """
  def switch_view(assigns) do
    ~H"""
    <div class="mt-3 grid grid-cols-2 gap-1.5">
      <a
        href="/auth/role?role=traveler"
        class="flex min-h-9 items-center justify-center gap-1.5 rounded-xl bg-white/5 text-[11px] font-semibold text-white/70 ring-1 ring-white/10 transition hover:bg-white/10 hover:text-white"
      >
        <span class="grid size-5 place-items-center rounded-full bg-brand-cyan/15 text-brand-cyan">
          <.icon name="hero-user-group" class="size-3" />
        </span>
        Rider view
      </a>
      <a
        href="/auth/role?role=driver"
        class="flex min-h-9 items-center justify-center gap-1.5 rounded-xl bg-white/5 text-[11px] font-semibold text-white/70 ring-1 ring-white/10 transition hover:bg-white/10 hover:text-white"
      >
        <span class="grid size-5 place-items-center rounded-full bg-brand-cyan/15 text-brand-cyan">
          <.icon name="hero-truck" class="size-3" />
        </span>
        Driver view
      </a>
    </div>
    <p class="mt-1.5 text-center text-[10px] text-white/35">
      Switch view anytime · the admin section stays available
    </p>
    """
  end
end
