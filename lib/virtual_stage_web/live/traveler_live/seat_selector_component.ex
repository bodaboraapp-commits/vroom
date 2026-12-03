defmodule VirtualStageWeb.TravelerLive.SeatSelectorComponent do
  @moduledoc """
  Right-hand-drive top-down seat picker used from the swipe deck.

  This is a stateless function component: seat taps bubble to the parent
  LiveView (`select_seat`), which owns the selected list and the checkout call.
  """

  use Phoenix.Component

  import VirtualStageWeb.CoreComponents, only: [icon: 1]

  alias VirtualStageWeb.PreviewComponents, as: PC

  attr :trip, :map, required: true
  attr :selected, :list, default: []
  attr :traveler, :map, required: true
  attr :stage_fee, :integer, required: true
  attr :fuel_share, :integer, required: true
  attr :error, :string, default: nil

  def seat_selector(assigns) do
    total_fuel = assigns.fuel_share * max(length(assigns.selected), 1)

    assigns =
      assign(assigns,
        total_fuel: total_fuel,
        seats_count: length(assigns.selected),
        stage_total: assigns.stage_fee * max(length(assigns.selected), 1)
      )

    ~H"""
    <div class="fixed inset-0 z-40 flex items-end justify-center bg-slate-900/50 px-0 sm:px-4">
      <div class="w-full max-w-[430px] rounded-t-[32px] bg-white px-5 pt-5 pb-8 shadow-2xl">
        <div class="mx-auto mb-4 h-1.5 w-12 rounded-full bg-slate-200"></div>

        <div class="flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-muted uppercase">Pick your seat</p>
            <h2 class="mt-0.5 font-display text-xl font-bold text-brand-slate">
              {if @seats_count > 0, do: "#{@seats_count} seat(s) selected", else: "Where do you sit?"}
            </h2>
          </div>
          <button
            type="button"
            phx-click="close_seat_selector"
            class="grid size-11 place-items-center rounded-full bg-app-mist text-brand-slate"
            aria-label="Close seat picker"
          >
            <.icon name="hero-x-mark" class="size-5" />
          </button>
        </div>

        <div class="mt-4 flex gap-4">
          <div class="w-[54%]">
            <PC.seat_map
              layout={@trip.layout}
              open={@trip.open_seats}
              booked={@trip.booked_seats}
              selected={@selected}
              driver={@trip.driver}
              traveler={@traveler}
              event="select_seat"
            />
          </div>

          <div class="flex w-[46%] flex-col justify-between gap-3">
            <div class="rounded-2xl bg-callout-navy px-3.5 py-3 text-white">
              <p class="flex items-center gap-1.5 text-xs font-semibold text-brand-cyan">
                <.icon name="hero-sparkles" class="size-3.5" /> Choosey?
              </p>
              <p class="mt-1 text-xs leading-snug text-white/75">
                Tap a + spot to pick exactly where you sit. Or grab any open seat.
              </p>
            </div>

            <div class="space-y-2">
              <button
                type="button"
                phx-click="any_seat"
                class="min-h-11 w-full rounded-full bg-app-mist px-3 text-xs font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                Any open seat
              </button>

              <div class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100">
                <div class="flex items-center justify-between text-xs text-muted">
                  <span>Stage fee × {@seats_count || 1}</span>
                  <span class="font-semibold text-brand-slate">{@stage_total} KES</span>
                </div>
                <div class="mt-1 flex items-center justify-between text-xs text-muted">
                  <span>Pochi fuel share</span>
                  <span class="font-semibold text-brand-slate">{@total_fuel} KES</span>
                </div>
              </div>

              <p :if={@error} class="text-center text-xs font-semibold text-rose-600">{@error}</p>

              <button
                type="button"
                phx-click="confirm_seats"
                disabled={@seats_count == 0}
                class="min-h-12 w-full rounded-full bg-brand-cyan py-3 text-sm font-bold text-white shadow-md transition active:scale-[0.98] disabled:opacity-50"
              >
                Confirm and book
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
