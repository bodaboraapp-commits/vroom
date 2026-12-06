defmodule VirtualStageWeb.OnboardingLive.Setup do
  @moduledoc """
  Profile setup and driver setup after the first OTP sign in.

  Travelers only need a name + vibes; drivers additionally register their car
  and their Lipa na Pochi number before they can publish a virtual stage.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Transit, Verifications}
  alias VirtualStage.Accounts.User
  alias VirtualStage.Transit.Vehicle
  alias VirtualStageWeb.PreviewComponents, as: PC

  @vibe_tags ["Quiet Ride", "Chatty", "Music On", "AC On", "No Smoking"]

  def mount(params, _session, socket) do
    user = socket.assigns.current_user
    vehicle = Transit.get_vehicle_for(user)
    role = params["role"]

    cond do
      role == "driver" and incomplete_profile?(user) ->
        mount_form(socket, user, vehicle, role, :profile)

      role == "traveler" and incomplete_profile?(user) ->
        mount_form(socket, user, vehicle, role, :profile)

      role == "traveler" ->
        {:ok,
         socket
         |> put_flash(:info, "Your profile is ready. Find a stage on your route.")
         |> push_navigate(to: "/explore")}

      role == "driver" and is_nil(vehicle) ->
        mount_form(socket, user, vehicle, role, :driver)

      role == "driver" and is_nil(user.pochi_phone_number) ->
        mount_form(socket, user, vehicle, role, :pochi)

      role == "driver" and user.kyc_status != :verified ->
        {:ok, push_navigate(socket, to: "/driver/verify")}

      role == "driver" ->
        {:ok,
         socket |> put_flash(:info, "Driver setup complete.") |> push_navigate(to: "/driver")}

      is_nil(role) and incomplete_profile?(user) ->
        mount_form(socket, user, vehicle, role, :profile)

      is_nil(role) ->
        {:ok, push_navigate(socket, to: "/choose-role")}

      true ->
        mount_form(socket, user, vehicle, role, :profile)
    end
  end

  defp mount_form(socket, user, vehicle, role, step) do
    verified_photo_url = Verifications.verified_vehicle_photo_url(user.id)

    vehicle_attrs =
      if is_nil(vehicle) and verified_photo_url,
        do: %{"car_photo_url" => verified_photo_url},
        else: %{}

    {:ok,
     socket
     |> assign(:page_title, "Set up your profile")
     |> assign(:user, user)
     |> assign(:vibe_tags, @vibe_tags)
     |> assign(:role, role)
     |> assign(:step, step)
     |> assign(:vehicle, vehicle)
     |> assign(:verified_photo_url, verified_photo_url)
     |> assign(:profile_form, to_form(User.profile_changeset(user, %{}), as: :profile))
     |> assign(
       :vehicle_form,
       to_form(Vehicle.changeset(vehicle || %Vehicle{}, vehicle_attrs), as: :vehicle)
     )
     |> assign(:selected_vibes, user.vibe_tags || [])
     |> assign(:error, nil)
     |> allow_upload(:avatar,
       accept: ~w(.jpg .jpeg .png .webp),
       max_entries: 1,
       max_file_size: 2_000_000
     )
     |> allow_upload(:vehicle_photo,
       accept: ~w(.jpg .jpeg .png .webp),
       max_entries: 1,
       max_file_size: 4_000_000
     )}
  end

  def handle_event("toggle_vibe", %{"vibe" => vibe}, socket) do
    selected =
      if vibe in socket.assigns.selected_vibes do
        List.delete(socket.assigns.selected_vibes, vibe)
      else
        socket.assigns.selected_vibes ++ [vibe]
      end

    {:noreply, assign(socket, :selected_vibes, selected)}
  end

  def handle_event("validate_profile", %{"profile" => params}, socket) do
    params = Map.put(params, "vibe_tags", socket.assigns.selected_vibes)

    changeset =
      socket.assigns.user
      |> User.profile_changeset(params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :profile_form, to_form(changeset, as: :profile))}
  end

  def handle_event("save_profile", %{"profile" => params}, socket) do
    params = Map.put(params, "vibe_tags", socket.assigns.selected_vibes)

    if socket.assigns.uploads.avatar.errors != [] do
      {:noreply, put_flash(socket, :error, "Use a JPG, PNG or WebP photo up to 2 MB.")}
    else
      {socket, user} = store_avatar(socket, socket.assigns.user)

      case Accounts.update_profile(user, params) do
        {:ok, user} ->
          socket =
            socket
            |> assign(:user, user)
            |> put_flash(:info, "Profile saved. Karibu, #{first_name(user.full_name)}!")

          cond do
            socket.assigns[:role] == "traveler" ->
              {:noreply, push_navigate(socket, to: "/explore")}

            socket.assigns[:role] == "driver" ->
              case next_driver_step(user) do
                :driver -> {:noreply, assign(socket, :step, :driver)}
                :pochi -> {:noreply, assign(socket, :step, :pochi)}
                :verify -> {:noreply, push_navigate(socket, to: "/driver/verify")}
                :done -> {:noreply, push_navigate(socket, to: "/driver")}
              end

            true ->
              {:noreply, push_navigate(socket, to: "/choose-role")}
          end

        {:error, changeset} ->
          {:noreply, assign(socket, :profile_form, to_form(changeset, as: :profile))}
      end
    end
  end

  def handle_event("save_vehicle", %{"vehicle" => params}, socket) do
    uploads = socket.assigns.uploads.vehicle_photo
    has_upload? = uploads.entries != []
    current_vehicle = socket.assigns.vehicle
    verified_photo_url = socket.assigns[:verified_photo_url]

    photo_ready? =
      has_upload? or not is_nil(verified_photo_url) or
        (current_vehicle && not is_nil(current_vehicle.car_photo_url)) or
        is_binary(params["car_photo_url"])

    cond do
      uploads.errors != [] ->
        {:noreply, put_flash(socket, :error, upload_error_text(hd(uploads.errors).reason))}

      not photo_ready? ->
        {:noreply, put_flash(socket, :error, "Add a photo of your car to continue.")}

      true ->
        params =
          cond do
            verified_photo_url -> Map.put(params, "car_photo_url", verified_photo_url)
            current_vehicle && current_vehicle.car_photo_url -> params
            true -> Map.put(params, "car_photo_url", "/images/logo.svg")
          end

        result =
          case current_vehicle do
            nil -> Transit.create_vehicle(socket.assigns.user, params)
            vehicle -> Transit.update_vehicle(vehicle, params)
          end

        case result do
          {:ok, vehicle} ->
            {socket, vehicle} = store_vehicle_photo(socket, vehicle)
            socket = assign(socket, :vehicle, vehicle)

            case next_driver_step(socket.assigns.user) do
              :pochi ->
                {:noreply,
                 socket
                 |> assign(:step, :pochi)
                 |> put_flash(:info, "Vehicle saved. One last step: your Pochi number.")}

              :verify ->
                {:noreply, push_navigate(socket, to: "/driver/verify")}

              :done ->
                {:noreply, push_navigate(socket, to: "/driver")}

              :driver ->
                {:noreply, socket}
            end

          {:error, changeset} ->
            {:noreply, assign(socket, :vehicle_form, to_form(changeset, as: :vehicle))}
        end
    end
  end

  def handle_event("save_pochi", %{"pochi_phone" => pochi}, socket) do
    case Accounts.update_pochi(socket.assigns.user, pochi) do
      {:ok, user} ->
        target =
          cond do
            is_nil(Transit.get_vehicle_for(user)) -> "/onboarding?role=driver"
            user.kyc_status != :verified -> "/driver/verify"
            true -> "/driver/create"
          end

        {:noreply,
         socket
         |> assign(:user, user)
         |> put_flash(:info, "You are ready to drive. Post your first virtual stage.")
         |> push_navigate(to: target)}

      {:error, changeset} ->
        {:noreply, put_flash(socket, :error, error_text(changeset))}
    end
  end

  def handle_event("finish_traveler", _params, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "All set. Swipe to find your first ride.")
     |> push_navigate(to: "/auth/role?role=traveler")}
  end

  def handle_event("skip_pochi", _params, socket) do
    {:noreply, push_navigate(socket, to: "/auth/role?role=traveler")}
  end

  defp store_vehicle_photo(socket, vehicle) do
    results =
      consume_uploaded_entries(socket, :vehicle_photo, fn %{path: path}, entry ->
        {:ok, {File.read!(path), entry.client_type}}
      end)

    case results do
      [{data, content_type}] ->
        case Transit.update_vehicle_photo(vehicle, data, content_type) do
          {:ok, updated} -> {socket, updated}
          {:error, _} -> {socket, vehicle}
        end

      _ ->
        {socket, vehicle}
    end
  end

  defp store_avatar(socket, user) do
    results =
      consume_uploaded_entries(socket, :avatar, fn %{path: path}, entry ->
        {:ok, {File.read!(path), entry.client_type}}
      end)

    case results do
      [{data, content_type}] ->
        case Accounts.update_avatar(user, data, content_type) do
          {:ok, updated} -> {socket, updated}
          {:error, _} -> {socket, user}
        end

      _ ->
        {socket, user}
    end
  end

  defp upload_error_text(:too_large),
    do: "The photo is too large (maximum 4 MB for the car photo, 2 MB for your profile photo)."

  defp upload_error_text(:not_accepted), do: "Use a JPG, PNG or WebP photo."
  defp upload_error_text(:too_many_files), do: "Choose one photo."
  defp upload_error_text(_), do: "Could not upload that photo. Try again."

  defp next_driver_step(user) do
    cond do
      is_nil(Transit.get_vehicle_for(user)) -> :driver
      is_nil(user.pochi_phone_number) -> :pochi
      user.kyc_status != :verified -> :verify
      true -> :done
    end
  end

  defp incomplete_profile?(%{full_name: full_name, vibe_tags: vibes}) do
    full_name in [nil, "", "New commuter"] or vibes in [nil, []]
  end

  defp first_name(nil), do: "commuter"
  defp first_name(name), do: name |> String.split() |> List.first()

  defp error_text(%Ecto.Changeset{} = changeset) do
    changeset.errors
    |> Enum.map(fn {_field, {message, _opts}} -> message end)
    |> Enum.join(", ")
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:my-6 lg:min-h-[calc(100dvh-4rem)] lg:max-w-[820px] lg:overflow-hidden lg:rounded-[28px] lg:shadow-lg">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-8 pb-9 text-white shadow-sm">
        <div class="flex items-center justify-between">
          <div class="flex items-center gap-2.5">
            <PC.brand_mark class="size-11 text-brand-cyan-deep" />
            <VirtualStageWeb.BrandComponents.wordmark class="text-xl text-white" />
          </div>

          <span class="rounded-full bg-white/20 px-3 py-1.5 text-xs font-semibold">
            {step_label(@step)}
          </span>
        </div>

        <h1 class="mt-5 font-display text-2xl leading-tight font-extrabold tracking-tight">
          {step_title(@step)}
        </h1>

        <p class="mt-1.5 text-sm leading-snug text-white/85">{step_subtitle(@step)}</p>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-6 pt-7 pb-10">
        <div :if={@step == :profile} class="space-y-5">
          <.form
            for={@profile_form}
            id="profile-form"
            phx-submit="save_profile"
            phx-change="validate_profile"
            class="space-y-4"
          >
            <.input field={@profile_form[:full_name]} label="Full name" placeholder="Wanjiku Kamau" />
            <div>
              <label for="profile-gender" class="mb-1.5 block text-xs font-semibold text-brand-slate">
                Gender
              </label>

              <select
                id="profile-gender"
                name="profile[gender]"
                class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-base font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
              >
                <option value="">Prefer not to say</option>

                <option value="female">Female</option>

                <option value="male">Male</option>

                <option value="other">Other</option>
              </select>
            </div>

            <div>
              <p class="mb-2 text-xs font-semibold text-brand-slate">Commuter vibes</p>

              <div class="flex flex-wrap gap-2">
                <%= for vibe <- @vibe_tags do %>
                  <button
                    type="button"
                    phx-click="toggle_vibe"
                    phx-value-vibe={vibe}
                    class={[
                      "min-h-10 rounded-full px-3.5 text-xs font-semibold ring-1 transition",
                      if(vibe in @selected_vibes,
                        do: "bg-brand-cyan text-white ring-brand-cyan",
                        else: "bg-app-mist text-brand-slate ring-slate-200"
                      )
                    ]}
                  >
                    {vibe}
                  </button>
                <% end %>
              </div>
            </div>

            <div>
              <label class="mb-1.5 block text-xs font-semibold text-brand-slate">
                Passport / profile photo
              </label>

              <div class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
                <div :if={@user.avatar_url} class="mb-3 flex items-center gap-3">
                  <img
                    src={@user.avatar_url}
                    alt="Current profile photo"
                    class="size-14 rounded-2xl object-cover ring-1 ring-slate-200"
                  /> <span class="text-xs text-muted">Current photo</span>
                </div>
                <.live_file_input upload={@uploads.avatar} class="block w-full text-xs" />
                <p class="mt-2 text-[11px] leading-relaxed text-muted">
                  Upload a clear passport-style photo. JPG, PNG or WebP, up to 2 MB.
                </p>

                <p
                  :for={error <- @uploads.avatar.errors}
                  class="mt-1 text-[11px] font-semibold text-rose-600"
                >
                  {upload_error_text(error)}
                </p>
              </div>
            </div>

            <button
              type="submit"
              phx-disable-with="Saving..."
              class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98]"
            >
              Save profile
            </button>
          </.form>
        </div>

        <div :if={@step == :driver} class="space-y-5">
          <div class="rounded-3xl bg-brand-cyan-soft p-4 text-sm text-brand-slate ring-1 ring-brand-cyan/25">
            <p class="flex items-center gap-2 font-semibold">
              <.icon name="hero-car" class="size-4 text-brand-cyan-deep" /> Drive with Vroom
            </p>

            <p class="mt-1 text-xs leading-relaxed text-brand-slate/80">
              Publish your stage, then pay the non-refundable virtual-stage fee to activate it.
              Accepting matches is free; fuel money is paid to you directly at the stage.
            </p>
          </div>

          <.form for={@vehicle_form} id="vehicle-form" phx-submit="save_vehicle" class="space-y-4">
            <.input field={@vehicle_form[:make_model]} label="Make & model" placeholder="Toyota Axio" />
            <div class="grid grid-cols-2 gap-3">
              <.input field={@vehicle_form[:color]} label="Colour" placeholder="Silver" />
              <.input
                field={@vehicle_form[:license_plate]}
                label="Number plate"
                placeholder="KDA 123X"
              />
            </div>

            <div :if={@verified_photo_url} class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-200">
              <p class="text-xs font-semibold text-brand-slate">Car photo</p>

              <img
                src={@verified_photo_url}
                alt="Car photo from driver verification"
                class="mt-2 h-28 w-full rounded-xl object-cover ring-1 ring-slate-200"
              /> <input type="hidden" name="vehicle[car_photo_url]" value={@verified_photo_url} />
              <p class="mt-1.5 text-[10px] text-muted">
                AI-selected from your driver verification - this photo is used on your stage cards.
              </p>
            </div>

            <div :if={is_nil(@verified_photo_url)} class="space-y-2">
              <p class="text-xs font-semibold text-brand-slate">Car photo</p>
              <p class="text-[11px] text-muted">
                Upload a clear photo of your car. Travelers use the plate and car photo to find you.
              </p>

              <img
                :if={@vehicle && @vehicle.car_photo_url}
                src={@vehicle.car_photo_url}
                alt="Current car photo"
                class="h-28 w-full rounded-xl object-cover ring-1 ring-slate-200"
              />

              <.live_file_input upload={@uploads.vehicle_photo} class="block w-full text-xs" />

              <p
                :for={error <- @uploads.vehicle_photo.errors}
                class="text-[11px] font-semibold text-rose-600"
              >
                {upload_error_text(error.reason)}
              </p>
            </div>
            <.input
              field={@vehicle_form[:max_seats]}
              label="Seats (1-4)"
              type="number"
              min="1"
              max="4"
            />
            <.input
              field={@vehicle_form[:default_fuel_share_kes]}
              label="Fuel share per seat (KES)"
              type="number"
              min="0"
              step="10"
            />
            <p class="text-[11px] leading-relaxed text-muted">
              Travelers pay this directly to your Pochi at the stage. You can adjust it on each published stage.
            </p>

            <button
              type="submit"
              phx-disable-with="Saving..."
              class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98]"
            >
              Save vehicle
            </button>
          </.form>

          <button
            type="button"
            phx-click="finish_traveler"
            class="min-h-12 w-full rounded-full py-3 text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            I only want to ride for now
          </button>
        </div>

        <div :if={@step == :pochi} class="space-y-5">
          <div class="rounded-3xl bg-callout-navy p-5 text-white">
            <p class="flex items-center gap-2 text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
              <.icon name="hero-banknotes" class="size-4" /> Lipa na Pochi
            </p>

            <p class="mt-2 text-sm text-white/75">
              Travelers pay your fuel share straight to this number after the
              handshake PIN. It stays hidden until the physical meetup.
            </p>
          </div>

          <form id="pochi-form" phx-submit="save_pochi" class="space-y-4">
            <label for="pochi-phone" class="block text-xs font-semibold text-brand-slate">
              Pochi la Biashara number
            </label>

            <input
              id="pochi-phone"
              type="tel"
              name="pochi_phone"
              inputmode="numeric"
              autocomplete="tel"
              placeholder="+254 712 345 678"
              value={@user.pochi_phone_number}
              class="min-h-14 w-full rounded-2xl border border-slate-200 bg-app-mist px-4 text-base font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
              required
            />
            <button
              type="submit"
              phx-disable-with="Saving..."
              class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98]"
            >
              Finish driver setup
            </button>
          </form>

          <button
            type="button"
            phx-click="skip_pochi"
            class="min-h-12 w-full rounded-full py-3 text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            Skip for now
          </button>
        </div>

        <div class="mt-6 flex items-center justify-center gap-2 text-center text-xs text-muted">
          <.icon name="hero-shield-check" class="size-4 text-brand-cyan-deep" />
          You can change all of this later in settings
        </div>
      </div>
    </div>
    """
  end

  defp step_label(:profile), do: "Step 1 of 3"
  defp step_label(:driver), do: "Step 2 of 3 - optional"
  defp step_label(:pochi), do: "Step 3 of 3"

  defp step_title(:profile), do: "Tell us who is riding."
  defp step_title(:driver), do: "Got a car? Join the drivers."
  defp step_title(:pochi), do: "Where should the fuel split land?"

  defp step_subtitle(:profile),
    do: "Your name and vibes help drivers and travelers match with the right company."

  defp step_subtitle(:driver),
    do: "Verified drivers publish virtual bus stops and pick their open seats."

  defp step_subtitle(:pochi),
    do: "Vroom never holds fuel money. Travelers pay your Pochi directly."
end
