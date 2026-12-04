defmodule VirtualStageWeb.AdminLive.Cms do
  @moduledoc """
  Admin CMS for the public landing copy. Editable fields are seeded by the
  `create_cms_contents` migration and rendered by `PageController`/the landing
  page; unknown keys are ignored on save.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.Cms
  alias VirtualStageWeb.AdminComponents

  @section_order ["Brand", "Landing", "Site"]

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Website")
     |> assign(:contents, Cms.list_contents())
     |> assign(:brand, Cms.brand())
     |> assign(:colour_schemes, Cms.colour_schemes())
     |> assign(:colour_scheme_options, Cms.colour_scheme_options())
     |> assign_content_groups()
     |> assign(:saved, false)}
  end

  def handle_event("save", %{"contents" => values}, socket) do
    case Cms.update_contents(values) do
      {:ok, _content_map} ->
        {:noreply,
         socket
         |> assign(:contents, Cms.list_contents())
         |> assign(:brand, Cms.brand())
         |> assign(:colour_schemes, Cms.colour_schemes())
         |> assign_content_groups()
         |> assign(:saved, true)
         |> put_flash(:info, "Website settings updated. Refresh the public site to see it.")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not save the content. Check the fields.")}
    end
  end

  def handle_event("logout", _params, socket), do: {:noreply, redirect(socket, to: "/logout")}

  defp assign_content_groups(socket) do
    groups =
      socket.assigns.contents
      |> Enum.reject(&(&1.section == "Brand"))
      |> Enum.group_by(& &1.section)
      |> Enum.sort_by(fn {section, _contents} ->
        Enum.find_index(@section_order, &(&1 == section)) || 99
      end)

    assign(socket, :groups, groups)
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:cms}
      kicker="Admin · CMS"
      title="CMS"
      subtitle="Edit the public landing copy without a deploy. Changes render on the Vroom marketing page immediately."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Fields</p>
            <p class="font-display text-lg font-bold tabular-nums">{length(@contents)}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Sections</p>
            <p class="font-display text-lg font-bold tabular-nums">{length(@groups)}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Status</p>
            <p class="font-display text-lg font-bold">Live</p>
          </div>
        </div>
      </:aside>

      <section>
        <a
          href="/admin/settings"
          class="mb-3 inline-flex items-center gap-1.5 text-[11px] font-semibold text-muted transition hover:text-brand-slate"
        >
          <.icon name="hero-arrow-left" class="size-3.5" /> Back to Setting
        </a>
        <div class="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 class="font-display text-base font-bold text-brand-slate">Public site copy</h2>
            <p class="text-[11px] text-muted">
              These fields power the landing page headline, tagline, announcement and footer.
            </p>
          </div>
          <span class="rounded-full bg-app-mist px-2.5 py-1 text-[11px] font-semibold text-muted ring-1 ring-slate-200">
            Landing page
          </span>
        </div>

        <form id="website-form" phx-submit="save" class="mt-4 space-y-5">
          <section class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
            <div class="flex flex-wrap items-start justify-between gap-2">
              <div>
                <h3 class="font-display text-sm font-bold text-brand-slate">Brand identity</h3>
                <p class="mt-0.5 text-[11px] text-muted">
                  Used by the public site, login, app chrome and metadata.
                </p>
              </div>
              <span class="rounded-full bg-white px-2.5 py-1 text-[10px] font-semibold text-muted ring-1 ring-slate-200">
                {@brand.colour_scheme_label}
              </span>
            </div>

            <div class="mt-3 grid gap-3 sm:grid-cols-2">
              <label class="block">
                <span class="mb-1 block text-xs font-semibold text-brand-slate">App name</span>
                <input
                  type="text"
                  name="contents[app_name]"
                  value={@brand.app_name}
                  maxlength="40"
                  class="min-h-11 w-full rounded-xl border border-slate-200 bg-white px-3 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
                />
              </label>

              <label class="block">
                <span class="mb-1 block text-xs font-semibold text-brand-slate">Tagline</span>
                <input
                  type="text"
                  name="contents[tagline]"
                  value={@brand.tagline}
                  maxlength="120"
                  class="min-h-11 w-full rounded-xl border border-slate-200 bg-white px-3 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
                />
              </label>

              <label class="block sm:col-span-2">
                <span class="mb-1 block text-xs font-semibold text-brand-slate">Colour scheme</span>
                <select
                  name="contents[colour_scheme]"
                  class="min-h-11 w-full rounded-xl border border-slate-200 bg-white px-3 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
                >
                  <option
                    :for={{label, key} <- @colour_schemes}
                    value={key}
                    selected={@brand.colour_scheme == key}
                  >
                    {label}
                  </option>
                </select>
              </label>
            </div>

            <div class="mt-3 flex flex-wrap gap-2">
              <span
                :for={{key, label, primary, soft, deep} <- @colour_scheme_options}
                title={label}
                class={[
                  "flex items-center gap-1.5 rounded-full bg-white px-2.5 py-1 text-[10px] font-semibold ring-1",
                  @brand.colour_scheme == key && "text-brand-slate ring-brand-cyan",
                  @brand.colour_scheme != key && "text-muted ring-slate-200"
                ]}
              >
                <span class="flex -space-x-1">
                  <span class="size-3 rounded-full" style={"background:#{primary}"}></span>
                  <span class="size-3 rounded-full" style={"background:#{soft}"}></span>
                  <span class="size-3 rounded-full" style={"background:#{deep}"}></span>
                </span>
                {label}
              </span>
            </div>
          </section>

          <div
            :for={{section, contents} <- @groups}
            class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100"
          >
            <h3 class="font-display text-sm font-bold text-brand-slate">{section}</h3>

            <div class="mt-3 space-y-3">
              <div :for={content <- contents}>
                <label
                  for={"cms-#{content.key}"}
                  class="mb-1 block text-xs font-semibold text-brand-slate"
                >
                  {content.label}
                </label>

                <textarea
                  :if={content.kind == "textarea"}
                  id={"cms-#{content.key}"}
                  name={"contents[#{content.key}]"}
                  rows="3"
                  class="w-full rounded-2xl border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
                >{content.value}</textarea>

                <input
                  :if={content.kind != "textarea"}
                  id={"cms-#{content.key}"}
                  type="text"
                  name={"contents[#{content.key}]"}
                  value={content.value}
                  class="min-h-11 w-full rounded-2xl border border-slate-200 bg-white px-3.5 text-sm text-brand-slate focus:border-brand-cyan focus:ring-0"
                />
              </div>
            </div>
          </div>

          <button
            type="submit"
            phx-disable-with="Saving…"
            class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md"
          >
            Save website settings
          </button>
        </form>

        <p :if={@saved} class="mt-2 text-center text-xs font-semibold text-emerald-600">
          Saved. The public site now uses the new brand settings.
        </p>
      </section>

      <section class="rounded-3xl bg-brand-cyan-soft/70 p-4 ring-1 ring-brand-cyan/25">
        <p class="text-[11px] font-semibold tracking-[0.14em] text-brand-cyan-deep uppercase">
          Live preview
        </p>
        <p class="mt-2 font-display text-2xl font-extrabold tracking-tight text-brand-slate">
          {@brand.app_name}
          <span class="mt-1 block text-sm font-semibold tracking-normal text-brand-cyan-deep">
            {@brand.tagline}
          </span>
          <span class="mt-2 block text-2xl">{content_value(@contents, "hero_headline_1")}</span>
          <br />
          {content_value(@contents, "hero_headline_2")}
        </p>
        <p class="mt-3 max-w-2xl text-sm leading-relaxed text-brand-slate/75">
          {content_value(@contents, "hero_subheadline")}
        </p>
      </section>
    </AdminComponents.shell>
    """
  end

  defp content_value(contents, key) do
    case Enum.find(contents, &(&1.key == key)) do
      %{value: value} when is_binary(value) -> value
      _ -> ""
    end
  end
end
