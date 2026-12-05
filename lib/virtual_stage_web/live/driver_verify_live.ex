defmodule VirtualStageWeb.DriverVerifyLive do
  @moduledoc """
  Simulated end-to-end driver verification.

  The driver submits both sides of a National ID, a selfie, a photo of the car
  with the number plate visible and completes a head-turn liveness check. The
  submission is then reviewed by the simulated AI verifier in the admin console.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Verifications}
  alias VirtualStage.Verifications.DriverVerification

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user
    latest = Verifications.latest_for_user(user.id)

    if connected?(socket) do
      Phoenix.PubSub.subscribe(VirtualStage.PubSub, "driver_verification:#{user.id}")
    end

    socket =
      socket
      |> assign(:page_title, "Driver verification")
      |> assign(:user, user)
      |> assign(:latest, latest)
      |> assign(:verification, latest)
      |> assign(:step, step_for(latest))
      |> assign(:error, nil)
      |> assign(:demo_photos, false)
      |> assign(:head_left, false)
      |> assign(:head_right, false)
      |> assign(:id_side, :front)
      |> allow_upload(:id_front,
        accept: ~w(.jpg .jpeg .png .webp),
        max_entries: 1,
        max_file_size: 8_000_000
      )
      |> allow_upload(:id_back,
        accept: ~w(.jpg .jpeg .png .webp),
        max_entries: 1,
        max_file_size: 8_000_000
      )
      |> allow_upload(:selfie,
        accept: ~w(.jpg .jpeg .png .webp),
        max_entries: 1,
        max_file_size: 8_000_000
      )
      |> allow_upload(:car_plate,
        accept: ~w(.jpg .jpeg .png .webp),
        max_entries: 1,
        max_file_size: 8_000_000
      )

    # Keep this page honest with the database even when an admin resets the
    # verification from another server/instance (pubsub does not cross nodes).
    if connected?(socket), do: :timer.send_interval(5_000, self(), :db_refresh)

    {:ok, socket}
  end

  defp step_for(%DriverVerification{status: :pending}), do: :pending
  defp step_for(%DriverVerification{status: :approved}), do: :approved
  defp step_for(_), do: :id

  def handle_event("validate_upload", _params, socket),
    do: {:noreply, assign(socket, :error, nil)}

  def handle_event("flip_id", _params, socket) do
    side = if socket.assigns.id_side == :front, do: :back, else: :front
    {:noreply, assign(socket, :id_side, side)}
  end

  def handle_event("cancel_upload", %{"upload" => upload, "ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, String.to_existing_atom(upload), ref)}
  rescue
    _ -> {:noreply, socket}
  end

  def handle_event("go_to", %{"step" => step}, socket) do
    step = String.to_existing_atom(step)
    {:noreply, assign(socket, :step, step)}
  rescue
    _ -> {:noreply, socket}
  end

  def handle_event("next_id", _params, socket) do
    if uploaded?(socket, :id_front) and uploaded?(socket, :id_back) do
      {:noreply, assign(socket, :step, :selfie)}
    else
      {:noreply, assign(socket, :error, "Add both sides of your ID to continue.")}
    end
  end

  def handle_event("next_selfie", _params, socket) do
    if uploaded?(socket, :selfie) do
      {:noreply, assign(socket, :step, :car_plate)}
    else
      {:noreply, assign(socket, :error, "Take your selfie to continue.")}
    end
  end

  def handle_event("next_car_plate", _params, socket) do
    if uploaded?(socket, :car_plate) do
      {:noreply, assign(socket, :step, :liveness)}
    else
      {:noreply, assign(socket, :error, "Add the car and number plate photo to continue.")}
    end
  end

  def handle_event("turn_left", _params, socket),
    do: {:noreply, assign(socket, :head_left, true)}

  def handle_event("turn_right", _params, socket),
    do: {:noreply, assign(socket, :head_right, true)}

  def handle_event("next_liveness", _params, socket) do
    if socket.assigns.head_left and socket.assigns.head_right do
      {:noreply, assign(socket, :step, :review)}
    else
      {:noreply, assign(socket, :error, "Complete both head turns first.")}
    end
  end

  def handle_event("use_demo", _params, socket) do
    {:noreply,
     socket
     |> assign(:demo_photos, true)
     |> assign(:head_left, true)
     |> assign(:head_right, true)
     |> assign(:error, nil)
     |> assign(:step, :review)}
  end

  def handle_event("submit", _params, socket) do
    if socket.assigns.demo_photos do
      attrs = demo_attrs()
      finish_submission(socket, attrs)
    else
      {id_front, socket} = consume_one(socket, :id_front)
      {id_back, socket} = consume_one(socket, :id_back)
      {selfie, socket} = consume_one(socket, :selfie)
      {car_plate, socket} = consume_one(socket, :car_plate)

      if Enum.all?([id_front, id_back, selfie, car_plate], & &1) do
        attrs = %{
          "id_front" => elem(id_front, 0),
          "id_front_type" => elem(id_front, 1),
          "id_back" => elem(id_back, 0),
          "id_back_type" => elem(id_back, 1),
          "selfie" => elem(selfie, 0),
          "selfie_type" => elem(selfie, 1),
          "car_plate" => elem(car_plate, 0),
          "car_plate_type" => elem(car_plate, 1),
          "liveness" => liveness()
        }

        finish_submission(socket, attrs)
      else
        {:noreply,
         assign(
           socket,
           :error,
           "Some photos were removed. Re-add all four captures before submitting."
         )}
      end
    end
  end

  def handle_event("retry", _params, socket) do
    {:noreply,
     socket
     |> assign(:step, :id)
     |> assign(:latest, nil)
     |> assign(:verification, nil)
     |> assign(:demo_photos, false)
     |> assign(:head_left, false)
     |> assign(:head_right, false)
     |> assign(:error, nil)}
  end

  def handle_info({:verification_status, :approved, verification}, socket) do
    {:ok, user} = Accounts.get_user(socket.assigns.user.id) |> then(&{:ok, &1})

    {:noreply,
     socket
     |> assign(:step, :approved)
     |> assign(:latest, verification)
     |> assign(:verification, verification)
     |> assign(:user, user)}
  end

  def handle_info({:verification_status, :reset, _verification}, socket) do
    {:noreply,
     socket
     |> assign(:step, :id)
     |> assign(:latest, nil)
     |> assign(:verification, nil)
     |> assign(:demo_photos, false)
     |> assign(:head_left, false)
     |> assign(:head_right, false)
     |> assign(:error, "Your verification was reset by Vroom. Start again with fresh documents.")}
  end

  def handle_info({:verification_status, :rejected, verification}, socket) do
    {:noreply,
     socket
     |> assign(:step, :rejected)
     |> assign(:latest, verification)
     |> assign(:verification, verification)}
  end

  # Safety net: if the reset broadcast was missed (admin on another server node)
  # the page notices the row is gone on the next poll and starts fresh.
  def handle_info(:db_refresh, socket) do
    latest = Verifications.latest_for_user(socket.assigns.user.id)

    cond do
      is_nil(latest) and not is_nil(socket.assigns.latest) ->
        {:noreply,
         socket
         |> assign(:step, :id)
         |> assign(:latest, nil)
         |> assign(:verification, nil)
         |> assign(:demo_photos, false)
         |> assign(:head_left, false)
         |> assign(:head_right, false)
         |> assign(
           :error,
           "Your verification was reset by Vroom. Start again with fresh documents."
         )}

      is_nil(latest) ->
        {:noreply, socket}

      latest.id != socket.assigns.latest.id or latest.status != socket.assigns.latest.status ->
        {:noreply,
         socket
         |> assign(:latest, latest)
         |> assign(:verification, latest)
         |> assign(:step, step_for(latest))}

      true ->
        {:noreply, socket}
    end
  end

  def handle_info(_message, socket), do: {:noreply, socket}

  defp finish_submission(socket, attrs) do
    case Verifications.submit(socket.assigns.user, attrs) do
      {:ok, verification} ->
        {:noreply,
         socket
         |> assign(:verification, verification)
         |> assign(:latest, verification)
         |> assign(:step, :pending)
         |> assign(:error, nil)}

      {:error, _} ->
        {:noreply, assign(socket, :error, "Could not submit verification. Try again.")}
    end
  end

  defp consume_one(socket, key) do
    {results, socket} =
      consume_uploaded_entries(socket, key, fn %{path: path}, entry ->
        {:ok, {File.read!(path), entry.client_type}}
      end)

    case results do
      [{data, type}] -> {{data, type}, socket}
      _ -> {nil, socket}
    end
  end

  defp uploaded?(socket, key), do: socket.assigns.uploads[key].entries != []

  defp demo_attrs do
    %{
      "id_front" => demo_image("id-front.png"),
      "id_front_type" => "image/png",
      "id_back" => demo_image("id-back.png"),
      "id_back_type" => "image/png",
      "selfie" => demo_image("selfie.png"),
      "selfie_type" => "image/png",
      "car_plate" => demo_image("car-plate.png"),
      "car_plate_type" => "image/png",
      "liveness" => liveness()
    }
  end

  defp demo_image(name) do
    Path.join([:code.priv_dir(:virtual_stage), "static", "images", "demo", name])
    |> File.read!()
  end

  defp liveness do
    %{
      "left" => true,
      "right" => true,
      "completed_at" => DateTime.utc_now() |> DateTime.to_iso8601()
    }
  end

  defp upload_error_text(:too_large), do: "Image is larger than 8 MB."
  defp upload_error_text(:not_accepted), do: "Use a JPG, PNG or WebP image."
  defp upload_error_text(other), do: "Could not use this image (#{other})."

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:my-6 lg:min-h-[calc(100dvh-4rem)] lg:max-w-[860px] lg:overflow-hidden lg:rounded-[28px] lg:shadow-lg">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-7 pb-9 text-white shadow-sm">
        <div class="flex items-center justify-between gap-3">
          <.link navigate="/driver" class="grid size-10 place-items-center rounded-full bg-white/15">
            <.icon name="hero-arrow-left" class="size-4" />
          </.link>

          <span class="rounded-full bg-white/20 px-3 py-1 text-[11px] font-semibold">
            Demo verification
          </span>
        </div>

        <h1 class="mt-5 font-display text-2xl leading-tight font-extrabold">
          Verify to drive
        </h1>

        <p class="mt-1.5 max-w-[330px] text-sm leading-snug text-white/80">
          ID, selfie, car and a quick liveness check. Our AI reviewer checks everything
          before your verified badge is switched on.
        </p>

        <div class="mt-4 h-1.5 rounded-full bg-white/25"></div>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-10">
        <p
          :if={@error}
          class="mb-4 rounded-2xl bg-rose-50 px-4 py-3 text-sm font-semibold text-rose-700"
        >
          {@error}
        </p>

        <%= if @step == :id do %>
          <.verification_step
            title="Your National ID"
            hint="Both sides, flat, no glare and all four corners visible."
            icon="hero-identification"
          >
            <form id="verification-form" phx-change="validate_upload">
              <.id_upload_frame
                front_upload={@uploads.id_front}
                back_upload={@uploads.id_back}
                side={@id_side}
              />
            </form>

            <button
              type="button"
              phx-click="next_id"
              class="mt-4 min-h-13 w-full rounded-full bg-brand-slate py-3.5 text-sm font-bold text-white"
            >
              Continue to selfie
            </button>
          </.verification_step>
        <% end %>

        <%= if @step == :selfie do %>
          <.verification_step
            title="Take a selfie"
            hint="Face the camera, bright light, no cap or sunglasses."
            icon="hero-user-circle"
          >
            <form id="selfie-upload-form" phx-change="validate_upload">
              <.selfie_upload_frame upload={@uploads.selfie} />
            </form>
            <.step_actions back={:id} next="next_selfie" next_label="Continue to car photo" />
          </.verification_step>
        <% end %>

        <%= if @step == :car_plate do %>
          <.verification_step
            title="Car + number plate"
            hint="Stand beside the car so you, the vehicle and the number plate are all visible."
            icon="hero-steering-wheel"
          >
            <form id="car-upload-form" phx-change="validate_upload">
              <.upload_card upload={@uploads.car_plate} label="Car and plate" kind={:car_plate} />
            </form>
            <.step_actions back={:selfie} next="next_car_plate" next_label="Start liveness check" />
          </.verification_step>
        <% end %>

        <%= if @step == :liveness do %>
          <.verification_step
            title="Quick liveness check"
            hint="Turn your head slowly to the left, then to the right."
            icon="hero-eye"
          >
            <div class="rounded-3xl bg-app-mist p-6 text-center ring-1 ring-slate-100">
              <div class="relative mx-auto grid size-28 place-items-center rounded-full bg-white ring-1 ring-slate-200">
                <span class="absolute inset-0 animate-ping rounded-full bg-brand-cyan/10"></span>
                <.icon name="hero-user-circle" class="relative size-16 text-brand-cyan-deep" />
              </div>

              <div class="mt-5 grid grid-cols-2 gap-2">
                <button
                  type="button"
                  phx-click="turn_left"
                  class={[
                    "min-h-12 rounded-2xl text-xs font-bold ring-1 transition",
                    @head_left && "bg-emerald-50 text-emerald-700 ring-emerald-200",
                    !@head_left && "bg-white text-brand-slate ring-slate-200"
                  ]}
                >
                  <.icon
                    name={if @head_left, do: "hero-check", else: "hero-arrow-left"}
                    class="mr-1 inline size-4"
                  /> Turned left
                </button>

                <button
                  type="button"
                  phx-click="turn_right"
                  class={[
                    "min-h-12 rounded-2xl text-xs font-bold ring-1 transition",
                    @head_right && "bg-emerald-50 text-emerald-700 ring-emerald-200",
                    !@head_right && "bg-white text-brand-slate ring-slate-200"
                  ]}
                >
                  <.icon
                    name={if @head_right, do: "hero-check", else: "hero-arrow-right"}
                    class="mr-1 inline size-4"
                  /> Turned right
                </button>
              </div>

              <p class="mt-3 text-[11px] text-muted">
                Simulated liveness - no camera or biometric data is stored.
              </p>
            </div>

            <button
              type="button"
              phx-click="next_liveness"
              class="mt-4 min-h-13 w-full rounded-full bg-brand-slate py-3.5 text-sm font-bold text-white"
            >
              Liveness complete
            </button>
          </.verification_step>
        <% end %>

        <%= if @step == :review do %>
          <.verification_step
            title="Review submission"
            hint="Our simulated AI reviewer will check the ID match, face, plate and liveness."
            icon="hero-shield-check"
          >
            <div class="grid grid-cols-2 gap-2">
              <%= if @demo_photos do %>
                <img
                  src={~p"/images/demo/id-front.png"}
                  class="h-28 w-full rounded-2xl object-cover"
                  alt="ID front demo"
                />
                <img
                  src={~p"/images/demo/id-back.png"}
                  class="h-28 w-full rounded-2xl object-cover"
                  alt="ID rear demo"
                />
                <img
                  src={~p"/images/demo/selfie.png"}
                  class="h-28 w-full rounded-2xl object-cover"
                  alt="Selfie demo"
                />
                <img
                  src={~p"/images/demo/car-plate.png"}
                  class="h-28 w-full rounded-2xl object-cover"
                  alt="Car and plate demo"
                />
              <% else %>
                <%= for {key, label} <- [id_front: "ID front", id_back: "ID rear", selfie: "Selfie", car_plate: "Car + plate"] do %>
                  <%= for entry <- @uploads[key].entries do %>
                    <div class="overflow-hidden rounded-2xl ring-1 ring-slate-200">
                      <img src={live_img_preview(entry)} class="h-28 w-full object-cover" alt={label} />
                    </div>
                  <% end %>
                <% end %>
              <% end %>
            </div>

            <div class="mt-3 grid grid-cols-2 gap-2 text-xs">
              <div class="rounded-xl bg-emerald-50 px-3 py-2 font-semibold text-emerald-700">
                <.icon name="hero-check" class="mr-1 inline size-3.5" /> Head turns
              </div>

              <div class="rounded-xl bg-emerald-50 px-3 py-2 font-semibold text-emerald-700">
                <.icon name="hero-check" class="mr-1 inline size-3.5" /> ID captured
              </div>
            </div>

            <button
              type="button"
              phx-click="submit"
              phx-disable-with="Submitting..."
              class="mt-4 min-h-14 w-full rounded-full bg-brand-slate py-4 text-sm font-bold text-white"
            >
              Submit for AI review
            </button>

            <p class="mt-2 text-center text-[10px] text-muted">
              Demo only. In production this is a Smile ID + vehicle registry check.
            </p>
          </.verification_step>
        <% end %>

        <%= if @step == :pending do %>
          <.status_step
            tone="pending"
            title="Verification submitted"
            message="A Vroom AI reviewer is checking your ID, selfie, car plate and liveness. This page updates automatically."
            verification={@verification}
          />
          <.link
            navigate="/driver"
            class="mt-4 flex min-h-11 w-full items-center justify-center rounded-full bg-app-mist text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            Back to driver dashboard
          </.link>
        <% end %>

        <%= if @step == :approved do %>
          <.status_step
            tone="approved"
            title="You're verified"
            message="Your ID, selfie, car and liveness check passed the simulated AI review. The verified badge is now active."
            verification={@verification}
          />
          <.link
            navigate="/driver"
            class="mt-4 flex min-h-14 w-full items-center justify-center rounded-full bg-brand-slate text-sm font-bold text-white"
          >
            Start driving
          </.link>
        <% end %>

        <%= if @step == :rejected do %>
          <.status_step
            tone="rejected"
            title="Verification needs another look"
            message={
              @verification.notes ||
                "The AI reviewer could not verify one of the photos. Please retry with clearer captures."
            }
            verification={@verification}
          />
          <button
            type="button"
            phx-click="retry"
            class="mt-4 min-h-13 w-full rounded-full bg-brand-slate py-3.5 text-sm font-bold text-white"
          >
            Retry verification
          </button>
        <% end %>

        <div
          :if={@step in [:id, :selfie, :car_plate]}
          class="mt-5 rounded-2xl bg-app-mist p-3.5 text-center"
        >
          <p class="text-[11px] leading-relaxed text-muted">
            In a hurry? The demo can use sample ID, selfie and car photos and skip the captures.
          </p>

          <button
            type="button"
            phx-click="use_demo"
            class="mt-2 min-h-10 rounded-full bg-white px-4 text-xs font-semibold text-brand-cyan-deep ring-1 ring-slate-200"
          >
            Use sample demo photos
          </button>
        </div>
      </div>
    </div>
    """
  end

  attr :title, :string, required: true
  attr :hint, :string, required: true
  attr :icon, :string, required: true
  slot :inner_block, required: true

  defp verification_step(assigns) do
    ~H"""
    <div class="rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100">
      <div class="flex items-start gap-3">
        <div class="grid size-11 shrink-0 place-items-center rounded-2xl bg-brand-cyan-soft text-brand-cyan-deep">
          <.icon name={@icon} class="size-5" />
        </div>

        <div>
          <h2 class="font-display text-base font-bold text-brand-slate">{@title}</h2>

          <p class="mt-0.5 text-xs leading-relaxed text-muted">{@hint}</p>
        </div>
      </div>

      <div class="mt-4">{render_slot(@inner_block)}</div>
    </div>
    """
  end

  attr :front_upload, :any, required: true
  attr :back_upload, :any, required: true
  attr :side, :atom, required: true

  defp id_upload_frame(assigns) do
    ~H"""
    <div class="mx-auto w-full max-w-[420px] rounded-[32px] bg-white p-4 shadow-[0_22px_60px_-32px_rgba(15,23,42,0.45)] ring-1 ring-slate-100">
      <div class="relative px-2 pt-2">
        <span class="pointer-events-none absolute -top-1 -left-1 z-20 size-9 rounded-tl-2xl border-t-4 border-l-4 border-brand-slate"></span>
        <span class="pointer-events-none absolute -top-1 -right-1 z-20 size-9 rounded-tr-2xl border-t-4 border-r-4 border-brand-slate"></span>
        <span class="pointer-events-none absolute -bottom-1 -left-1 z-20 size-9 rounded-bl-2xl border-b-4 border-l-4 border-brand-slate"></span>
        <span class="pointer-events-none absolute -right-1 -bottom-1 z-20 size-9 rounded-br-2xl border-r-4 border-b-4 border-brand-slate"></span>

        <div class="relative aspect-[1.586/1] w-full [perspective:1200px]">
          <div class={[
            "absolute inset-0 transition-transform duration-500 [transform-style:preserve-3d]",
            @side == :back && "[transform:rotateY(180deg)]"
          ]}>
            <div class="absolute inset-0 [backface-visibility:hidden]">
              <.id_face upload={@front_upload} label="ID front" kind={:id_front} />
            </div>

            <div class="absolute inset-0 [transform:rotateY(180deg)] [backface-visibility:hidden]">
              <.id_face upload={@back_upload} label="ID rear" kind={:id_back} />
            </div>
          </div>
        </div>

        <div class="mt-3 flex justify-center">
          <button
            type="button"
            phx-click="flip_id"
            class="inline-flex min-h-10 items-center gap-2 rounded-full bg-white px-4 text-xs font-bold text-brand-cyan-deep ring-1 ring-brand-cyan/30 transition hover:bg-brand-cyan-soft"
          >
            <.icon name="hero-arrow-path" class="size-4" />
            {if @side == :back, do: "Flip to ID front", else: "Flip to ID rear"}
          </button>
        </div>

        <div class="mt-2 flex justify-center gap-4 text-[10px] font-medium">
          <span class={if(@front_upload.entries == [], do: "text-muted", else: "text-emerald-700")}>
            {if @front_upload.entries == [], do: "Front not added", else: "Front added"}
          </span>
          <span class={if(@back_upload.entries == [], do: "text-muted", else: "text-emerald-700")}>
            {if @back_upload.entries == [], do: "Rear not added", else: "Rear added"}
          </span>
        </div>

        <p :for={error <- @front_upload.errors} class="mt-1 text-[10px] font-semibold text-rose-600">
          Front: {upload_error_text(error)}
        </p>
        <p :for={error <- @back_upload.errors} class="mt-1 text-[10px] font-semibold text-rose-600">
          Rear: {upload_error_text(error)}
        </p>

        <p class="mt-3 text-center font-display text-base font-extrabold text-brand-slate">
          Capture document
        </p>
        <p class="text-center text-[11px] text-muted">
          Place your National ID inside the frame. Capture both sides.
        </p>
      </div>
    </div>
    """
  end

  attr :upload, :any, required: true
  attr :label, :string, required: true
  attr :kind, :atom, required: true

  defp id_face(assigns) do
    ~H"""
    <div class="relative h-full w-full overflow-hidden rounded-[1.25rem] border-2 border-dashed border-brand-cyan/40 bg-white shadow-[0_18px_40px_-30px_rgba(15,23,42,0.5)]">
      <%= if @upload.entries == [] do %>
        <.live_file_input
          upload={@upload}
          capture="environment"
          class="absolute inset-0 z-10 h-full w-full cursor-pointer opacity-0"
        />

        <div class="pointer-events-none flex h-full flex-col items-center justify-center px-4 text-center">
          <span class="grid size-10 place-items-center rounded-2xl bg-brand-cyan-soft text-brand-cyan-deep">
            <.icon name="hero-identification" class="size-5" />
          </span>
          <p class="mt-2 text-xs font-bold text-brand-slate">{@label}</p>
          <p class="mt-0.5 text-[10px] text-muted">Tap to capture or upload</p>
        </div>
      <% else %>
        <%= for entry <- @upload.entries do %>
          <img
            src={live_img_preview(entry)}
            class="absolute inset-0 h-full w-full object-cover"
            alt={@label}
          />

          <div class="absolute inset-x-0 top-0 flex justify-between bg-gradient-to-b from-slate-950/65 to-transparent px-3 py-2">
            <span class="rounded-full bg-white/90 px-2 py-0.5 text-[9px] font-bold tracking-wide text-brand-slate uppercase">
              {@label}
            </span>
            <button
              type="button"
              phx-click="cancel_upload"
              phx-value-upload={@kind}
              phx-value-ref={entry.ref}
              class="rounded-full bg-white/90 px-2 py-0.5 text-[9px] font-bold text-rose-700"
            >
              Remove
            </button>
          </div>
        <% end %>
      <% end %>
    </div>
    """
  end

  attr :upload, :any, required: true

  defp selfie_upload_frame(assigns) do
    ~H"""
    <div class="mx-auto w-full max-w-[360px] rounded-[32px] bg-white p-4 shadow-[0_22px_60px_-32px_rgba(15,23,42,0.45)] ring-1 ring-slate-100">
      <div class="relative mx-auto aspect-[4/5] w-full max-w-[280px] overflow-hidden rounded-[46%] bg-app-mist ring-1 ring-slate-200">
        <%= if @upload.entries == [] do %>
          <.live_file_input
            upload={@upload}
            capture="user"
            class="absolute inset-0 z-20 h-full w-full cursor-pointer opacity-0"
          />

          <div class="pointer-events-none absolute inset-0 flex flex-col items-center justify-center px-5 text-center">
            <span class="grid size-20 place-items-center rounded-full bg-white text-brand-cyan-deep shadow-lg shadow-slate-900/10">
              <.icon name="hero-user-circle" class="size-12" />
            </span>
            <p class="mt-5 font-display text-lg font-extrabold text-brand-slate">Capture selfie</p>
            <p class="mt-1 text-xs text-muted">Tap to open the camera</p>
          </div>
        <% else %>
          <%= for entry <- @upload.entries do %>
            <img
              src={live_img_preview(entry)}
              class="absolute inset-0 h-full w-full object-cover"
              alt="Selfie preview"
            />

            <button
              type="button"
              phx-click="cancel_upload"
              phx-value-upload={:selfie}
              phx-value-ref={entry.ref}
              class="absolute inset-x-4 bottom-4 z-20 rounded-full bg-white/90 py-2 text-[10px] font-bold text-rose-700 shadow"
            >
              Remove photo
            </button>
          <% end %>
        <% end %>

        <span class="pointer-events-none absolute inset-3 z-10 rounded-[46%] border-2 border-brand-cyan/70"></span>
      </div>

      <p class="mt-4 text-center font-display text-base font-extrabold text-brand-slate">
        Capture selfie
      </p>
      <p class="mt-1 text-center text-[11px] text-muted">
        Face the light, keep your whole face inside the oval.
      </p>

      <p
        :for={error <- @upload.errors}
        class="mt-2 text-center text-[10px] font-semibold text-rose-600"
      >
        {upload_error_text(error)}
      </p>
    </div>
    """
  end

  defp upload_card(assigns) do
    ~H"""
    <div class="rounded-2xl bg-white p-3 ring-1 ring-slate-200">
      <p class="text-xs font-semibold text-brand-slate">{@label}</p>

      <%= if @upload.entries == [] do %>
        <div class="mt-2 rounded-xl border border-dashed border-slate-300 bg-app-mist px-3 py-5 text-center">
          <.live_file_input
            upload={@upload}
            capture={if @kind == :selfie, do: "user", else: "environment"}
            class="mx-auto block w-full text-[11px] text-muted"
          />
          <p class="mt-1 text-[10px] text-muted">JPG, PNG or WebP - max 8 MB</p>
        </div>
      <% else %>
        <%= for entry <- @upload.entries do %>
          <div class="mt-2 overflow-hidden rounded-xl ring-1 ring-slate-200">
            <img src={live_img_preview(entry)} class="h-32 w-full object-cover" alt={@label} />
            <div class="flex items-center justify-between px-2 py-1.5">
              <span class="truncate text-[10px] text-muted">{entry.client_name}</span>
              <button
                type="button"
                phx-click="cancel_upload"
                phx-value-upload={@kind}
                phx-value-ref={entry.ref}
                class="text-[10px] font-semibold text-rose-600"
              >
                Remove
              </button>
            </div>
          </div>
        <% end %>
      <% end %>

      <p :for={error <- @upload.errors} class="mt-1 text-[10px] font-semibold text-rose-600">
        {upload_error_text(error)}
      </p>
    </div>
    """
  end

  attr :back, :atom, required: true
  attr :next, :string, required: true
  attr :next_label, :string, required: true

  defp step_actions(assigns) do
    ~H"""
    <div class="mt-4 flex gap-2">
      <button
        type="button"
        phx-click="go_to"
        phx-value-step={@back}
        class="min-h-13 rounded-full bg-app-mist px-5 text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
      >
        Back
      </button>

      <button
        type="button"
        phx-click={@next}
        class="min-h-13 flex-1 rounded-full bg-brand-slate px-4 text-sm font-bold text-white"
      >
        {@next_label}
      </button>
    </div>
    """
  end

  attr :tone, :string, required: true
  attr :title, :string, required: true
  attr :message, :string, required: true
  attr :verification, :any, default: nil

  defp status_step(assigns) do
    ~H"""
    <div class={[
      "rounded-3xl p-5 ring-1",
      @tone == "approved" && "bg-emerald-50 ring-emerald-200",
      @tone == "pending" && "bg-brand-cyan-soft ring-brand-cyan/25",
      @tone == "rejected" && "bg-rose-50 ring-rose-200"
    ]}>
      <div class="flex items-center gap-3">
        <span class={[
          "grid size-12 shrink-0 place-items-center rounded-2xl",
          @tone == "approved" && "bg-emerald-100 text-emerald-700",
          @tone == "pending" && "bg-white text-brand-cyan-deep",
          @tone == "rejected" && "bg-rose-100 text-rose-700"
        ]}>
          <span
            :if={@tone == "pending"}
            class="size-6 animate-spin rounded-full border-2 border-brand-cyan border-t-transparent"
          ></span> <.icon :if={@tone == "approved"} name="hero-check-badge" class="size-6" />
          <.icon :if={@tone == "rejected"} name="hero-x-mark" class="size-6" />
        </span>

        <div>
          <h2 class="font-display text-lg font-extrabold text-brand-slate">{@title}</h2>

          <p class="mt-0.5 text-xs leading-relaxed text-slate-600">{@message}</p>
        </div>
      </div>

      <div :if={@verification} class="mt-4 grid grid-cols-4 gap-1.5">
        <%= for kind <- ~w(id-front id-back selfie car-plate) do %>
          <img
            src={"/verifications/#{@verification.id}/#{kind}"}
            class="h-16 w-full rounded-lg object-cover ring-1 ring-black/5"
            alt={kind}
          />
        <% end %>
      </div>

      <div
        :if={@verification && @verification.ai_review != %{}}
        class="mt-4 rounded-2xl bg-white/70 p-3 text-xs"
      >
        <p class="font-semibold text-brand-slate">
          AI review - {round((@verification.ai_confidence || 0) * 100)}% confidence
        </p>

        <div class="mt-2 grid grid-cols-2 gap-1 text-[11px] text-slate-600">
          <span>ID match passed</span> <span>Face match passed</span>
          <span>Plate readable passed</span> <span>Liveness passed</span>
        </div>
      </div>
    </div>
    """
  end
end
