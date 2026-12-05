defmodule VirtualStageWeb.UiFlash do
  @moduledoc """
  Auto-positioned, dismissible flash toasts used by every Vroom screen
  (top of the device frame, above the content).
  """

  use Phoenix.Component

  alias Phoenix.LiveView.JS

  attr :flash, :map, required: true

  def flash_toasts(assigns) do
    ~H"""
    <div
      id="vs-flash"
      class="app-toast-stack pointer-events-none fixed inset-x-0 top-4 z-[70] mx-auto flex w-full max-w-[430px] flex-col gap-2 px-4"
      aria-live="polite"
      phx-click={JS.push("lv:clear-flash") |> JS.hide(to: "#vs-flash")}
    >
      <div
        :for={kind <- [:info, :error]}
        :if={message = Phoenix.Flash.get(@flash, kind)}
        id={"vs-flash-#{kind}"}
        phx-hook="FlashAutoDismiss"
        data-flash-kind={kind}
        class={[
          "flash-toast pointer-events-auto rounded-2xl px-4 py-3 text-sm font-semibold shadow-lg",
          kind == :info && "bg-brand-slate text-white",
          kind == :error && "bg-rose-600 text-white"
        ]}
        role="alert"
      >
        {message}
      </div>
    </div>
    """
  end
end
