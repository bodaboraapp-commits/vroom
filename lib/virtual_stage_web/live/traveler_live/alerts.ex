defmodule VirtualStageWeb.TravelerLive.Alerts do
  @moduledoc """
  Manage "Notify me" route alerts: edit the corridor or date, pause/resume, cancel
  or delete. Fulfilled alerts stay visible as history.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{RouteCatalog, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user

    {:ok,
     socket
     |> assign(:page_title, "Route alerts")
     |> assign(:user, user)
     |> assign(:stages, RouteCatalog.stages())
     |> assign(:editing, nil)
     |> assign(:error, nil)
     |> assign(:alerts, Transit.list_route_alerts_for_traveler(user))}
  end

  def handle_event("edit", %{"id" => id}, socket) do
    case Transit.get_route_alert_for(socket.assigns.user, id) do
      %{status: status} = alert when status in [:active, :paused] ->
        {:noreply, assign(socket, :editing, alert)}

      _ ->
        {:noreply, put_flash(socket, :error, "That route alert can no longer be edited.")}
    end
  end

  def handle_event("cancel_edit", _params, socket) do
    {:noreply, assign(socket, :editing, nil)}
  end

  def handle_event("update_alert", %{"alert" => params}, socket) do
    alert = socket.assigns.editing

    attrs = %{
      origin_name: params["origin_name"],
      origin_point: stage_point(params["origin_name"]),
      destination_name: params["destination_name"],
      destination_point: stage_point(params["destination_name"]),
      desired_time: parse_departure(params["desired_time"])
    }

    case Transit.update_route_alert(socket.assigns.user, alert.id, attrs) do
      {:ok, updated} ->
        {:noreply,
         socket
         |> assign(:editing, nil)
         |> reload()
         |> assign(:alerts, Transit.list_route_alerts_for_traveler(socket.assigns.user))
         |> put_flash(
           :info,
           "Route alert updated for #{updated.origin_name} → #{updated.destination_name}."
         )}

      {:error, :invalid_status} ->
        {:noreply, put_flash(socket, :error, "That alert is no longer editable.")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :error, error_text(changeset))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not update that route alert.")}
    end
  end

  def handle_event("status", %{"id" => id, "status" => status}, socket) do
    with {:ok, status} <- cast_status(status) do
      case Transit.set_route_alert_status(socket.assigns.user, id, status) do
        {:ok, _alert} ->
          {:noreply,
           socket
           |> reload()
           |> put_flash(:info, "Route alert #{status_label(status)}.")}

        {:error, :invalid_status} ->
          {:noreply, put_flash(socket, :error, "That alert can no longer be changed.")}

        _ ->
          {:noreply, put_flash(socket, :error, "Could not update that route alert.")}
      end
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    case Transit.delete_route_alert(socket.assigns.user, id) do
      {:ok, _alert} ->
        {:noreply,
         socket
         |> assign(:editing, nil)
         |> reload()
         |> put_flash(:info, "Route alert deleted.")}

      _ ->
        {:noreply, put_flash(socket, :error, "Could not delete that route alert.")}
    end
  end

  defp reload(socket) do
    socket
    |> assign(:alerts, Transit.list_route_alerts_for_traveler(socket.assigns.user))
    |> assign(:error, nil)
  end

  defp cast_status(status) when status in ["active", "paused", "cancelled"],
    do: {:ok, String.to_existing_atom(status)}

  defp cast_status(_), do: {:error, :invalid_status}

  defp status_label(:active), do: "Active"
  defp status_label(:paused), do: "Paused"
  defp status_label(:fulfilled), do: "Fulfilled"
  defp status_label(:cancelled), do: "Cancelled"
  defp status_label(status), do: to_string(status)

  defp status_class(:active), do: "bg-emerald-50 text-emerald-700 ring-emerald-200"
  defp status_class(:paused), do: "bg-amber-50 text-amber-700 ring-amber-200"
  defp status_class(:fulfilled), do: "bg-brand-cyan-soft text-brand-cyan-deep ring-brand-cyan/25"
  defp status_class(_), do: "bg-slate-100 text-slate-600 ring-slate-200"

  defp stage_point(name) do
    case RouteCatalog.find_stage(name) do
      nil -> nil
      stage -> RouteCatalog.to_point(stage)
    end
  end

  defp datetime_value(datetime) do
    datetime
    |> DateTime.add(3 * 3600, :second)
    |> Calendar.strftime("%Y-%m-%dT%H:%M")
  end

  defp parse_departure(value) do
    case DateTime.from_iso8601(value <> ":00Z") do
      {:ok, datetime, _offset} -> datetime
      _ -> DateTime.add(DateTime.utc_now(), 86_400, :second)
    end
  end

  defp error_text(%Ecto.Changeset{} = changeset) do
    changeset.errors
    |> Enum.map(fn {_field, {message, _opts}} -> message end)
    |> Enum.join(", ")
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />

      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="mt-3 flex items-start justify-between">
          <.link
            navigate="/notifications"
            class="grid size-11 place-items-center rounded-full bg-white/20"
          >
            <.icon name="hero-arrow-left" class="size-5" />
          </.link>
          <span class="rounded-full bg-white/15 px-3 py-1.5 text-[11px] font-bold text-white">
            {length(@alerts)} alerts
          </span>
        </div>

        <h1 class="mt-4 font-display text-2xl leading-tight font-extrabold">Route alerts</h1>
        <p class="mt-1 text-sm leading-relaxed text-white/80">
          Tell Vroom which stages you care about. When a driver opens a matching stage,
          you get an alert as soon as it goes live.
        </p>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <div :if={@alerts == []} class="rounded-3xl bg-app-mist p-8 text-center ring-1 ring-slate-100">
          <span class="mx-auto grid size-14 place-items-center rounded-2xl bg-white text-brand-cyan-deep shadow-sm">
            <.icon name="hero-map" class="size-7" />
          </span>
          <p class="mt-4 font-display text-base font-bold text-brand-slate">No route alerts yet</p>
          <p class="mt-1 text-sm leading-relaxed text-muted">
            When a stage has no seats, use <span class="font-semibold">Notify me</span> on
            Explore to watch the route.
          </p>
          <.link
            navigate="/explore"
            class="mt-4 inline-flex min-h-11 items-center rounded-full bg-brand-slate px-5 text-sm font-semibold text-white"
          >
            Find a stage
          </.link>
        </div>

        <div class="space-y-3">
          <article
            :for={alert <- @alerts}
            id={"route-alert-#{alert.id}"}
            class="rounded-3xl bg-white p-4 shadow-sm ring-1 ring-slate-100"
          >
            <div class="flex items-start justify-between gap-3">
              <div class="min-w-0">
                <p class="text-[10px] font-semibold tracking-[0.12em] text-muted uppercase">
                  {VirtualStageWeb.ViewModels.date_label(alert.inserted_at)}
                </p>
                <h2 class="mt-0.5 truncate font-display text-base font-bold text-brand-slate">
                  {alert.origin_name}
                  <span class="text-brand-cyan-deep">→</span>
                  {alert.destination_name}
                </h2>
                <p class="mt-1 text-[11px] text-muted">
                  From {datetime_value(alert.desired_time)} EAT
                </p>
              </div>
              <span class={[
                "shrink-0 rounded-full px-2.5 py-1 text-[10px] font-bold ring-1",
                status_class(alert.status)
              ]}>
                {status_label(alert.status)}
              </span>
            </div>

            <div :if={@editing && @editing.id == alert.id} class="mt-4 rounded-2xl bg-app-mist p-3">
              <form id="route-alert-edit-form" phx-submit="update_alert" class="space-y-2.5">
                <div class="grid grid-cols-2 gap-2">
                  <select
                    name="alert[origin_name]"
                    class="min-h-10 rounded-xl border border-slate-200 bg-white px-3 text-xs font-semibold text-brand-slate"
                  >
                    <option
                      :for={stage <- @stages}
                      value={stage.name}
                      selected={stage.name == alert.origin_name}
                    >
                      {stage.name}
                    </option>
                  </select>
                  <select
                    name="alert[destination_name]"
                    class="min-h-10 rounded-xl border border-slate-200 bg-white px-3 text-xs font-semibold text-brand-slate"
                  >
                    <option
                      :for={stage <- @stages}
                      value={stage.name}
                      selected={stage.name == alert.destination_name}
                    >
                      {stage.name}
                    </option>
                  </select>
                </div>
                <input
                  type="datetime-local"
                  name="alert[desired_time]"
                  value={datetime_value(alert.desired_time)}
                  class="min-h-10 w-full rounded-xl border border-slate-200 bg-white px-3 text-xs font-semibold text-brand-slate"
                />
                <p :if={@error} class="text-[11px] font-semibold text-rose-600">{@error}</p>
                <div class="flex gap-2">
                  <button
                    type="submit"
                    class="min-h-10 flex-1 rounded-full bg-brand-slate text-xs font-bold text-white"
                  >
                    Save changes
                  </button>
                  <button
                    type="button"
                    phx-click="cancel_edit"
                    class="min-h-10 rounded-full bg-white px-4 text-xs font-semibold text-brand-slate ring-1 ring-slate-200"
                  >
                    Cancel
                  </button>
                </div>
              </form>
            </div>

            <div
              :if={@editing && @editing.id != alert.id}
              class="mt-3 flex flex-wrap gap-2 border-t border-slate-100 pt-3"
            >
              <button
                :if={alert.status in [:active, :paused]}
                type="button"
                phx-click="edit"
                phx-value-id={alert.id}
                class="min-h-9 rounded-full bg-app-mist px-3 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                Edit
              </button>

              <button
                :if={alert.status == :active}
                type="button"
                phx-click="status"
                phx-value-id={alert.id}
                phx-value-status="paused"
                class="min-h-9 rounded-full bg-amber-50 px-3 text-[11px] font-semibold text-amber-700 ring-1 ring-amber-200"
              >
                Pause
              </button>

              <button
                :if={alert.status == :paused}
                type="button"
                phx-click="status"
                phx-value-id={alert.id}
                phx-value-status="active"
                class="min-h-9 rounded-full bg-emerald-50 px-3 text-[11px] font-semibold text-emerald-700 ring-1 ring-emerald-200"
              >
                Resume
              </button>

              <button
                :if={alert.status in [:active, :paused]}
                type="button"
                phx-click="status"
                phx-value-id={alert.id}
                phx-value-status="cancelled"
                data-confirm="Cancel this route alert?"
                class="min-h-9 rounded-full bg-rose-50 px-3 text-[11px] font-semibold text-rose-700 ring-1 ring-rose-200"
              >
                Cancel
              </button>

              <button
                type="button"
                phx-click="delete"
                phx-value-id={alert.id}
                data-confirm="Delete this route alert permanently?"
                class="ml-auto min-h-9 rounded-full bg-white px-3 text-[11px] font-semibold text-muted ring-1 ring-slate-200"
              >
                Delete
              </button>
            </div>
          </article>
        </div>

        <PC.bottom_nav active={:notifications} role={to_string(@user.role)} />
      </div>
    </div>
    """
  end
end
