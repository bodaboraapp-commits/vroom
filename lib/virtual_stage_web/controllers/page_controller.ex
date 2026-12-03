defmodule VirtualStageWeb.PageController do
  use VirtualStageWeb, :controller

  alias VirtualStage.{Accounts, Billing, Cms, RouteCatalog}
  alias VirtualStage.Billing.PlatformSetting
  alias VirtualStageWeb.RoleRouting

  @doc """
  Public marketing site entry point.

  The landing page is always renderable — signed-in commuters can return to it
  (e.g. by clicking the logo) without being bounced into the app. When a user is
  signed in the header swaps the sign-in CTAs for their avatar and a Dashboard
  button that routes to their role-aware home. The self-contained design preview
  stays available at `/preview`.
  """
  def home(conn, _params) do
    user = signed_in_user(conn)
    render_landing(conn, user)
  end

  defp signed_in_user(conn) do
    with user_id when is_binary(user_id) <- get_session(conn, "user_id"),
         %Accounts.User{} = user <- Accounts.get_user(user_id) do
      user
    else
      _ -> nil
    end
  end

  defp render_landing(conn, user) do
    conn =
      conn
      |> assign(:page_title, "Vroom — Share the road. Split the fare.")
      |> assign(:current_user, user)
      |> assign(:dashboard_path, user && dashboard_path(user, get_session(conn, "role")))
      |> assign(:first_name, user && first_name(user.full_name))

    render(conn, :home,
      content: Cms.content_map(),
      pricing: pricing(safe_settings()),
      stats: stats(),
      corridors: corridors(),
      faqs: faqs(),
      year: Date.utc_today().year,
      dev?: Application.get_env(:virtual_stage, :dev_routes, false)
    )
  end

  defp dashboard_path(%{role: :admin}, _role), do: "/admin"
  defp dashboard_path(user, role), do: RoleRouting.home_path(user, role)

  defp first_name(nil), do: "Commuter"

  defp first_name(full_name) when is_binary(full_name) do
    full_name |> String.split(" ", trim: true) |> List.first() || "Commuter"
  end

  defp pricing(settings) do
    %{
      traveler: money(settings.traveler_stage_fee_kes),
      driver: money(settings.driver_stage_fee_kes),
      launch: settings.launch_offer_active,
      free_traveler: settings.launch_free_traveler_swipes,
      free_driver: settings.launch_free_driver_matches
    }
  end

  defp money(%Decimal{} = amount) do
    amount |> Decimal.round(0) |> Decimal.to_string(:normal)
  end

  defp money(value) when is_integer(value), do: Integer.to_string(value)
  defp money(value) when is_binary(value), do: value
  defp money(_), do: "0"

  defp safe_settings do
    Billing.get_settings()
  rescue
    _ -> %PlatformSetting{}
  end

  defp stats do
    %{
      stages: length(RouteCatalog.stages()),
      radius: "1.5 km",
      driver_window: "15 min",
      corridors: length(corridors())
    }
  end

  defp corridors do
    [
      %{
        name: "Thika Road",
        area: "Ruiru, Kahawa, Kasarani",
        description: "The busiest commuter spine in Nairobi — Ruiru and Kahawa into the CBD.",
        stages: ["Ruiru Stage", "Kahawa Wendani", "Kasarani Stage", "Muthaiga Stage"]
      },
      %{
        name: "Mombasa Road",
        area: "Mlolongo, South B, Nyayo",
        description: "Morning seats from Mlolongo and South B straight into town.",
        stages: ["Mlolongo Stage", "South B Stage", "Nyayo Stadium", "Railways Stage CBD"]
      },
      %{
        name: "Waiyaki Way",
        area: "Kikuyu, Kangemi, Westlands",
        description: "Westlands-bound carpooling from Kikuyu and Kangemi.",
        stages: ["Kikuyu Stage", "Kangemi Stage", "Waiyaki Way Stage", "Westlands Stage"]
      },
      %{
        name: "Kiambu Road",
        area: "Ruaka, Runda",
        description: "Quick morning hop from Ruaka and Runda into Westlands.",
        stages: ["Ruaka Stage", "Westlands Stage"]
      },
      %{
        name: "Ngong Road",
        area: "Karen, Ngong",
        description: "Karen and Ngong commuters sharing the run into the CBD.",
        stages: ["Karen Stage", "South B Stage", "Railways Stage CBD"]
      },
      %{
        name: "Magadi Road",
        area: "Rongai, Ongata Rongai",
        description: "Rongai seats to town with a fixed stage fee and zero escrow.",
        stages: ["Rongai Stage", "Nyayo Stadium", "Railways Stage CBD"]
      }
    ]
  end

  defp faqs do
    [
      %{
        q: "Does Vroom hold my fuel money?",
        a:
          "No. The platform only collects the fixed Vroom fee. Fuel share goes straight to the driver's Lipa na Pochi number after you meet and verify the 4-digit handshake PIN — we never hold or process fuel money."
      },
      %{
        q: "What happens if the driver declines or does not respond?",
        a:
          "Every booking has a 15-minute driver response window. If the driver declines or the Oban timer expires, your stage fee is refunded automatically to your wallet or your free swipe is restored — no support ticket needed."
      },
      %{
        q: "How do you keep riders safe?",
        a:
          "Drivers complete selfie and ID verification before they can list a trip. Every match shows a verified badge, car plate and driver rating. At the stage you compare the plate, show the 4-digit PIN, and only then unlock the payment details."
      },
      %{
        q: "Is my phone number shared before I meet someone?",
        a:
          "No. Contact details stay hidden. Our AI chat guard masks phone and Pochi numbers in trip chat until the physical handshake PIN is verified, so nobody can bypass the match fee before meeting."
      },
      %{
        q: "Does it work on a budget phone or a slow connection?",
        a:
          "Yes. The app ships as a PWA with a small offline shell, survives dropped sockets with a reconnecting banner, compresses photos before upload, and falls back to SMS when push notifications are unavailable."
      },
      %{
        q: "What does it cost?",
        a:
          "The traveler pays the flat Vroom fee per seat and the driver pays a flat fee only when accepting a match. New accounts get launch offer credits, and the fuel split is agreed per seat in the app before you book."
      }
    ]
  end
end
