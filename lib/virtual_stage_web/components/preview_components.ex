defmodule VirtualStageWeb.PreviewComponents do
  @moduledoc """
  Presentational building blocks for the early-iteration preview.

  Everything here is deliberately dependency-free (no daisyUI, no icon font):
  the palette and component shapes follow the PROJECT_SPEC-v2 UI guardrails so
  this markup can be lifted into the production LiveViews later.
  """
  use VirtualStageWeb, :html

  alias Phoenix.LiveView.JS

  @tones %{
    cyan: "from-[#38BDF8] to-[#075985]",
    violet: "from-violet-400 to-indigo-500",
    amber: "from-amber-300 to-orange-400",
    rose: "from-rose-300 to-pink-400",
    slate: "from-slate-400 to-slate-600",
    green: "from-emerald-300 to-teal-500"
  }

  @sizes %{
    "sm" => "size-9 text-xs",
    "md" => "size-11 text-sm",
    "lg" => "size-14 text-base",
    "xl" => "size-16 text-lg"
  }

  @doc "Vroom brand mark."
  attr :class, :any, default: "size-10"

  def brand_mark(assigns) do
    ~H"""
    <svg viewBox="0 0 48 48" fill="none" aria-hidden="true" class={@class}>
      <rect width="48" height="48" rx="14" class="fill-brand-cyan" />
      <path
        d="M13 34c0-6.4 5.2-8 10.4-9.8 4.2-1.4 7.1-3.1 7.1-7"
        stroke="white"
        stroke-width="2.2"
        stroke-linecap="round"
        stroke-dasharray="1 4.6"
        opacity="0.9"
      /> <circle cx="13" cy="34" r="3.1" fill="white" />
      <circle cx="13" cy="34" r="1.4" class="fill-brand-cyan" />
      <path
        d="M31.6 8c3.4 0 6.1 2.7 6.1 6.1 0 4.4-6.1 9.9-6.1 9.9s-6.1-5.5-6.1-9.9c0-3.4 2.7-6.1 6.1-6.1Z"
        fill="white"
      /> <circle cx="31.6" cy="14" r="2.3" class="fill-brand-slate" />
    </svg>
    """
  end

  @doc "Initials avatar with a deterministic gradient tone."
  attr :initials, :string, required: true
  attr :tone, :atom, default: :cyan, values: Map.keys(@tones)
  attr :size, :string, default: "md", values: Map.keys(@sizes)
  attr :ring, :boolean, default: false
  attr :class, :any, default: nil

  def avatar(assigns) do
    assigns =
      assigns
      |> assign(:tone_class, Map.fetch!(@tones, assigns.tone))
      |> assign(:size_class, Map.fetch!(@sizes, assigns.size))

    ~H"""
    <div class={[
      "relative grid shrink-0 place-items-center rounded-full bg-gradient-to-br font-display font-bold text-white shadow-sm",
      @tone_class,
      @size_class,
      @ring && "ring-2 ring-white",
      @class
    ]}>
      <span class="tracking-tight">{@initials}</span>
    </div>
    """
  end

  @doc "Rating line with verified-driver star."
  attr :rating, :float, required: true
  attr :rides, :integer, default: nil
  attr :light, :boolean, default: false
  attr :class, :any, default: nil

  def rating(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1 text-xs font-semibold",
      @light && "text-white",
      @class
    ]}>
      <.icon
        name="hero-star"
        class={["size-3.5 fill-amber-400 text-amber-400", @light && "text-white"]}
      /> <span class="tabular-nums">{format_rating(@rating)}</span>
      <span :if={@rides} class={["font-normal", if(@light, do: "text-white/70", else: "text-muted")]}>
        · {@rides} rides
      </span>
    </span>
    """
  end

  @doc "Interactive five-star rating control."
  attr :rating, :integer, default: 0
  attr :interactive, :boolean, default: true
  attr :id, :string, default: "star-rating"
  attr :class, :any, default: nil

  def star_rating(assigns) do
    ~H"""
    <div
      id={@id}
      class={["flex items-center justify-center gap-1.5", @class]}
      role="group"
      aria-label="Star rating"
    >
      <button
        :for={star <- 1..5}
        type="button"
        phx-click={@interactive && "rate_star"}
        phx-value-rating={star}
        aria-label={"Rate #{star} out of 5 stars"}
        aria-pressed={@rating >= star}
        class={[
          "flex size-11 items-center justify-center rounded-full bg-white ring-1 transition",
          @interactive &&
            "hover:-translate-y-0.5 hover:ring-amber-300 active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-brand-cyan",
          if(@rating >= star, do: "ring-amber-200", else: "ring-slate-200")
        ]}
      >
        <.icon
          name="hero-star"
          class={[
            "size-6 transition",
            if(@rating >= star,
              do: "fill-amber-400 text-amber-400",
              else: "fill-slate-200 text-slate-300"
            )
          ]}
        />
      </button>
    </div>
    """
  end

  @doc "Animated M-Pesa STK progress card shared by rider and driver payments."
  attr :step, :integer, required: true
  attr :phone, :string, required: true
  attr :amount, :any, required: true
  attr :fee_label, :string, default: "payment"
  attr :check_message, :string, default: nil
  attr :check_event, :string, default: "check_mpesa"
  attr :resend_event, :string, default: "resend_stk"
  attr :phone_change_event, :string, default: "pending_phone"
  attr :form_id, :string, default: "stk-resend-form"
  attr :input_id, :string, default: "stk-phone"

  attr :phone_help, :string,
    default: "Defaults to the traveler's number - edit it if someone else is paying."

  def mpesa_progress(assigns) do
    ~H"""
    <div
      class="overflow-hidden rounded-3xl bg-brand-cyan-soft ring-1 ring-brand-cyan/30"
      role="status"
      aria-live="polite"
    >
      <div class="p-5">
        <div class="relative mx-auto grid size-20 place-items-center">
          <span class="absolute size-20 animate-ping rounded-full bg-brand-cyan/25"></span>
          <span class="relative grid size-14 place-items-center rounded-full bg-brand-cyan text-white">
            <.icon name="hero-device-phone-mobile" class="size-7" />
          </span>
        </div>

        <p class="mt-3 text-center font-display text-xl font-extrabold text-slate-900">
          Complete your M-Pesa payment
        </p>

        <p class="mt-1 text-center text-sm leading-relaxed text-brand-slate">
          Safaricom sent an STK push to <span class="font-bold text-slate-900">{@phone}</span>.
          Enter your M-Pesa PIN to confirm the
          <span class="font-bold text-slate-900">{VirtualStageWeb.ViewModels.money(@amount)}</span> {@fee_label}.
        </p>

        <ol id="mpesa-progress" class="mt-4 space-y-2 text-left" aria-live="polite">
          <%= for {step, title, hint} <- [
            {1, "Processing", "Checkout created"},
            {2, "STK Push Sent To Your Phone", @phone},
            {3, "Enter Your MPESA PIN", "Check your phone now"},
            {4, "Waiting Payment Confirmation", "Safaricom is confirming your payment"}
          ] do %>
            <% state = mpesa_step_state(step, @step) %>
            <li class={[
              "flex items-start gap-3 rounded-2xl px-3 py-2.5 ring-1 transition-all duration-500",
              state == :done && "bg-white/70 ring-brand-cyan/20",
              state == :active && "bg-white ring-brand-cyan/40",
              state == :pending && "bg-white/50 ring-slate-200"
            ]}>
              <span class={[
                "grid size-6 shrink-0 place-items-center rounded-full transition-colors duration-500",
                state in [:done, :active] && "bg-brand-cyan text-white",
                state == :pending && "bg-slate-200 text-slate-500"
              ]}>
                <%= case state do %>
                  <% :done -> %>
                    <.icon name="hero-check" class="size-3.5" />
                  <% :active -> %>
                    <span class="size-2.5 animate-pulse rounded-full bg-white"></span>
                  <% :pending -> %>
                    <span class="size-2 rounded-full bg-slate-300"></span>
                <% end %>
              </span>

              <span class="min-w-0">
                <span class={[
                  "block text-xs font-bold transition-colors duration-500",
                  state == :pending && "text-slate-500",
                  state != :pending && "text-slate-900"
                ]}>
                  {title}
                </span>
                <span class="block truncate text-[10px] text-slate-500">{hint}</span>
              </span>
            </li>
          <% end %>

          <li class={[
            "flex items-start gap-3 rounded-2xl px-3 py-2.5 ring-1",
            @check_message && "bg-rose-50 ring-rose-200",
            !@check_message && "bg-white/50 ring-slate-200"
          ]}>
            <span class={[
              "mt-0.5 grid size-6 shrink-0 place-items-center rounded-full",
              @check_message && "bg-rose-600 text-white",
              !@check_message && "bg-slate-300 text-white"
            ]}>
              <.icon
                name={if @check_message, do: "hero-x-mark", else: "hero-clock"}
                class="size-3.5"
              />
            </span>

            <span class="min-w-0">
              <span class={[
                "block text-xs font-bold",
                @check_message && "text-rose-700",
                !@check_message && "text-slate-500"
              ]}>
                {if @check_message, do: "Payment not completed", else: "Payment Completed"}
              </span>

              <span :if={@check_message} class="mt-0.5 block text-[10px] text-rose-600">
                {@check_message}
              </span>

              <span :if={!@check_message} class="mt-0.5 block text-[10px] text-slate-500">
                We'll update this page automatically
              </span>

              <button
                :if={@check_message}
                type="button"
                phx-click={@check_event}
                class="mt-1.5 rounded-full bg-rose-600 px-3 py-1 text-[10px] font-bold text-white"
              >
                Try again
              </button>
            </span>
          </li>
        </ol>

        <form
          id={@form_id}
          phx-submit={@resend_event}
          phx-change={@phone_change_event}
          class="mt-3 space-y-2"
        >
          <label for={@input_id} class="block text-[11px] font-semibold text-brand-slate">
            M-Pesa number for this STK push
          </label>

          <p class="text-[10px] text-muted">{@phone_help}</p>

          <input
            id={@input_id}
            type="tel"
            name="phone"
            value={@phone}
            autocomplete="tel"
            inputmode="tel"
            class="min-h-11 w-full rounded-xl border border-slate-200 bg-white px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
          />
          <button
            type="submit"
            phx-disable-with="Sending STK…"
            class="min-h-11 w-full rounded-full bg-brand-cyan py-2.5 text-xs font-bold text-white"
          >
            Resend STK to this number
          </button>
        </form>

        <p class="mt-1.5 text-center text-[10px] text-muted">
          This page updates when Safaricom confirms the STK push.
        </p>
      </div>
    </div>
    """
  end

  defp mpesa_step_state(step, current) when current > step, do: :done
  defp mpesa_step_state(step, current) when current == step, do: :active
  defp mpesa_step_state(_step, _current), do: :pending

  @doc "Small AI footnote used across cards."
  attr :text, :string, required: true
  attr :tone, :atom, default: :soft, values: [:soft, :glass]
  attr :class, :any, default: nil

  def ai_pill(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-start gap-1.5 rounded-2xl px-2.5 py-1.5 text-xs font-medium leading-snug",
      @tone == :soft && "bg-brand-cyan-soft text-brand-slate/85 ring-1 ring-brand-cyan/20",
      @tone == :glass && "bg-white/15 text-white ring-1 ring-white/20",
      @class
    ]}>
      <.icon name="hero-sparkles" class="mt-px size-3.5 shrink-0 text-brand-cyan-deep" />
      <span>{@text}</span>
    </span>
    """
  end

  @doc "iOS-style status bar shown on top of the cyan header."
  attr :class, :any, default: nil

  def status_bar(assigns) do
    ~H"""
    <div class={[
      "app-status-bar flex items-center justify-between px-6 pt-3 text-xs font-semibold text-white",
      @class
    ]}>
      <span class="tabular-nums tracking-wide">7:02</span>
      <div class="flex items-center gap-1.5">
        <.icon name="hero-signal" class="size-3.5" />
        <span class="text-xs font-bold tracking-wider opacity-90">5G</span>
        <span class="ml-1 flex h-3 w-6 items-center rounded-[3px] border border-white/70 p-[1.5px]">
          <span class="h-full w-4 rounded-[1.5px] bg-white"></span>
        </span>
      </div>
    </div>
    """
  end

  @doc "Cyan-zone header with optional back button and right-hand slot."
  attr :title, :string, default: nil
  attr :eyebrow, :string, default: nil
  attr :back, :string, default: nil
  attr :class, :any, default: nil
  slot :actions

  def screen_header(assigns) do
    ~H"""
    <div class={["flex items-center justify-between gap-3", @class]}>
      <button
        :if={@back}
        type="button"
        phx-click="goto"
        phx-value-screen={@back}
        aria-label="Go back"
        class="grid size-11 shrink-0 place-items-center rounded-full bg-white/15 text-white ring-1 ring-white/20 transition active:scale-95"
      >
        <.icon name="hero-arrow-left" class="size-5" />
      </button>

      <div class={["min-w-0", @back && "text-center", !@back && "flex-1"]}>
        <p :if={@eyebrow} class="text-xs font-semibold tracking-[0.22em] text-white/70 uppercase">
          {@eyebrow}
        </p>

        <h1 :if={@title} class="truncate font-display text-xl font-bold text-white">{@title}</h1>
      </div>

      <div class={["flex shrink-0 items-center gap-2", !@back && "ml-auto"]}>
        {render_slot(@actions)}
      </div>
    </div>
    """
  end

  @doc "Connected origin → destination timeline from the design guardrails."
  attr :origin, :string, required: true
  attr :destination, :string, required: true
  attr :meta, :string, default: nil
  attr :tone, :atom, default: :on_cyan, values: [:on_cyan, :on_white]
  attr :swap, :boolean, default: false
  attr :class, :any, default: nil

  def route_timeline(assigns) do
    ~H"""
    <div class={[
      "rounded-3xl px-4 py-3.5",
      @tone == :on_cyan && "bg-white/10 ring-1 ring-white/15 backdrop-blur-sm",
      @tone == :on_white && "bg-mist/70 ring-1 ring-slate-100",
      @class
    ]}>
      <div class={[
        "flex items-stretch gap-3",
        if(@tone == :on_cyan, do: "text-white", else: "text-brand-slate")
      ]}>
        <div class="flex flex-col items-center pt-1.5">
          <span class="size-3.5 rounded-full border-2 border-current opacity-90"></span>
          <span class="my-1 w-0 flex-1 border-l-2 border-dashed border-current opacity-35"></span>
          <span class="size-3.5 rounded-full bg-current"></span>
        </div>

        <div class="min-w-0 flex-1 space-y-3">
          <div>
            <p class="text-xs font-medium tracking-wide uppercase opacity-60">Pick up</p>

            <p class="truncate font-display text-lg font-semibold leading-tight">{@origin}</p>
          </div>

          <div>
            <p class="text-xs font-medium tracking-wide uppercase opacity-60">Drop off</p>

            <p class="truncate font-display text-lg font-semibold leading-tight">{@destination}</p>
          </div>
        </div>

        <button
          :if={@swap}
          type="button"
          phx-click="swap_route"
          aria-label="Swap pickup and drop off"
          class="grid size-11 shrink-0 self-center place-items-center rounded-full bg-white text-brand-slate shadow-md transition hover:rotate-180 active:scale-95"
        >
          <.icon name="hero-arrow-path" class="size-5" />
        </button>
      </div>

      <div
        :if={@meta}
        class={[
          "mt-3 flex items-center gap-2 border-t pt-2.5 text-xs",
          if(@tone == :on_cyan,
            do: "border-white/15 text-white/75",
            else: "border-slate-200/70 text-muted"
          )
        ]}
      >
        <.icon name="hero-clock" class="size-3.5" /> <span>{@meta}</span>
      </div>
    </div>
    """
  end

  @doc "Origin/destination timeline whose stage names are the dropdowns."
  attr :origin, :string, required: true
  attr :destination, :string, required: true
  attr :stages, :list, required: true
  attr :swap, :boolean, default: true
  attr :meta, :string, default: nil
  attr :class, :any, default: nil

  def route_select(assigns) do
    ~H"""
    <div class={[
      "rounded-3xl bg-white/10 px-4 py-3.5 text-white ring-1 ring-white/15 backdrop-blur-sm",
      @class
    ]}>
      <div class="flex items-stretch gap-3">
        <div class="flex flex-col items-center pt-1.5">
          <span class="size-3.5 rounded-full border-2 border-current opacity-90"></span>
          <span class="my-1 w-0 flex-1 border-l-2 border-dashed border-current opacity-35"></span>
          <span class="size-3.5 rounded-full bg-current"></span>
        </div>

        <div class="min-w-0 flex-1 space-y-2.5">
          <label class="block min-w-0 cursor-pointer">
            <span class="text-[10px] font-semibold tracking-[0.16em] text-white/60 uppercase">
              Pick up
            </span>

            <span class="relative mt-0.5 block min-w-0">
              <select
                name="origin"
                aria-label="Pick up stage"
                class="w-full appearance-none truncate border-0 bg-transparent p-0 pr-7 font-display text-lg font-semibold leading-tight text-white focus:ring-0 [&>option]:text-brand-slate"
              >
                <option :for={stage <- @stages} value={stage.name} selected={stage.name == @origin}>
                  {stage.name}
                </option>
              </select>

              <.icon
                name="hero-chevron-down"
                class="pointer-events-none absolute top-1/2 right-0 size-4 -translate-y-1/2 text-white/70"
              />
            </span>
          </label>

          <label class="block min-w-0 cursor-pointer">
            <span class="text-[10px] font-semibold tracking-[0.16em] text-white/60 uppercase">
              Drop off
            </span>

            <span class="relative mt-0.5 block min-w-0">
              <select
                name="destination"
                aria-label="Drop off stage"
                class="w-full appearance-none truncate border-0 bg-transparent p-0 pr-7 font-display text-lg font-semibold leading-tight text-white focus:ring-0 [&>option]:text-brand-slate"
              >
                <option
                  :for={stage <- @stages}
                  value={stage.name}
                  selected={stage.name == @destination}
                >
                  {stage.name}
                </option>
              </select>

              <.icon
                name="hero-chevron-down"
                class="pointer-events-none absolute top-1/2 right-0 size-4 -translate-y-1/2 text-white/70"
              />
            </span>
          </label>
        </div>

        <button
          :if={@swap}
          type="button"
          phx-click="swap_route"
          aria-label="Swap pickup and drop off"
          class="grid size-11 shrink-0 self-center place-items-center rounded-full bg-white text-brand-slate shadow-md transition hover:rotate-180 active:scale-95"
        >
          <.icon name="hero-arrow-path" class="size-5" />
        </button>
      </div>

      <div
        :if={@meta}
        class="mt-3 flex items-center gap-2 border-t border-white/15 pt-2.5 text-xs text-white/75"
      >
        <.icon name="hero-sparkles" class="size-3.5 shrink-0" /> <span>{@meta}</span>
      </div>
    </div>
    """
  end

  @doc "Today / Tomorrow / pick a date segmented control."
  attr :date, :atom, default: :today, values: [:today, :tomorrow, :pick]
  attr :class, :any, default: nil

  def date_tabs(assigns) do
    ~H"""
    <div class={["flex items-center gap-2", @class]}>
      <button
        :for={{value, label} <- [today: "Today", tomorrow: "Tomorrow", pick: "Pick date"]}
        type="button"
        phx-click="set_date"
        phx-value-date={value}
        class={[
          "inline-flex min-h-11 items-center gap-1.5 rounded-full px-4 text-xs font-semibold transition active:scale-95",
          @date == value && "bg-white text-brand-slate shadow-md",
          @date != value && "bg-white/15 text-white ring-1 ring-white/15 hover:bg-white/20"
        ]}
      >
        <.icon :if={value == :pick} name="hero-calendar-days" class="size-3.5" /> {label}
      </button>
    </div>
    """
  end

  @doc "1–4 passenger picker with 44px targets."
  attr :passengers, :integer, default: 1
  attr :class, :any, default: nil

  def passenger_picker(assigns) do
    ~H"""
    <div class={["flex items-center justify-between gap-3", @class]}>
      <div>
        <p class="text-sm font-semibold text-white">Seats</p>

        <p class="text-xs text-white/65">How many travelling?</p>
      </div>

      <div class="flex items-center gap-2">
        <button
          :for={n <- 1..4}
          type="button"
          phx-click="set_passengers"
          phx-value-count={n}
          aria-label={"#{n} seats"}
          class={[
            "grid size-11 place-items-center rounded-full font-display text-sm font-bold transition active:scale-95",
            @passengers == n && "bg-white text-brand-slate shadow-md",
            @passengers != n && "bg-white/15 text-white ring-1 ring-white/20 hover:bg-white/25"
          ]}
        >
          {n}
        </button>
      </div>
    </div>
    """
  end

  @doc "Circular AI match score."
  attr :percent, :integer, required: true
  attr :size, :string, default: "size-14"
  attr :class, :any, default: nil

  def match_ring(assigns) do
    assigns =
      assign(
        assigns,
        :style,
        "background: conic-gradient(#0284C7 #{assigns.percent}%, #E2E8F0 0)"
      )

    ~H"""
    <div
      class={["relative grid place-items-center rounded-full p-[3px]", @size, @class]}
      style={@style}
    >
      <div class="grid size-full place-items-center rounded-full bg-white">
        <span class="font-display text-xs font-bold tabular-nums text-brand-slate">{@percent}%</span>
      </div>
    </div>
    """
  end

  @doc "Vibe / preference chip."
  attr :label, :string, required: true
  attr :tone, :atom, default: :soft, values: [:soft, :glass]
  attr :class, :any, default: nil

  def vibe_chip(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center rounded-full px-2.5 py-1 text-xs font-medium leading-none",
      @tone == :soft && "bg-mist text-brand-slate/75 ring-1 ring-slate-200/80",
      @tone == :glass && "bg-white/15 text-white ring-1 ring-white/15",
      @class
    ]}>
      {@label}
    </span>
    """
  end

  @doc "Hollow pill used for status information."
  attr :label, :string, required: true
  attr :tone, :atom, default: :neutral, values: [:neutral, :cyan, :success, :warning, :dark]
  attr :dot, :boolean, default: false
  attr :class, :any, default: nil

  def status_pill(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1.5 rounded-full px-2.5 py-1.5 text-xs font-semibold leading-none",
      @tone == :neutral && "bg-mist text-brand-slate/80",
      @tone == :cyan && "bg-brand-cyan-soft text-brand-cyan-deep ring-1 ring-brand-cyan/25",
      @tone == :success && "bg-emerald-50 text-emerald-700 ring-1 ring-emerald-200",
      @tone == :warning && "bg-amber-50 text-amber-700 ring-1 ring-amber-200",
      @tone == :dark && "bg-callout-navy text-white",
      @class
    ]}>
      <span
        :if={@dot}
        class={["size-1.5 rounded-full bg-current", @tone == :warning && "animate-pulse"]}
      ></span> {@label}
    </span>
    """
  end

  defp short_stage(name) when is_binary(name) do
    name |> String.replace(~r/\s+Stage\z/i, "") |> String.trim()
  end

  defp short_stage(name), do: name

  @doc "One verified-driver swipe card. Stacked cards form a layered page deck."
  attr :trip, :map, required: true
  attr :position, :atom, default: :top, values: [:top, :next]
  attr :depth, :integer, default: 0
  attr :index, :integer, default: 0
  attr :total, :integer, default: 1
  attr :class, :any, default: nil

  def trip_card(assigns) do
    # Preview passes position: :next without depth, so normalise it to the first
    # page underneath the active card.
    depth = if assigns.depth == 0 and assigns.position == :next, do: 1, else: assigns.depth

    assigns =
      assigns
      |> assign(:depth, depth)
      |> assign(:co2_saved_kg, Map.get(assigns.trip, :co2_saved_kg) || Decimal.new("0.00"))
      |> assign(:shared_rides, Map.get(assigns.trip, :shared_rides, 0))

    ~H"""
    <article
      id={if @depth == 0, do: "trip-card-#{@trip.id}", else: "trip-card-#{@trip.id}-#{@depth}"}
      phx-hook={@depth == 0 && "SwipeCard"}
      tabindex={@depth == 0 && "0"}
      aria-label={@depth == 0 && "Swipe right to match, left to pass"}
      class={[
        "swipe-card cursor-grab touch-pan-y select-none rounded-[28px] bg-white p-5 ring-1 ring-slate-100 transition-all duration-300 ease-out active:cursor-grabbing",
        @depth == 0 &&
          "relative z-30 shadow-float outline-none will-change-transform focus-visible:ring-2 focus-visible:ring-brand-cyan",
        @depth == 1 &&
          "pointer-events-none absolute -inset-x-1 -top-1 z-20 rotate-[1deg] opacity-90 shadow-card ring-slate-200/80",
        @depth == 2 &&
          "pointer-events-none absolute -inset-x-2 -top-2 z-10 -rotate-[1.4deg] opacity-70 shadow-card ring-slate-200/80",
        @depth == 3 &&
          "pointer-events-none absolute -inset-x-3 -top-3 z-0 rotate-[1.8deg] opacity-50 shadow-card ring-slate-200/80",
        @class
      ]}
    >
      <div
        :if={@depth == 0}
        data-swipe-badge="right"
        class="pointer-events-none absolute top-9 right-6 z-40 rotate-[14deg] rounded-xl border-[3px] border-emerald-400 bg-emerald-50/80 px-4 py-1.5 font-display text-2xl font-extrabold tracking-wider text-emerald-500 uppercase opacity-0 shadow-lg"
      >
        Match
      </div>

      <div
        :if={@depth == 0}
        data-swipe-badge="left"
        class="pointer-events-none absolute top-9 left-6 z-40 -rotate-[14deg] rounded-xl border-[3px] border-rose-400 bg-rose-50/80 px-4 py-1.5 font-display text-2xl font-extrabold tracking-wider text-rose-500 uppercase opacity-0 shadow-lg"
      >
        Pass
      </div>

      <header class="flex items-start justify-between gap-3">
        <div class="flex items-center gap-3">
          <.avatar initials={@trip.driver.initials} tone={@trip.driver.tone} size="lg" />
          <div class="min-w-0">
            <div class="flex items-center gap-1.5">
              <h3 class="truncate font-display text-base font-bold text-brand-slate">
                {@trip.driver.name}
              </h3>

              <span :if={@trip.driver.verified} class="text-brand-cyan-deep" title="Verified driver">
                <.icon name="hero-check-badge" class="size-4" />
              </span>
            </div>
            <.rating rating={@trip.driver.rating} rides={@trip.driver.rides} />
          </div>
        </div>

        <div class="flex flex-col items-end gap-1.5">
          <.match_ring percent={@trip.match} size="size-12" />
        </div>
      </header>
      <.ai_pill text={@trip.ai_summary} class="mt-4" />
      <div class="mt-4 rounded-2xl bg-mist/70 px-4 py-3 ring-1 ring-slate-100">
        <div class="flex min-w-0 items-center gap-1.5">
          <p class="shrink-0 font-display text-sm font-bold text-brand-slate">
            {short_stage(@trip.origin)}
          </p>
          <span class="text-muted">·</span>
          <p class="min-w-0 truncate font-display text-sm font-bold text-brand-slate">
            {short_stage(@trip.destination)}
          </p>

          <span class="shrink-0 rounded-full bg-brand-cyan-soft px-2 py-0.5 text-[10px] font-bold text-brand-cyan-deep">
            {@trip.seats_left} seat{if @trip.seats_left == 1, do: "", else: "s"} open
          </span>

          <div class="ml-auto shrink-0 text-right leading-tight">
            <p class="font-display text-sm font-bold tabular-nums text-brand-slate">
              KES {@trip.price}
            </p>

            <p class="text-[10px] text-muted">per seat</p>
          </div>
        </div>

        <div class="mt-2 flex items-center gap-1.5 border-t border-slate-200/70 pt-2 text-xs text-muted">
          <.icon name="hero-clock" class="size-3.5 shrink-0" />
          <span class="truncate">
            Departs {@trip.departure} · {@trip.duration} · via {@trip.via}
          </span>
        </div>
      </div>

      <div class="mt-4 grid grid-cols-2 gap-3">
        <div class="rounded-2xl bg-mist/70 px-3 py-2.5 ring-1 ring-slate-100">
          <p class="flex items-center gap-1 text-xs font-medium text-muted">
            <.icon name="hero-car" class="size-3.5" /> Vehicle
          </p>

          <p class="mt-0.5 truncate text-sm font-semibold text-brand-slate">
            {@trip.vehicle.make_model}
          </p>

          <p class="truncate text-xs text-muted">{@trip.vehicle.color} · {@trip.vehicle.plate}</p>
        </div>

        <div class="rounded-2xl bg-mist/70 px-3 py-2.5 ring-1 ring-slate-100">
          <p class="flex items-center gap-1 text-xs font-medium text-muted">
            <.icon name="hero-map-pin" class="size-3.5" /> Pickup
          </p>

          <p class="mt-0.5 truncate text-sm font-semibold text-brand-slate">{@trip.pickup}</p>

          <p class="truncate text-xs text-muted">{@trip.seats_left} seats left</p>
        </div>
      </div>

      <footer class="mt-4 flex flex-wrap items-center gap-1.5">
        <div
          class="inline-flex items-center gap-1.5 rounded-full bg-emerald-50 px-2.5 py-1 text-xs font-semibold text-emerald-700 ring-1 ring-emerald-200"
          title="CO₂ saved by this car on completed Vroom rides"
        >
          <span aria-hidden="true">🌱</span> <span>{Decimal.round(@co2_saved_kg, 1)} kg CO₂</span>
        </div>

        <span class="text-[10px] text-muted">
          from {@shared_rides} shared ride{if @shared_rides == 1, do: "", else: "s"}
        </span>

        <.vibe_chip
          :if={@trip.women_only}
          label="Women only"
          class="bg-violet-50 text-violet-700 ring-violet-200"
        /> <.vibe_chip :for={vibe <- @trip.vibes} label={vibe} />
      </footer>

      <div class="mt-4 flex items-center justify-between border-t border-slate-100 pt-3">
        <span class="flex items-center gap-1.5 text-xs text-muted">
          <.icon name="hero-user-group" class="size-3.5" /> {@trip.seats_left} seats open
        </span>

        <span class="text-xs font-semibold text-brand-slate">
          {@index + 1} of {@total}
        </span>
      </div>
    </article>
    """
  end

  @doc "Pass / match circular actions plus AI hint."
  attr :index, :integer, default: 0
  attr :total, :integer, default: 1
  attr :target, :string, default: nil

  def deck_actions(assigns) do
    ~H"""
    <div class="flex items-center justify-center gap-5">
      <button
        type="button"
        phx-click={
          if @target,
            do: JS.dispatch("vs:nudge", to: @target, detail: %{direction: "left"}),
            else: "pass"
        }
        aria-label="Pass this ride"
        class="grid size-14 place-items-center rounded-full bg-white text-brand-slate shadow-float ring-1 ring-slate-100 transition hover:bg-slate-50 active:scale-95"
      >
        <.icon name="hero-x-mark" class="size-6" />
      </button>

      <div class="text-center">
        <p class="text-xs font-semibold text-brand-slate/70 tabular-nums">{@index + 1} / {@total}</p>

        <p class="text-xs text-muted">Swipe or tap</p>
      </div>

      <button
        type="button"
        phx-click={
          if @target,
            do: JS.dispatch("vs:nudge", to: @target, detail: %{direction: "right"}),
            else: "match"
        }
        aria-label="Match with this driver"
        class="grid size-16 place-items-center rounded-full bg-brand-cyan text-white shadow-cyan transition hover:brightness-105 active:scale-95"
      >
        <.icon name="hero-check" class="size-7" />
      </button>
    </div>
    """
  end

  @doc """
  Right-hand-drive top-down seat map.

  Seats are `front_left`, `rear_left`, `rear_middle`, `rear_right`; the driver
  is anchored front-right.
  """
  attr :selected, :list, default: []
  attr :booked, :list, default: []
  attr :open, :list, default: nil
  attr :layout, :atom, default: :sedan, values: [:sedan, :hatch]
  attr :driver, :map, required: true
  attr :traveler, :map, required: true
  attr :event, :string, default: "select_seat"
  attr :class, :any, default: nil

  def seat_map(assigns) do
    layout = if assigns.layout == :hatch, do: :hatch, else: :sedan
    seats = layout_seats(layout)

    assigns =
      assigns
      |> assign(:layout, layout)
      |> assign(:seats, seats)
      |> assign(:offsets, seat_offsets(layout))
      |> assign(:open, assigns.open || seats)

    ~H"""
    <div class={["relative mx-auto w-[202px]", @class]}>
      <p class="mb-1 text-center text-xs font-semibold tracking-[0.2em] text-muted uppercase">
        Front
      </p>

      <div class="relative">
        <svg
          viewBox="0 0 220 330"
          class="w-full drop-shadow-[0_22px_26px_rgba(30,41,59,0.16)]"
          aria-hidden="true"
        >
          <defs>
            <linearGradient
              id="vs-car-body"
              x1="40"
              y1="0"
              x2="180"
              y2="330"
              gradientUnits="userSpaceOnUse"
            >
              <stop stop-color="#FFFFFF" /> <stop offset="0.55" stop-color="#F8FAFC" />
              <stop offset="1" stop-color="#EEF2F7" />
            </linearGradient>

            <linearGradient
              id="vs-car-glass"
              x1="60"
              y1="20"
              x2="160"
              y2="60"
              gradientUnits="userSpaceOnUse"
            >
              <stop stop-color="#DDF3FA" /> <stop offset="1" stop-color="#F0F9FC" />
            </linearGradient>

            <linearGradient
              id="vs-car-seat"
              x1="40"
              y1="100"
              x2="180"
              y2="270"
              gradientUnits="userSpaceOnUse"
            >
              <stop stop-color="#F1F5F9" /> <stop offset="1" stop-color="#E2E8F0" />
            </linearGradient>

            <linearGradient
              id="vs-car-headrest"
              x1="40"
              y1="80"
              x2="180"
              y2="200"
              gradientUnits="userSpaceOnUse"
            >
              <stop stop-color="#E2E8F0" /> <stop offset="1" stop-color="#CBD5E1" />
            </linearGradient>
          </defs>
          <ellipse cx="110" cy="320" rx="86" ry="9" fill="#0F172A" opacity="0.1" /> <%!-- wheels --%>
          <rect x="5" y="102" width="11" height="38" rx="5.5" fill="#1E293B" />
          <rect x="204" y="102" width="11" height="38" rx="5.5" fill="#1E293B" />
          <rect x="5" y="226" width="11" height="38" rx="5.5" fill="#1E293B" />
          <rect x="204" y="226" width="11" height="38" rx="5.5" fill="#1E293B" /> <%!-- body --%>
          <path
            d="M64 8C90 2 130 2 156 8C184 14 198 38 201 68L204 108C206 148 206 222 203 262C200 300 186 320 160 326C130 333 90 333 60 326C34 320 20 300 17 262C14 222 14 148 16 108L19 68C22 38 36 14 64 8Z"
            fill="url(#vs-car-body)"
            stroke="#B8C4D2"
            stroke-width="2.4"
          /> <%!-- mirrors --%> <rect x="8" y="66" width="14" height="9" rx="4.5" fill="#CBD5E1" />
          <rect x="198" y="66" width="14" height="9" rx="4.5" fill="#CBD5E1" />
          <%!-- headlights / taillights --%>
          <path
            d="M42 16C54 10 66 8 78 7"
            stroke="#FDE68A"
            stroke-width="3.4"
            stroke-linecap="round"
            opacity="0.8"
          />
          <path
            d="M142 7C154 8 166 10 178 16"
            stroke="#FDE68A"
            stroke-width="3.4"
            stroke-linecap="round"
            opacity="0.8"
          /> <rect x="33" y="310" width="30" height="6" rx="3" fill="#FCA5A5" opacity="0.9" />
          <rect x="157" y="310" width="30" height="6" rx="3" fill="#FCA5A5" opacity="0.9" />
          <rect x="96" y="309" width="28" height="10" rx="3" fill="#FFFFFF" stroke="#CBD5E1" />
          <%!-- windshield + rear window --%>
          <path
            d="M48 30C76 20 144 20 172 30L178 52C146 42 74 42 42 52Z"
            fill="url(#vs-car-glass)"
            stroke="#BFD9E4"
            stroke-width="1.4"
          />
          <path
            d="M46 276C74 286 146 286 174 276L178 260C146 270 74 270 42 260Z"
            fill="url(#vs-car-glass)"
            stroke="#BFD9E4"
            stroke-width="1.4"
          /> <%!-- cabin headliner --%>
          <rect x="30" y="54" width="160" height="236" rx="40" fill="#FFFFFF" opacity="0.56" />
          <%!-- dashboard + RHD steering wheel --%>
          <path
            d="M30 58C70 50 150 50 190 58L194 82C150 74 70 74 26 82Z"
            fill="#E9EFF5"
            stroke="#D8E1E9"
            stroke-width="1.2"
          />
          <g transform="translate(160 80)">
            <circle r="15" fill="#F8FAFC" stroke="#94A3B8" stroke-width="4" />
            <circle r="5" fill="#CBD5E1" />
            <line x1="-14" y1="0" x2="-5" y2="0" stroke="#94A3B8" stroke-width="3.2" />
            <line x1="14" y1="0" x2="5" y2="0" stroke="#94A3B8" stroke-width="3.2" />
            <line x1="0" y1="14" x2="0" y2="5" stroke="#94A3B8" stroke-width="3.2" />
          </g>
          <%!-- front bucket seats --%>
          <g>
            <rect x="45" y="86" width="30" height="15" rx="7" fill="url(#vs-car-headrest)" />
            <rect
              x="30"
              y="103"
              width="60"
              height="54"
              rx="16"
              fill="url(#vs-car-seat)"
              stroke="#CBD5E1"
              stroke-width="1.3"
            /> <rect x="30" y="105" width="9" height="48" rx="4.5" fill="#E2E8F0" />
            <rect x="81" y="105" width="9" height="48" rx="4.5" fill="#E2E8F0" />
            <path
              d="M44 118H76M44 126H76M44 134H76"
              stroke="#CBD5E1"
              stroke-width="1.3"
              stroke-linecap="round"
              stroke-dasharray="2 4"
            />
            <path
              d="M90 108L58 148"
              stroke="#94A3B8"
              stroke-width="3"
              stroke-linecap="round"
              opacity="0.35"
            />
          </g>

          <g>
            <rect x="145" y="86" width="30" height="15" rx="7" fill="url(#vs-car-headrest)" />
            <rect
              x="130"
              y="103"
              width="60"
              height="54"
              rx="16"
              fill="url(#vs-car-seat)"
              stroke="#CBD5E1"
              stroke-width="1.3"
            /> <rect x="130" y="105" width="9" height="48" rx="4.5" fill="#E2E8F0" />
            <rect x="181" y="105" width="9" height="48" rx="4.5" fill="#E2E8F0" />
            <path
              d="M144 118H176M144 126H176M144 134H176"
              stroke="#CBD5E1"
              stroke-width="1.3"
              stroke-linecap="round"
              stroke-dasharray="2 4"
            />
            <path
              d="M130 108L162 148"
              stroke="#94A3B8"
              stroke-width="3"
              stroke-linecap="round"
              opacity="0.35"
            />
          </g>
          <%!-- centre console --%>
          <rect
            x="99"
            y="100"
            width="22"
            height="86"
            rx="11"
            fill="#E9EFF5"
            stroke="#D8E1E9"
            stroke-width="1.2"
          /> <circle cx="110" cy="120" r="4" fill="#64748B" />
          <rect x="104" y="132" width="12" height="24" rx="6" fill="#CBD5E1" />
          <circle cx="105" cy="166" r="4" fill="#FFFFFF" stroke="#CBD5E1" />
          <circle cx="115" cy="166" r="4" fill="#FFFFFF" stroke="#CBD5E1" />
          <%!-- rear bench: 4-seat sedan --%>
          <%= if @layout == :sedan do %>
            <g>
              <rect x="39" y="185" width="28" height="14" rx="6" fill="url(#vs-car-headrest)" />
              <rect x="99" y="185" width="28" height="14" rx="6" fill="url(#vs-car-headrest)" />
              <rect x="159" y="185" width="28" height="14" rx="6" fill="url(#vs-car-headrest)" />
              <rect
                x="28"
                y="202"
                width="54"
                height="58"
                rx="14"
                fill="url(#vs-car-seat)"
                stroke="#CBD5E1"
                stroke-width="1.3"
              />
              <rect
                x="88"
                y="202"
                width="54"
                height="58"
                rx="14"
                fill="url(#vs-car-seat)"
                stroke="#CBD5E1"
                stroke-width="1.3"
              />
              <rect
                x="148"
                y="202"
                width="54"
                height="58"
                rx="14"
                fill="url(#vs-car-seat)"
                stroke="#CBD5E1"
                stroke-width="1.3"
              />
              <path
                d="M42 216H70M42 224H70M102 216H130M102 224H130M162 216H190M162 224H190"
                stroke="#CBD5E1"
                stroke-width="1.3"
                stroke-linecap="round"
                stroke-dasharray="2 4"
              />
              <path
                d="M30 206L56 250M90 206L116 250M150 206L176 250"
                stroke="#94A3B8"
                stroke-width="3"
                stroke-linecap="round"
                opacity="0.32"
              />
            </g>
          <% else %>
            <%!-- 3-seat hatchback: middle seat replaced by a fold-down armrest --%>
            <g>
              <rect x="47" y="185" width="28" height="14" rx="6" fill="url(#vs-car-headrest)" />
              <rect x="147" y="185" width="28" height="14" rx="6" fill="url(#vs-car-headrest)" />
              <rect
                x="34"
                y="202"
                width="66"
                height="58"
                rx="15"
                fill="url(#vs-car-seat)"
                stroke="#CBD5E1"
                stroke-width="1.3"
              />
              <rect
                x="120"
                y="202"
                width="66"
                height="58"
                rx="15"
                fill="url(#vs-car-seat)"
                stroke="#CBD5E1"
                stroke-width="1.3"
              />
              <path
                d="M48 216H84M48 224H84M128 216H164M128 224H164"
                stroke="#CBD5E1"
                stroke-width="1.3"
                stroke-linecap="round"
                stroke-dasharray="2 4"
              />
              <path
                d="M36 206L68 250M158 206L126 250"
                stroke="#94A3B8"
                stroke-width="3"
                stroke-linecap="round"
                opacity="0.32"
              />
              <rect
                x="98"
                y="202"
                width="24"
                height="52"
                rx="10"
                fill="#E2E8F0"
                stroke="#CBD5E1"
                stroke-width="1.2"
              /> <circle cx="110" cy="222" r="4" fill="#FFFFFF" stroke="#CBD5E1" />
              <circle cx="110" cy="236" r="4" fill="#FFFFFF" stroke="#CBD5E1" />
            </g>
          <% end %>
          <%!-- door panels + rear trunk mat --%>
          <path
            d="M22 130C20 170 20 230 22 262"
            stroke="#E9EFF5"
            stroke-width="5"
            stroke-linecap="round"
          />
          <path
            d="M198 130C200 170 200 230 198 262"
            stroke="#E9EFF5"
            stroke-width="5"
            stroke-linecap="round"
          /> <rect x="52" y="294" width="116" height="14" rx="7" fill="#F1F5F9" stroke="#E2E8F0" />
        </svg>
        <%!-- Driver sits front-right in a right-hand-drive car --%>
        <div class="absolute z-10 flex w-12 flex-col items-center" style="left: 124px; top: 92px;">
          <span class="mb-1 rounded-full bg-callout-navy px-1.5 py-0.5 text-xs font-semibold leading-none text-white shadow-sm">
            Driver
          </span>
          <.avatar initials={@driver.initials} tone={@driver.tone} size="md" ring />
        </div>

        <button
          :for={seat <- @seats}
          type="button"
          phx-click={@event}
          phx-value-seat={seat}
          disabled={seat in @booked}
          aria-label={seat_label(seat, seat_state(seat, @selected, @booked, @open))}
          class="seat-hotspot absolute grid size-12 place-items-center rounded-full"
          style={seat_style(@offsets, seat)}
        >
          <span
            :if={seat_state(seat, @selected, @booked, @open) == :open}
            class="grid size-12 place-items-center rounded-full bg-brand-cyan text-white shadow-[inset_0_2px_0_rgba(255,255,255,0.35),0_10px_18px_-12px_rgba(78,166,196,0.8)]"
          >
            <.icon name="hero-plus" class="size-5" />
          </span>

          <span
            :if={seat_state(seat, @selected, @booked, @open) == :selected}
            class="grid size-12 place-items-center rounded-full bg-brand-slate text-white ring-4 ring-brand-cyan"
          >
            <span class="font-display text-xs font-bold">{@traveler.initials}</span>
          </span>

          <span
            :if={seat_state(seat, @selected, @booked, @open) == :booked}
            class="grid size-12 place-items-center rounded-full bg-violet-400 text-white ring-2 ring-white"
          >
            <span class="font-display text-xs font-bold">{passenger_initials(seat, @booked)}</span>
          </span>

          <span
            :if={seat_state(seat, @selected, @booked, @open) == :closed}
            class="grid size-12 place-items-center rounded-full border-2 border-dashed border-slate-300 bg-white/80 text-slate-300"
          >
            <.icon name="hero-minus" class="size-4" />
          </span>
        </button>
      </div>

      <p class="mt-1 text-center text-xs font-medium text-muted/90">
        {seat_layout_label(@layout)}
      </p>
    </div>
    """
  end

  defp layout_seats(:hatch), do: ~w(front_left rear_left rear_right)

  defp layout_seats(:sedan), do: ~w(front_left rear_left rear_middle rear_right)

  defp seat_offsets(:hatch) do
    %{
      "front_left" => {31, 90},
      "rear_left" => {37, 189},
      "rear_right" => {117, 189}
    }
  end

  defp seat_offsets(:sedan) do
    %{
      "front_left" => {31, 90},
      "rear_left" => {26, 189},
      "rear_middle" => {77, 189},
      "rear_right" => {128, 189}
    }
  end

  defp seat_style(offsets, seat) do
    {left, top} = Map.fetch!(offsets, seat)
    "left: #{left}px; top: #{top}px"
  end

  defp seat_state(seat, selected, booked, open) do
    cond do
      seat in booked -> :booked
      seat in selected -> :selected
      seat in open -> :open
      true -> :closed
    end
  end

  defp passenger_initials(seat, booked) do
    index = Enum.find_index(booked, &(&1 == seat)) || 0
    Enum.at(["JK", "NM", "AW"], rem(index, 3))
  end

  defp seat_label(seat, state) do
    name = seat |> String.replace("_", " ") |> String.capitalize()
    "#{name} seat — #{state}"
  end

  def seat_layout_label(:hatch), do: "3-seat hatchback"
  def seat_layout_label(_layout), do: "4-seat sedan"

  def seat_layout_seats(:hatch), do: layout_seats(:hatch)
  def seat_layout_seats(_layout), do: layout_seats(:sedan)

  @doc "4-digit handshake PIN boxes."
  attr :pin, :string, required: true
  attr :class, :any, default: nil

  def pin_boxes(assigns) do
    ~H"""
    <div class={["flex items-center justify-center gap-3", @class]}>
      <div
        :for={digit <- String.graphemes(@pin)}
        class="grid h-16 w-14 place-items-center rounded-2xl border-2 border-brand-cyan bg-mist font-display text-3xl font-bold tabular-nums text-brand-slate shadow-[inset_0_2px_0_rgba(255,255,255,0.9)]"
      >
        {digit}
      </div>
    </div>
    """
  end

  @doc "Lipa na Pochi payment card that unlocks after PIN verification."
  attr :phone, :string, required: true
  attr :amount, :integer, required: true
  attr :driver_name, :string, default: "your driver"
  attr :tracking, :string, default: nil
  attr :id, :string, default: "pochi-number"
  attr :class, :any, default: nil

  def pochi_card(assigns) do
    ~H"""
    <div class={[
      "relative overflow-hidden rounded-[28px] bg-callout-navy p-5 text-white shadow-float",
      @class
    ]}>
      <div class="pointer-events-none absolute -top-16 -right-10 size-40 rounded-full bg-brand-cyan/25 blur-2xl">
      </div>

      <div class="pointer-events-none absolute -bottom-20 -left-10 size-44 rounded-full bg-brand-cyan/10 blur-2xl">
      </div>

      <div class="relative flex items-start justify-between">
        <div>
          <p class="flex items-center gap-1.5 text-xs font-semibold tracking-[0.18em] text-brand-cyan uppercase">
            <.icon name="hero-banknotes" class="size-4" /> Lipa na Pochi
          </p>

          <p class="mt-1 text-xs text-white/60">Fuel share · paid directly to {@driver_name}</p>
        </div>

        <span class="rounded-full bg-white/10 px-2.5 py-1 text-xs font-semibold text-brand-cyan ring-1 ring-white/15">
          Unlocked
        </span>
      </div>

      <div class="relative mt-4">
        <p class="text-xs text-white/60">Total fuel share</p>

        <p class="font-display text-4xl font-bold tracking-tight tabular-nums">
          KES {format_money(@amount)}
        </p>
      </div>

      <div class="relative mt-4 flex items-center justify-between gap-2 rounded-2xl bg-white/8 p-2 pl-3.5 ring-1 ring-white/10">
        <div class="min-w-0">
          <p class="text-xs text-white/55">Pochi number</p>

          <p
            id={"#{@id}-value"}
            class="truncate font-display text-base font-semibold tracking-wide tabular-nums"
          >
            {@phone}
          </p>
        </div>

        <button
          id={"#{@id}-copy"}
          type="button"
          phx-hook="PochiCopy"
          data-copy={@phone}
          class="flex min-h-11 shrink-0 items-center gap-1.5 rounded-xl bg-brand-cyan px-3 text-xs font-bold text-callout-navy transition active:scale-95"
        >
          <.icon name="hero-copy" class="size-4" /> Copy
        </button>
      </div>

      <div class="relative mt-4 flex flex-wrap items-center gap-2">
        <a
          href="tel:*334%23"
          class="inline-flex min-h-10 items-center gap-1.5 rounded-full bg-white/10 px-3 text-xs font-semibold text-white ring-1 ring-white/15 transition hover:bg-white/15"
        >
          <.icon name="hero-phone" class="size-3.5" /> Dial *334#
        </a>

        <span
          :if={@tracking}
          class="inline-flex min-h-10 items-center gap-1.5 rounded-full bg-white/10 px-3 text-xs font-semibold text-white ring-1 ring-white/15"
        >
          <.icon name="hero-map-pin" class="size-3.5" /> Live track on
        </span>
      </div>

      <p class="relative mt-3 text-xs leading-snug text-white/50">
        Vroom never holds fuel money — this goes straight to the driver.
      </p>
    </div>
    """
  end

  @doc "Countdown ring for the 15-minute driver response window."
  attr :seconds, :integer, required: true
  attr :total, :integer, default: 900
  attr :class, :any, default: nil

  def countdown(assigns) do
    percent = max(min(round(assigns.seconds / assigns.total * 100), 100), 0)

    assigns =
      assigns
      |> assign(:percent, percent)
      |> assign(:style, "background: conic-gradient(#0284C7 #{percent}%, #E2E8F0 0)")
      |> assign(:label, format_clock(assigns.seconds))

    ~H"""
    <div
      class={["relative grid size-[72px] place-items-center rounded-full p-[3px]", @class]}
      style={@style}
    >
      <div class="grid size-full place-items-center rounded-full bg-white">
        <div class="text-center">
          <span class="block font-display text-sm font-bold tabular-nums text-brand-slate">{@label}</span>
          <span class="block text-xs font-medium text-muted">left</span>
        </div>
      </div>
    </div>
    """
  end

  @doc "Bottom thumb-zone navigation, scoped to the chosen rider/driver view."
  attr :active, :atom, default: :home
  attr :role, :string, default: nil
  attr :ride_href, :string, default: "/ride"
  attr :badges, :map, default: %{}

  def bottom_nav(assigns) do
    role = if is_atom(assigns[:role]), do: to_string(assigns[:role]), else: assigns[:role]

    tabs =
      case role do
        "traveler" ->
          [
            {:home, "hero-home", "Home"},
            {:explore, "hero-map", "Explore"},
            {:ride, "hero-key", "Ride"},
            {:history, "hero-clock", "History"},
            {:wallet, "hero-wallet", "Wallet"}
          ]

        "driver" ->
          [
            {:requests, "hero-inbox", "Request"},
            {:stage, "hero-calendar-days", "Stage"},
            {:trips, "hero-car", "Trips"},
            {:account, "hero-user-circle", "Account"}
          ]

        _ ->
          [
            {:home, "hero-home", "Home"},
            {:explore, "hero-map", "Explore"},
            {:ride, "hero-key", "Ride"},
            {:drive, "hero-car", "Drive"},
            {:wallet, "hero-wallet", "Wallet"}
          ]
      end

    assigns = assigns |> assign(:tabs, tabs) |> assign(:role_key, role || "user")

    ~H"""
    <nav
      data-role={@role_key}
      class="app-mobile-nav fixed inset-x-0 bottom-0 z-40 mx-auto w-full max-w-[430px] border-t border-slate-200/80 bg-white/95 px-2 pt-2 pb-[max(env(safe-area-inset-bottom),8px)] shadow-[0_-10px_30px_-22px_rgba(30,41,59,0.35)] backdrop-blur-xl lg:hidden"
    >
      <div class={["grid items-end", (length(@tabs) == 4 && "grid-cols-4") || "grid-cols-5"]}>
        <.link
          :for={{screen, icon, label} <- @tabs}
          navigate={nav_href(screen, @ride_href)}
          aria-current={@active == screen && "page"}
          data-nav-screen={screen}
          class="group relative flex h-14 touch-manipulation select-none flex-col items-center justify-end transition duration-100 [-webkit-tap-highlight-color:transparent] active:scale-[0.97] active:opacity-90"
        >
          <span class={[
            "grid place-items-center rounded-full transition-all duration-200 ease-out",
            @active == screen &&
              "absolute -top-[26px] size-12 bg-brand-cyan-deep text-white shadow-[0_14px_28px_-10px_rgba(75,166,196,0.85)] ring-4 ring-white",
            @active != screen &&
              "size-8 bg-transparent text-slate-400 group-hover:-translate-y-0.5 group-hover:text-brand-slate"
          ]}>
            <.icon
              name={icon}
              class={if @active == screen, do: "size-5", else: "size-[18px]"}
            />
          </span>

          <span
            :if={Map.get(@badges, screen, 0) > 0}
            class="absolute top-1 right-[18%] grid min-w-4 place-items-center rounded-full bg-rose-500 px-1 text-[8px] font-bold leading-4 text-white ring-2 ring-white"
            aria-label={"#{Map.get(@badges, screen, 0)} updates"}
          >
            {Map.get(@badges, screen, 0)}
          </span>

          <span
            data-nav-label={label}
            class={[
              "pb-0.5 text-[10px] leading-none font-semibold transition-colors duration-150",
              @active == screen && "text-brand-cyan-deep",
              @active != screen && "text-slate-400 group-hover:text-brand-slate"
            ]}
          >
            {label}
          </span>
        </.link>
      </div>
    </nav>
    """
  end

  defp nav_href(:ride, ride_href), do: ride_href
  defp nav_href(:home, _), do: "/explore"
  defp nav_href(:explore, _), do: "/explore"
  defp nav_href(:requests, _), do: "/driver/requests"
  defp nav_href(:stage, _), do: "/driver"
  defp nav_href(:trips, _), do: "/driver/history"
  defp nav_href(:account, _), do: "/settings"
  defp nav_href(:drive, _), do: "/driver"
  defp nav_href(:create, _), do: "/driver/create"
  defp nav_href(:wallet, _), do: "/wallet"
  defp nav_href(:history, _), do: "/rides"
  defp nav_href(:notifications, _), do: "/notifications"
  defp nav_href(:driver_history, _), do: "/driver/history"
  defp nav_href(_, _), do: "/explore"
  @doc "Numeric keypad for the driver PIN handshake."
  attr :pin, :string, required: true
  attr :error, :string, default: nil
  attr :class, :any, default: nil

  def pin_keypad(assigns) do
    ~H"""
    <div class={["rounded-3xl bg-mist/70 p-4 ring-1 ring-slate-100", @class]}>
      <div class="mb-3 flex justify-center gap-2">
        <div
          :for={i <- 0..3}
          class={[
            "grid h-12 w-11 place-items-center rounded-xl border-2 bg-white font-display text-xl font-bold tabular-nums",
            @error && "border-rose-300 text-rose-500",
            !@error && "border-brand-cyan/60 text-brand-slate"
          ]}
        >
          {String.at(@pin, i) || "•"}
        </div>
      </div>

      <p :if={@error} class="mb-2 text-center text-xs font-semibold text-rose-500">{@error}</p>

      <div class="grid grid-cols-3 gap-2">
        <button
          :for={digit <- ~w(1 2 3 4 5 6 7 8 9)}
          type="button"
          phx-click="driver_pin_digit"
          phx-value-digit={digit}
          class="min-h-12 rounded-xl bg-white font-display text-lg font-semibold text-brand-slate shadow-sm ring-1 ring-slate-100 transition active:scale-95"
        >
          {digit}
        </button>

        <button
          type="button"
          phx-click="driver_pin_clear"
          class="min-h-12 rounded-xl bg-white text-xs font-semibold text-muted ring-1 ring-slate-100 transition active:scale-95"
        >
          Clear
        </button>

        <button
          type="button"
          phx-click="driver_pin_digit"
          phx-value-digit="0"
          class="min-h-12 rounded-xl bg-white font-display text-lg font-semibold text-brand-slate shadow-sm ring-1 ring-slate-100 transition active:scale-95"
        >
          0
        </button>

        <button
          type="button"
          phx-click="driver_pin_verify"
          class="min-h-12 rounded-xl bg-brand-slate text-xs font-bold text-white transition active:scale-95"
        >
          Verify
        </button>
      </div>
    </div>
    """
  end

  @doc "Chat bubble, including AI-authored meetup tips."
  attr :from, :atom, required: true, values: [:driver, :traveler, :ai]
  attr :text, :string, required: true
  attr :at, :string, default: nil
  attr :class, :any, default: nil

  def chat_bubble(assigns) do
    ~H"""
    <div class={["flex", @from == :traveler && "justify-end", @class]}>
      <div class={[
        "max-w-[86%] rounded-2xl px-3.5 py-2.5 text-sm leading-snug",
        @from == :driver && "rounded-tl-md bg-white text-brand-slate shadow-sm ring-1 ring-slate-100",
        @from == :traveler && "rounded-tr-md bg-brand-slate text-white",
        @from == :ai && "rounded-tl-md bg-brand-cyan-soft text-brand-slate ring-1 ring-brand-cyan/25"
      ]}>
        <p
          :if={@from == :ai}
          class="mb-1 flex items-center gap-1 text-xs font-bold text-brand-cyan-deep"
        >
          <.icon name="hero-sparkles" class="size-3.5" /> AI meetup tip
        </p>

        <p>{@text}</p>

        <p
          :if={@at}
          class={[
            "mt-1 text-xs tabular-nums",
            @from == :traveler && "text-white/60",
            @from != :traveler && "text-muted"
          ]}
        >
          {@at}
        </p>
      </div>
    </div>
    """
  end

  @doc "Actionable empty state."
  attr :title, :string, required: true
  attr :copy, :string, required: true
  attr :class, :any, default: nil
  slot :actions

  def empty_state(assigns) do
    ~H"""
    <div class={["rounded-[28px] bg-white p-7 text-center shadow-card ring-1 ring-slate-100", @class]}>
      <div class="mx-auto grid size-14 place-items-center rounded-full bg-brand-cyan-soft text-brand-cyan-deep">
        <.icon name="hero-car" class="size-7" />
      </div>

      <h3 class="mt-4 font-display text-lg font-bold text-brand-slate">{@title}</h3>

      <p class="mt-1 text-sm leading-snug text-muted">{@copy}</p>

      <div class="mt-4">{render_slot(@actions)}</div>
    </div>
    """
  end

  @doc "Full-width primary CTA."
  attr :label, :string, required: true
  attr :icon, :string, default: nil
  attr :rest, :global, include: ~w(phx-click phx-value-screen disabled type)
  attr :variant, :atom, default: :cyan, values: [:cyan, :slate, :ghost, :white]
  attr :class, :any, default: nil

  def cta(assigns) do
    ~H"""
    <button
      type={@rest[:type] || "button"}
      class={[
        "flex min-h-13 w-full items-center justify-center gap-2 rounded-full px-5 py-4 font-display text-base font-semibold transition active:scale-[0.98] disabled:opacity-50",
        @variant == :cyan && "bg-brand-cyan text-callout-navy shadow-cyan hover:brightness-105",
        @variant == :slate && "bg-brand-slate text-white shadow-md hover:bg-[#344253]",
        @variant == :white &&
          "bg-white text-brand-slate shadow-md ring-1 ring-white/40 hover:bg-slate-50",
        @variant == :ghost && "bg-mist text-brand-slate ring-1 ring-slate-200 hover:bg-slate-100",
        @class
      ]}
      {@rest}
    >
      <.icon :if={@icon} name={@icon} class="size-5" /> {@label}
    </button>
    """
  end

  defp format_rating(rating) when is_float(rating),
    do: :erlang.float_to_binary(rating, decimals: 1)

  defp format_rating(rating), do: to_string(rating)

  defp format_money(amount) when is_integer(amount), do: Integer.to_string(amount)

  defp format_money(amount) when is_float(amount),
    do: :erlang.float_to_binary(amount, decimals: 0)

  defp format_money(amount), do: to_string(amount)

  defp format_clock(seconds) do
    minutes = div(seconds, 60)
    secs = rem(seconds, 60)
    "#{minutes}:#{String.pad_leading(to_string(secs), 2, "0")}"
  end

  @doc "Support headset inside a speech bubble, used by the matching-help button."
  attr :class, :any, default: "size-5"

  def support_headset_icon(assigns) do
    ~H"""
    <svg
      viewBox="0 0 48 48"
      class={@class}
      fill="none"
      stroke="currentColor"
      stroke-width="3.2"
      stroke-linecap="round"
      stroke-linejoin="round"
      aria-hidden="true"
    >
      <path d="M11 8h26a5 5 0 0 1 5 5v16a5 5 0 0 1-5 5H27l-9 6v-6h-7a5 5 0 0 1-5-5V13a5 5 0 0 1 5-5Z" />
      <path d="M16 27v-4a8 8 0 0 1 16 0v4" />
      <rect x="12.5" y="23" width="6.5" height="10" rx="3.25" />
      <rect x="29" y="23" width="6.5" height="10" rx="3.25" />
      <path d="M35.5 31c0 3.6-3.2 5.5-6.2 5.5H26" /> <path d="M25 36.5h3.2" stroke-width="4.4" />
    </svg>
    """
  end
end
