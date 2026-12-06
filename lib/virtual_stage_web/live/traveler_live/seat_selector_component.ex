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
    <div class="fixed inset-0 z-[70] flex items-end justify-center bg-slate-900/55 sm:items-center sm:px-4 sm:py-6">
      <div class="relative flex max-h-[92dvh] w-full max-w-[430px] flex-col overflow-hidden rounded-t-[32px] bg-white shadow-2xl sm:max-w-[660px] sm:rounded-[32px]">
        <div class="shrink-0 px-5 pt-4 sm:px-7 sm:pt-5">
          <div class="mx-auto mb-4 h-1.5 w-12 rounded-full bg-slate-200"></div>

          <div class="flex items-start justify-between gap-3">
            <div>
              <p class="text-xs font-semibold tracking-[0.16em] text-muted uppercase">
                Pick your seat
              </p>
              <h2 class="mt-0.5 font-display text-xl font-bold text-brand-slate">
                {if @seats_count > 0,
                  do: "#{@seats_count} seat(s) selected",
                  else: "Where do you sit?"}
              </h2>
            </div>
            <button
              type="button"
              phx-click="close_seat_selector"
              class="grid size-11 shrink-0 place-items-center rounded-full bg-app-mist text-brand-slate transition hover:bg-slate-200"
              aria-label="Close seat picker"
            >
              <.icon name="hero-x-mark" class="size-5" />
            </button>
          </div>
        </div>

        <div class="min-h-0 flex-1 overflow-y-auto px-5 pt-4 pb-4 sm:px-7">
          <div class="grid gap-5 sm:grid-cols-[minmax(0,0.9fr)_minmax(0,1.1fr)] sm:gap-6">
            <div class="min-w-0">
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

            <div class="flex min-w-0 flex-col gap-4">
              <div class="rounded-2xl bg-callout-navy px-4 py-3.5 text-white">
                <p class="flex items-center gap-1.5 text-xs font-semibold text-brand-cyan">
                  <.icon name="hero-sparkles" class="size-3.5" /> Choosey?
                </p>
                <p class="mt-1.5 text-xs leading-relaxed text-white/75">
                  Tap a + spot to pick exactly where you sit.
                </p>
              </div>

              <div class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
                <div class="flex items-center justify-between gap-3 text-sm text-muted">
                  <span>Booking fee × {@seats_count || 1}</span>
                  <span class="font-semibold text-brand-slate">{@stage_total} KES</span>
                </div>
                <div class="mt-2 flex items-center justify-between gap-3 text-sm text-muted">
                  <span>Pochi fuel share</span>
                  <span class="font-semibold text-brand-slate">{@total_fuel} KES</span>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div class="shrink-0 border-t border-slate-100 bg-white px-5 pt-3 pb-[max(env(safe-area-inset-bottom),1rem)] sm:px-7 sm:pt-4">
          <p :if={@error} class="mb-2 text-center text-xs font-semibold text-rose-600">{@error}</p>

          <button
            type="button"
            phx-click="confirm_seats"
            disabled={@seats_count == 0}
            class="min-h-14 w-full rounded-full bg-brand-cyan py-3 text-sm font-bold text-white shadow-md transition active:scale-[0.98] disabled:opacity-50"
          >
            Confirm and book
          </button>
        </div>
      </div>
    </div>
    """
  end
end
