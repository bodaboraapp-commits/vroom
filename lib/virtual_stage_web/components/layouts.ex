defmodule VirtualStageWeb.Layouts do
  @moduledoc """
  Layouts for Virtual Stage.

  The app is rendered as a mobile-first device frame. `app/1` only owns the
  full-screen canvas + toast rail so each LiveView can compose its own screen
  chrome (cyan split header, white sheet, thumb-zone tab bar).
  """
  use VirtualStageWeb, :html

  alias Phoenix.LiveView.JS

  embed_templates "layouts/*"

  @doc """
  Renders the app canvas around a screen.
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :class, :any, default: nil

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <div class={["app-backdrop relative min-h-[100dvh] w-full overflow-x-hidden", @class]}>
      <div class="relative z-10 min-h-[100dvh]">{render_slot(@inner_block)}</div>
      <.flash_group flash={@flash} />

      <div
        id="vs-pwa-install"
        phx-hook="PwaInstall"
        hidden
        class="fixed right-4 bottom-[max(env(safe-area-inset-bottom),16px)] z-40 translate-y-4 opacity-0 transition-all duration-300"
      >
        <button
          data-install
          type="button"
          class="flex min-h-12 items-center gap-2 rounded-full bg-callout-navy px-4 text-sm font-semibold text-white shadow-float ring-1 ring-white/10 transition active:scale-95"
        >
          <.icon name="hero-arrow-up-tray" class="size-4 text-brand-cyan" /> Install app
        </button>
      </div>
    </div>
    """
  end

  @doc """
  Compact light/dark affordance kept for the stock scaffold pages.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="inline-flex items-center gap-1 rounded-full bg-slate-100 p-1">
      <button
        type="button"
        class="grid size-8 place-items-center rounded-full text-brand-slate hover:bg-white"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun" class="size-4" />
      </button>
      <button
        type="button"
        class="grid size-8 place-items-center rounded-full text-brand-slate hover:bg-white"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon" class="size-4" />
      </button>
    </div>
    """
  end

  @doc """
  Renders auto-dismissing toast notifications in the top safe area.
  """
  attr :flash, :map, required: true
  attr :id, :string, default: "flash-group"

  def flash_group(assigns) do
    ~H"""
    <div
      id={@id}
      aria-live="polite"
      class="pointer-events-none fixed inset-x-0 top-3 z-50 flex flex-col items-center gap-2 px-4"
    >
      <%= for {kind, message} <- @flash do %>
        <div
          id={"flash-#{kind}-#{:erlang.phash2(message)}"}
          role="status"
          class={[
            "animate-toast pointer-events-auto flex w-full max-w-[390px] items-start gap-3 rounded-2xl px-4 py-3 text-sm shadow-float",
            kind == :error && "bg-rose-600 text-white",
            kind == :info && "bg-callout-navy text-white"
          ]}
        >
          <.icon
            name={if kind == :error, do: "hero-exclamation-circle", else: "hero-check-badge"}
            class={[
              "mt-0.5 size-5 shrink-0",
              if(kind == :error, do: "text-rose-100", else: "text-brand-cyan")
            ]}
          />
          <p class="flex-1 leading-snug font-medium">{message}</p>
          <button
            type="button"
            aria-label="Dismiss"
            class="rounded-full p-1 text-white/70 transition hover:text-white"
            phx-click={JS.hide(to: "#flash-#{kind}-#{:erlang.phash2(message)}")}
          >
            <.icon name="hero-x-mark" class="size-4" />
          </button>
        </div>
      <% end %>
    </div>
    """
  end
end
