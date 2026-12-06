defmodule VirtualStageWeb.AdminComponents do
  @moduledoc """
  Shared chrome for the platform-admin area: the admin section menu, the view
  switcher (which opens the rider/driver role chooser) and a consistent shell
  for every admin module.
  """

  use VirtualStageWeb, :html

  @sections [
    {:dashboard, "/admin", "hero-home", "Dashboard"},
    {:analytics, "/admin/analytics", "hero-chart-bar", "Analytics"},
    {:reduction, "/admin/co2-reduction", "hero-leaf", "CO₂ Reduction"},
    {:routes, "/admin/routes", "hero-map", "Routes"},
    {:stages, "/admin/stages", "hero-calendar-days", "Stages"},
    {:driving, "/admin/driving", "hero-steering-wheel", "Driving"},
    {:vehicles, "/admin/vehicles", "hero-steering-wheel", "Vehicles"},
    {:verifications, "/admin/verifications", "hero-shield-check", "Verification"},
    {:riding, "/admin/riding", "hero-walking", "Riding"},
    {:bookings, "/admin/bookings", "hero-clipboard-document-check", "Booking"},
    {:pricing, "/admin/pricing", "hero-banknotes", "Pricing"},
    {:settings, "/admin/settings", "hero-cog-6-tooth", "Setting"},
    {:integrations, "/admin/integrations", "hero-link", "Integration"},
    {:insights, "/admin/insights", "hero-sparkles", "AI operations"}
  ]

  attr :active, :atom, required: true

  def admin_links(assigns) do
    assigns = assign(assigns, :sections, @sections)

    ~H"""
    <nav class="mt-4 grid grid-cols-2 gap-1.5" aria-label="Admin sections">
      <a
        :for={{key, href, icon, label} <- @sections}
        href={href}
        aria-current={if @active == key, do: "page", else: nil}
        class={[
          "inline-flex min-h-9 items-center gap-1.5 rounded-xl px-2.5 text-[11px] font-semibold transition",
          @active == key && "bg-brand-cyan text-callout-navy shadow-sm",
          @active != key &&
            "bg-white/5 text-white/60 ring-1 ring-white/10 hover:bg-white/10 hover:text-white"
        ]}
      >
        <.icon name={icon} class="size-3.5 shrink-0" />
        <span class="truncate">{label}</span>
      </a>
    </nav>
    """
  end

  @doc """
  Admin mode keeps only admin modules visible. This button opens the existing
  rider/driver role chooser; the admin section stays available afterwards.
  """
  def switch_view(assigns) do
    ~H"""
    <a
      href="/choose-role"
      class="mt-3 flex min-h-10 items-center justify-between gap-2 rounded-xl bg-white/5 px-3 text-[11px] font-semibold text-white/70 ring-1 ring-white/10 transition hover:bg-white/10 hover:text-white"
    >
      <span class="flex items-center gap-2">
        <span class="grid size-5 place-items-center rounded-full bg-brand-cyan/15 text-brand-cyan">
          <.icon name="hero-arrow-path" class="size-3" />
        </span>
        Switch view
      </span>
      <span class="flex items-center gap-1 text-[10px] text-white/40">
        Rider / Driver <.icon name="hero-chevron-right" class="size-3" />
      </span>
    </a>
    <p class="mt-1.5 text-center text-[10px] text-white/35">
      Pick rider or driver on the role screen · the admin section stays available
    </p>
    """
  end

  @doc """
  Consistent admin module shell: dark section panel with the seven-item admin
  menu, the view switcher and an optional aside slot for quick stats.
  """
  attr :active, :atom, required: true
  attr :title, :string, required: true
  attr :kicker, :string, default: "Admin"
  attr :subtitle, :string, default: nil
  attr :flash, :map, required: true
  slot :aside
  slot :inner_block, required: true

  def shell(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:mx-0 lg:min-h-[calc(100dvh-4rem)] lg:max-w-none lg:flex-1 lg:bg-transparent lg:p-4 xl:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />

      <div class="rounded-b-[32px] bg-brand-slate px-6 pt-6 pb-8 text-white shadow-sm lg:hidden">
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
              {@kicker}
            </p>
            <h1 class="mt-1 font-display text-2xl font-extrabold">{@title}</h1>
          </div>
          <span class="rounded-full bg-brand-cyan/15 px-3 py-2 text-[11px] font-semibold text-brand-cyan ring-1 ring-brand-cyan/25">
            Admin
          </span>
        </div>

        <p :if={@subtitle} class="mt-2 text-sm leading-snug text-white/70">{@subtitle}</p>

        <div :if={@aside != []} class="mt-4">{render_slot(@aside)}</div>

        <.admin_links active={@active} />
        <.switch_view />

        <div class="mt-3 flex items-center justify-between text-[10px] text-white/35">
          <span>Admin console</span>
          <a href="/logout" class="font-semibold text-rose-300">Sign out</a>
        </div>
      </div>

      <div class="-mt-4 flex flex-1 flex-col gap-5 rounded-t-[32px] bg-white px-5 pt-6 pb-8 lg:mx-0 lg:mt-0 lg:w-full lg:max-w-none lg:flex-1 lg:rounded-[28px] lg:px-6 lg:py-7 xl:px-8">
        {render_slot(@inner_block)}
      </div>
    </div>
    """
  end

  @doc "KES label with thousands separators for admin tables."
  def money(nil), do: "KES 0"

  def money(%Decimal{} = amount), do: "KES " <> group_digits(Decimal.round(amount, 0))
  def money(amount) when is_integer(amount), do: "KES " <> group_digits(Decimal.new(amount))
  def money(_), do: "KES 0"

  defp group_digits(%Decimal{} = amount) do
    amount
    |> Decimal.to_string(:normal)
    |> then(&Regex.replace(~r/(\d)(?=(\d{3})+(?!\d))/, &1, "\\1,"))
  end

  @doc "Compact CO₂ label for admin tables (e.g. `2.7 kg`)."
  def co2_label(%Decimal{} = kg), do: "#{Decimal.round(kg, 2)} kg"
  def co2_label(kg) when is_number(kg), do: "#{Float.round(kg / 1, 2)} kg"
  def co2_label(_), do: "0 kg"

  @doc "Human label for booking/trip statuses."
  def status_label(:swiped_left), do: "Swiped left"
  def status_label(:pending_payment), do: "Awaiting payment"
  def status_label(:pending_driver), do: "Awaiting driver"
  def status_label(:in_transit), do: "In transit"
  def status_label(:completed), do: "Completed"
  def status_label(:declined), do: "Declined"
  def status_label(:cancelled), do: "Cancelled"
  def status_label(:pending_activation), do: "Awaiting activation"
  def status_label(:open), do: "Open"
  def status_label(:full), do: "Full"
  def status_label(:in_progress), do: "In progress"
  def status_label(:closed), do: "Closed"
  def status_label(:expired), do: "Expired"
  def status_label(status), do: to_string(status)

  @doc "Pill classes for a booking/trip status."
  def status_class(status) do
    cond do
      status in [:completed, :accepted, :in_transit, :open, :full] ->
        "rounded-full bg-emerald-50 px-2 py-0.5 text-[10px] font-bold text-emerald-700"

      status in [:pending_activation, :pending_payment, :pending_driver] ->
        "rounded-full bg-amber-50 px-2 py-0.5 text-[10px] font-bold text-amber-700"

      status in [:closed, :expired, :cancelled] ->
        "rounded-full bg-slate-100 px-2 py-0.5 text-[10px] font-bold text-slate-600"

      status in [:declined, :cancelled] ->
        "rounded-full bg-rose-50 px-2 py-0.5 text-[10px] font-bold text-rose-600"

      true ->
        "rounded-full bg-amber-50 px-2 py-0.5 text-[10px] font-bold text-amber-700"
    end
  end

  def short_time(nil), do: "—"
  def short_time(%DateTime{} = value), do: Calendar.strftime(value, "%d %b · %H:%M")
  def short_time(%NaiveDateTime{} = value), do: Calendar.strftime(value, "%d %b · %H:%M")

  @doc "Search field shared by every admin table."
  attr :query, :string, default: ""
  attr :placeholder, :string, default: "Search table…"
  attr :id, :string, default: "admin-table-search"
  attr :event, :string, default: "search"

  def table_search(assigns) do
    ~H"""
    <form id={@id} phx-change={@event} phx-submit={@event} class="relative w-full sm:w-72">
      <span class="pointer-events-none absolute inset-y-0 left-3 flex items-center text-slate-400">
        <.icon name="hero-magnifying-glass" class="size-4" />
      </span>
      <input
        type="search"
        name="query"
        value={@query}
        placeholder={@placeholder}
        phx-debounce="250"
        autocomplete="off"
        aria-label={@placeholder}
        class="min-h-10 w-full rounded-xl border border-slate-200 bg-white pr-3 pl-9 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
      />
    </form>
    """
  end

  @doc "Pagination footer shared by every admin table (5 records per page)."
  attr :page, :integer, required: true
  attr :total_pages, :integer, required: true
  attr :total, :integer, required: true
  attr :page_size, :integer, default: 10
  attr :id, :string, default: "admin-table-pagination"
  attr :event, :string, default: "page"

  def table_pagination(assigns) do
    from = if assigns.total == 0, do: 0, else: (assigns.page - 1) * assigns.page_size + 1
    to = min(assigns.page * assigns.page_size, assigns.total)

    assigns = assign(assigns, :from, from) |> assign(:to, to)

    ~H"""
    <div
      :if={@total > 0}
      id={@id}
      class="mt-3 flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted"
    >
      <p>Showing {@from}–{@to} of {@total}</p>

      <div class="flex items-center gap-1.5">
        <button
          type="button"
          phx-click={@event}
          phx-value-page={@page - 1}
          disabled={@page <= 1}
          class="min-h-8 rounded-lg bg-app-mist px-3 font-semibold text-brand-slate ring-1 ring-slate-200 disabled:cursor-not-allowed disabled:opacity-40"
        >
          Previous
        </button>
        <span class="px-1 tabular-nums">Page {@page} of {@total_pages}</span>
        <button
          type="button"
          phx-click={@event}
          phx-value-page={@page + 1}
          disabled={@page >= @total_pages}
          class="min-h-8 rounded-lg bg-app-mist px-3 font-semibold text-brand-slate ring-1 ring-slate-200 disabled:cursor-not-allowed disabled:opacity-40"
        >
          Next
        </button>
      </div>
    </div>
    """
  end

  @doc "Ten rows per page for admin tables. Returns the page slice and counts."
  def paginate_table(rows, page, page_size \\ 10) do
    rows = List.wrap(rows)
    total = length(rows)
    total_pages = max(div(total + page_size - 1, page_size), 1)
    page = page |> max(1) |> min(total_pages)
    from = if total == 0, do: 0, else: (page - 1) * page_size + 1
    to = min(page * page_size, total)

    {Enum.slice(rows, (page - 1) * page_size, page_size), page, total_pages, total, from, to}
  end

  @doc "Case-insensitive match across the given fields for admin table search."
  def table_match?(query, fields) do
    q = query |> to_string() |> String.trim() |> String.downcase()

    q == "" or
      Enum.any?(fields, fn field ->
        field && String.contains?(to_string(field) |> String.downcase(), q)
      end)
  end

  @doc "Modal shell used by the admin add-driver/traveller/route/stage forms."
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :wide, :boolean, default: false
  slot :inner_block, required: true

  def crud_modal(assigns) do
    ~H"""
    <div
      id={@id}
      class="fixed inset-0 z-50 flex items-end justify-center bg-brand-slate/45 p-3 backdrop-blur-[2px] sm:items-center sm:p-6"
      phx-click="close_form"
    >
      <div
        class={[
          "max-h-[92vh] w-full overflow-y-auto rounded-2xl bg-white p-5 shadow-2xl ring-1 ring-slate-200",
          @wide && "sm:max-w-2xl",
          !@wide && "sm:max-w-lg"
        ]}
        phx-click="noop"
      >
        <div class="flex items-start justify-between gap-3">
          <div>
            <h2 class="font-display text-lg font-bold text-brand-slate">{@title}</h2>
            <p :if={@subtitle} class="mt-0.5 text-[11px] text-muted">{@subtitle}</p>
          </div>
          <button
            type="button"
            phx-click="close_form"
            aria-label="Close form"
            class="grid size-8 shrink-0 place-items-center rounded-full bg-app-mist text-muted ring-1 ring-slate-200 transition hover:text-brand-slate"
          >
            <.icon name="hero-x-mark" class="size-4" />
          </button>
        </div>

        <div class="mt-4">{render_slot(@inner_block)}</div>
      </div>
    </div>
    """
  end

  @doc "Shared fields for creating a stage/route listing."
  attr :form, :any, required: true
  attr :drivers, :list, required: true
  attr :stages, :list, required: true

  def stage_form_fields(assigns) do
    ~H"""
    <p class="text-[10px] font-bold tracking-[0.14em] text-muted uppercase">Route and driver</p>
    <div class="mt-2 grid gap-3 sm:grid-cols-2">
      <.input
        field={@form[:driver_id]}
        type="select"
        label="Driver"
        prompt="Choose a driver"
        options={@drivers}
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:origin_name]}
        type="select"
        label="From stage"
        prompt="Choose a stage"
        options={@stages}
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:destination_name]}
        type="select"
        label="To stage"
        prompt="Choose a stage"
        options={@stages}
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
    </div>

    <p class="mt-4 text-[10px] font-bold tracking-[0.14em] text-muted uppercase">
      Schedule and seats
    </p>
    <div class="mt-2 grid gap-3 sm:grid-cols-2">
      <.input
        field={@form[:departure_time]}
        type="datetime-local"
        label="Departure"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:fuel_share_price_kes]}
        type="number"
        label="Fuel share (KES)"
        step="10"
        min="0"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:open_seats]}
        type="select"
        label="Open seats"
        options={Enum.map(1..4, &{"#{&1} seat(s)", &1})}
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
    </div>

    <label class="mt-3 flex items-center gap-2 text-xs font-medium text-brand-slate">
      <.input
        field={@form[:women_only]}
        type="checkbox"
        label=""
        class="size-4 rounded border-slate-300 text-brand-cyan focus:ring-0"
      /> Women-only stage
    </label>
    """
  end

  @doc "Shared fields for creating a driver profile."
  attr :form, :any, required: true

  def driver_form_fields(assigns) do
    ~H"""
    <div class="grid gap-3 sm:grid-cols-2">
      <.input
        field={@form[:full_name]}
        label="Full name"
        placeholder="Brian Mwangi"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:phone_number]}
        label="Phone number"
        placeholder="+254712345678"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:pochi_phone_number]}
        label="Pochi number (optional)"
        placeholder="+254712345678"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:gender]}
        type="select"
        label="Gender"
        options={[{"Male", "male"}, {"Female", "female"}, {"Other", "other"}]}
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
    </div>
    """
  end

  @doc "Shared fields for linking a vehicle to an existing driver."
  attr :form, :any, required: true
  attr :drivers, :list, required: true

  def vehicle_form_fields(assigns) do
    ~H"""
    <div class="grid gap-3 sm:grid-cols-2">
      <.input
        field={@form[:driver_id]}
        type="select"
        label="Driver"
        prompt="Choose a driver"
        options={@drivers}
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:make_model]}
        label="Make and model"
        placeholder="Toyota Axio"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:license_plate]}
        label="Number plate"
        placeholder="KDA 123X"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 uppercase focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:color]}
        label="Colour"
        placeholder="Silver"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:max_seats]}
        type="select"
        label="Seats"
        options={Enum.map(1..7, &{"#{&1}", &1})}
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
    </div>
    """
  end

  @doc "Shared fields for creating a traveller."
  attr :form, :any, required: true

  def traveller_form_fields(assigns) do
    ~H"""
    <div class="grid gap-3 sm:grid-cols-2">
      <.input
        field={@form[:full_name]}
        label="Full name"
        placeholder="Wanjiku Kamau"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:phone_number]}
        label="Phone number"
        placeholder="+254712345678"
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
      />
      <.input
        field={@form[:gender]}
        type="select"
        label="Gender"
        options={[{"Male", "male"}, {"Female", "female"}, {"Other", "other"}]}
        class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate focus:border-brand-cyan focus:ring-0"
      />
    </div>
    """
  end

  @doc "Compact working / not-working badge for an integration connection test."
  attr :result, :map, default: nil

  def integration_test_status(assigns) do
    ~H"""
    <div
      :if={@result}
      class={[
        "mt-2 flex flex-wrap items-center gap-2 rounded-xl px-3 py-2 text-[11px] font-medium ring-1",
        @result.status == :working && "bg-emerald-50 text-emerald-700 ring-emerald-200",
        @result.status == :not_working && "bg-rose-50 text-rose-700 ring-rose-200",
        @result.status == :unverified && "bg-amber-50 text-amber-700 ring-amber-200"
      ]}
    >
      <.icon
        name={
          if @result.status == :working,
            do: "hero-check-circle",
            else: "hero-exclamation-triangle"
        }
        class="size-3.5 shrink-0"
      />
      <span class="font-bold">
        {if @result.status == :working,
          do: "Working",
          else: if(@result.status == :unverified, do: "Needs manual check", else: "Not working")}
      </span>
      <span class="min-w-0 flex-1">{@result.message}</span>
      <span :if={@result[:latency_ms]} class="shrink-0 tabular-nums opacity-70">
        {@result.latency_ms}ms
      </span>
    </div>
    """
  end
end
