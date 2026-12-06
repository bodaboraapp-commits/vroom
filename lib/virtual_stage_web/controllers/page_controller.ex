defmodule VirtualStageWeb.PageController do
  use VirtualStageWeb, :controller

  import Ecto.Query, warn: false

  alias VirtualStage.{Accounts, Admin, Billing, Cms, Impact, Repo, RouteCatalog}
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

  @doc """
  Public company page: who is behind Vroom, why the stage matters and what we
  are building next.
  """
  def about(conn, _params) do
    user = signed_in_user(conn)

    conn
    |> assign(:page_title, "About Vroom — a better daily commute")
    |> assign(:current_user, user)
    |> assign(:dashboard_path, user && dashboard_path(user, get_session(conn, "role")))
    |> render(:about,
      stats: stats(),
      team: team(),
      year: Date.utc_today().year,
      support_email: support_email(),
      contact_form: Phoenix.Component.to_form(%{}, as: :contact)
    )
  end

  @doc """
  Public investor briefing: the market problem, the matcher, unit economics and
  roadmap. Kept separate from the landing page so it can speak to investors
  without changing the commuter funnel.
  """
  def investors(conn, _params) do
    user = signed_in_user(conn)
    settings = safe_settings()
    corridors = corridors()

    conn
    |> assign(:page_title, "Investors · Vroom — matching Nairobi's commuter routes")
    |> assign(:current_user, user)
    |> assign(:dashboard_path, user && dashboard_path(user, get_session(conn, "role")))
    |> render(:investors,
      pricing: pricing(settings),
      unit: unit_economics(settings),
      traction: traction_stats(),
      corridors: corridors,
      coverage: corridor_coverage(corridors),
      stats: stats(),
      year: Date.utc_today().year,
      support_email: support_email()
    )
  end

  @doc "Plain-language Terms of Service for the Vroom platform."
  def terms(conn, _params), do: render_legal(conn, :terms)

  @doc "Plain-language Privacy Policy for the Vroom platform."
  def privacy(conn, _params), do: render_legal(conn, :privacy)

  @doc "Community Guidelines for everyone using Vroom."
  def community(conn, _params), do: render_legal(conn, :community)

  @doc "Handles the public contact form and stores the message for follow-up."
  def contact(conn, %{"contact" => params}) do
    case VirtualStage.Contact.create_message(params) do
      {:ok, _message} ->
        conn
        |> put_flash(:info, "Thanks — your message is with us. We will get back to you soon.")
        |> redirect(to: "/about#contact")

      {:error, _changeset} ->
        conn
        |> put_flash(:error, "Please check your name, contact and message, then try again.")
        |> redirect(to: "/about#contact")
    end
  end

  def contact(conn, _params) do
    conn
    |> put_flash(:error, "Please fill in the contact form.")
    |> redirect(to: "/about#contact")
  end

  defp render_legal(conn, kind) do
    legal = legal_content(kind)
    user = signed_in_user(conn)

    conn
    |> assign(:page_title, "#{legal.eyebrow} · Vroom")
    |> assign(:current_user, user)
    |> assign(:dashboard_path, user && dashboard_path(user, get_session(conn, "role")))
    |> render(:legal,
      legal: legal,
      updated: legal_updated(),
      year: Date.utc_today().year,
      support_email: support_email()
    )
  end

  defp legal_updated do
    today = Date.utc_today()
    "#{today.day} #{Calendar.strftime(today, "%B %Y")}"
  end

  defp support_email do
    case Map.get(Cms.content_map(), "support_email") do
      value when is_binary(value) and value != "" -> value
      _ -> "hi@vroom.com"
    end
  end

  defp team do
    [
      %{
        role: "Chief Vision Officer",
        focus: "Vision & strategy",
        blurb:
          "Keeps Vroom pointed at the bigger picture: a daily ride sharing platform you can trust.",
        gradient_id: "team-cv",
        bg_from: "#38BDF8",
        bg_to: "#075985",
        skin: "#6B4A35",
        hair: "#1F2937",
        shirt: "#0EA5E9",
        hair_path:
          "M28 41c-1-17 9-27 20-27s21 10 20 27c-2-8-7-13-12-14-6 5-16 5-21 0-3 2-5 6-7 14z",
        glasses: false,
        beard: false,
        earrings: true,
        linkedin: "https://www.linkedin.com/company/vroom-kenya",
        x: "https://x.com/vroom_kenya",
        instagram: "https://www.instagram.com/vroom_kenya"
      },
      %{
        role: "Chief Technology & AI Officer",
        focus: "Product & platform",
        blurb: "Builds the matching, payments and smart features that make every stage work.",
        gradient_id: "team-ct",
        bg_from: "#A78BFA",
        bg_to: "#4338CA",
        skin: "#C68B59",
        hair: "#111827",
        shirt: "#6366F1",
        hair_path: "M30 39c0-14 8-23 18-23s18 9 18 23c-4-7-9-10-18-10s-14 3-18 10z",
        glasses: true,
        beard: false,
        earrings: false,
        linkedin: "https://www.linkedin.com/company/vroom-kenya",
        x: "https://x.com/vroom_kenya",
        instagram: "https://www.instagram.com/vroom_kenya"
      },
      %{
        role: "Chief Operation & Marketing",
        focus: "Growth & routes",
        blurb: "Runs the routes, launches and the story commuters hear across the World.",
        gradient_id: "team-co",
        bg_from: "#FCD34D",
        bg_to: "#EA580C",
        skin: "#4A2F23",
        hair: "#0F172A",
        shirt: "#1E293B",
        hair_path: "M31 38c1-13 8-21 17-21s16 8 17 21c-4-6-9-9-17-9s-13 3-17 9z",
        glasses: false,
        beard: true,
        earrings: false,
        linkedin: "https://www.linkedin.com/company/vroom-kenya",
        x: "https://x.com/vroom_kenya",
        instagram: "https://www.instagram.com/vroom_kenya"
      },
      %{
        role: "Chief People",
        focus: "Community & care",
        blurb: "Looks after riders, drivers and the team that serves them every day.",
        gradient_id: "team-cp",
        bg_from: "#6EE7B7",
        bg_to: "#0F766E",
        skin: "#A9714B",
        hair: "#3B2314",
        shirt: "#10B981",
        hair_path:
          "M27 42c-2-18 9-28 21-28s23 10 21 28c-3-3-4-9-6-12-4 4-12 6-15 2-3 4-11 4-15 0-2 3-3 7-6 10z",
        glasses: false,
        beard: false,
        earrings: true,
        linkedin: "https://www.linkedin.com/company/vroom-kenya",
        x: "https://x.com/vroom_kenya",
        instagram: "https://www.instagram.com/vroom_kenya"
      }
    ]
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
    settings = safe_settings()

    conn =
      conn
      |> assign(:page_title, "#{Cms.brand().app_name} — Share the road. Split the fare.")
      |> assign(:current_user, user)
      |> assign(:dashboard_path, user && dashboard_path(user, get_session(conn, "role")))
      |> assign(:first_name, user && first_name(user.full_name))

    render(conn, :home,
      content: Cms.content_map(),
      pricing: pricing(settings),
      carbon: carbon_stats(settings),
      climate: Admin.climate_stats(),
      stats: stats(),
      corridors: corridors(),
      faqs: faqs(),
      year: Date.utc_today().year,
      dev?:
        Application.get_env(:virtual_stage, :dev_routes, false) or
          Application.get_env(:virtual_stage, :demo_mode, false)
    )
  end

  # --- Investor deck data -------------------------------------------------
  # Every number on the investor page is either a live platform count, a
  # platform setting, or an explicitly labelled assumption. Keep definitions
  # next to the data so the deck can be defended in a data room.

  defp traction_stats do
    %{rows: [[users, drivers, trips, bookings, completed, co2]]} =
      Repo.query!(
        "SELECT " <>
          "(SELECT COUNT(*) FROM users), " <>
          "(SELECT COUNT(DISTINCT driver_id) FROM trips), " <>
          "(SELECT COUNT(*) FROM trips), " <>
          "(SELECT COUNT(*) FROM bookings), " <>
          "(SELECT COUNT(*) FROM bookings WHERE status = 'completed'), " <>
          "(SELECT COALESCE(SUM(co2_saved_kg), 0) FROM bookings WHERE status = 'completed')"
      )

    completion_rate = if bookings > 0, do: round(completed / bookings * 100), else: 0

    funnel = [
      %{label: "Commuters on Vroom", value: users, width: 100},
      %{label: "Drivers with live trips", value: drivers, width: bar_width(drivers, users)},
      %{label: "Trips listed", value: trips, width: bar_width(trips, users)},
      %{label: "Ride requests", value: bookings, width: bar_width(bookings, users)},
      %{label: "Completed rides", value: completed, width: bar_width(completed, users)}
    ]

    %{
      users: users,
      drivers: drivers,
      trips: trips,
      bookings: bookings,
      completed: completed,
      completion_rate: completion_rate,
      co2_kg: format_kg(decimal(co2), 1),
      funnel: funnel,
      as_of: as_of_label()
    }
  rescue
    _ ->
      %{
        users: 0,
        drivers: 0,
        trips: 0,
        bookings: 0,
        completed: 0,
        completion_rate: 0,
        co2_kg: "0",
        funnel: [],
        as_of: as_of_label()
      }
  end

  defp unit_economics(settings) do
    traveler = settings.traveler_stage_fee_kes || Decimal.new("30")
    driver = settings.driver_stage_fee_kes || Decimal.new("50")
    retained = Decimal.add(traveler, driver)

    %{rows: [[fuel]]} =
      Repo.query!("SELECT COALESCE(AVG(fuel_share_price_kes), 150) FROM trips")

    fuel = decimal(fuel)
    total = Decimal.add(retained, fuel)

    retained_pct =
      Decimal.mult(Decimal.div(retained, total), Decimal.new(100))
      |> Decimal.round(0)
      |> Decimal.to_integer()

    %{
      traveler: money(traveler),
      driver: money(driver),
      retained: money(retained),
      fuel: money(fuel),
      total: money(total),
      retained_pct: retained_pct,
      fuel_pct: max(100 - retained_pct, 0),
      fuel_take_rate: "0%"
    }
  rescue
    _ ->
      %{
        traveler: "30",
        driver: "50",
        retained: "80",
        fuel: "150",
        total: "230",
        retained_pct: 35,
        fuel_pct: 65,
        fuel_take_rate: "0%"
      }
  end

  defp corridor_coverage(corridors) do
    max_stages = corridors |> Enum.map(&length(&1.stages)) |> Enum.max(fn -> 1 end)

    Enum.map(corridors, fn corridor ->
      stages = length(corridor.stages)
      %{name: corridor.name, stages: stages, width: bar_width(stages, max_stages)}
    end)
  end

  defp bar_width(value, max) when max > 0 do
    value |> Kernel./(max) |> Kernel.*(100) |> round() |> max(1)
  end

  defp bar_width(_value, _max), do: 0

  defp as_of_label do
    today = Date.utc_today()
    "#{today.day} #{Calendar.strftime(today, "%B %Y")}"
  end

  defp carbon_stats(settings) do
    factor = settings.co2_factor_kg_per_km || Decimal.new("0.18")

    %{rows: [[total, rides, avg_km]]} =
      Repo.query!(
        "SELECT COALESCE(SUM(co2_saved_kg), 0), COUNT(*), COALESCE(AVG(segment_distance_km), 0) " <>
          "FROM bookings WHERE status = 'completed'"
      )

    total = decimal(total)
    rides = rides || 0

    avg_km =
      case decimal(avg_km) do
        value ->
          if Decimal.compare(value, Decimal.new(0)) == :gt do
            Decimal.round(value, 1)
          else
            Decimal.new("15.0")
          end
      end

    typical = factor |> Decimal.mult(avg_km) |> Decimal.round(1)
    tree_kg = Impact.tree_kg()
    trees = total |> Decimal.div(tree_kg) |> Decimal.round(1)

    %{
      factor: format_kg(factor, 2),
      avg_km: format_kg(avg_km, 1),
      typical: format_kg(typical, 1),
      total: format_kg(total, 1),
      rides: rides,
      trees: format_kg(trees, 1),
      tree_kg: format_kg(tree_kg, 0)
    }
  rescue
    _ ->
      %{
        factor: "0.18",
        avg_km: "15.0",
        typical: "2.7",
        total: "0",
        rides: 0,
        trees: "0",
        tree_kg: "20"
      }
  end

  defp decimal(%Decimal{} = value), do: value
  defp decimal(nil), do: Decimal.new(0)
  defp decimal(value) when is_integer(value), do: Decimal.new(value)
  defp decimal(value) when is_float(value), do: Decimal.from_float(value)

  defp format_kg(%Decimal{} = value, places) do
    value |> Decimal.round(places) |> Decimal.to_string(:normal)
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
        description: "Westlands-bound rider sharing from Kikuyu and Kangemi.",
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
        description:
          "Rongai seats to town with one small booking fee and direct payment to your driver.",
        stages: ["Rongai Stage", "Nyayo Stadium", "Railways Stage CBD"]
      }
    ]
  end

  defp legal_content(:terms) do
    %{
      eyebrow: "Terms of Service",
      title: "The simple rules for using Vroom.",
      description:
        "These terms explain what Vroom does, what we expect from riders and drivers, and how bookings and payments work. We have kept them as plain as possible.",
      sections: [
        %{
          title: "1. Who we are",
          paragraphs: [
            "Vroom is a commuter platform operated by WanCom Engineering Sol in Nairobi, Kenya. We connect commuters who want a seat with drivers who have one to offer on a shared route.",
            "Vroom is not a matatu operator, taxi company or insurer. We do not own or drive the vehicles, and we do not employ the drivers. The ride itself is between the rider and the driver."
          ],
          bullets: []
        },
        %{
          title: "2. Using Vroom",
          paragraphs: [
            "You need a Kenyan mobile number and a Vroom account to book or offer a seat. You must be at least 18 years old and give accurate information about yourself."
          ],
          bullets: [
            "Keep your account details and sign-in codes private.",
            "Use one account per person. Do not create accounts for other people.",
            "Follow Kenyan law and the rules of the road.",
            "Do not use Vroom to harass, defraud or endanger anyone."
          ]
        },
        %{
          title: "3. Bookings and payments",
          paragraphs: [
            "Vroom charges one small, flat booking fee per confirmed seat. The fee is shown before you confirm and may change for launch offers.",
            "The fuel share is paid by the rider directly to the driver at the stage. Vroom never holds, processes or forwards that fuel money. If a driver declines or does not respond within 15 minutes, the booking fee is returned to your Vroom wallet automatically.",
            "Wallet credits and refunds can be used for future bookings and are not cash. Any payment issue should be reported to us within 30 days so we can investigate."
          ],
          bullets: []
        },
        %{
          title: "4. Driver responsibilities",
          paragraphs: [
            "Drivers must hold a valid driving licence, appropriate insurance and a roadworthy vehicle. Every driver must complete Vroom's identity checks before listing a stage.",
            "Drivers agree to:"
          ],
          bullets: [
            "Offer only seats that are genuinely available on a route they intend to drive.",
            "Keep the vehicle, plate and seat details accurate.",
            "Be at the agreed stage on time and communicate delays in the app.",
            "Never drive under the influence of alcohol or drugs.",
            "Treat every rider with respect and follow the meet-up and payment steps in the app."
          ]
        },
        %{
          title: "5. Cancellations and refunds",
          paragraphs: [
            "If a driver cancels, declines or misses the response window, the rider's booking fee is refunded to the Vroom wallet. If a rider cancels before the handshake PIN, the booking fee is also refunded to their wallet; once the ride has started it is no longer refundable.",
            "Repeated cancellations, no-shows or misuse can lead to account limits or suspension."
          ],
          bullets: []
        },
        %{
          title: "6. Safety and the meet-up code",
          paragraphs: [
            "At the stage, check the vehicle and plate, then share the 4-digit meet-up code with the driver. The code keeps both sides honest and unlocks the payment details.",
            "Share your trip with someone you trust where possible. If you feel unsafe, leave the situation, call 999 where appropriate, and report the trip to us as soon as you can."
          ],
          bullets: []
        },
        %{
          title: "7. What is not allowed",
          paragraphs: [
            "Vroom works when everyone pays the small fee and meets through the app. The following are not permitted:"
          ],
          bullets: [
            "Asking another user to pay or meet outside the app to avoid the booking fee.",
            "Sharing another person's phone number or payment details without consent.",
            "Harassment, threats, hate speech or discrimination.",
            "Fake bookings, false identity checks or fraudulent payment claims.",
            "Using the platform for anything illegal."
          ]
        },
        %{
          title: "8. Suspension and account closure",
          paragraphs: [
            "We may pause, limit or close an account if we believe these terms or our Community Guidelines have been broken, or if an account presents a safety risk. Where possible, we will explain why and give you a chance to respond."
          ],
          bullets: []
        },
        %{
          title: "9. Liability",
          paragraphs: [
            "Vroom provides the platform that helps people find each other. We do not control the road, the vehicle or the way a driver drives. To the extent permitted by Kenyan law, Vroom is not liable for indirect losses or for the actions of riders and drivers.",
            "Nothing in these terms removes rights you have under Kenyan consumer law."
          ],
          bullets: []
        },
        %{
          title: "10. Changes and contact",
          paragraphs: [
            "We may update these terms as Vroom grows. The latest version will always be on this page, with the date shown above.",
            "Questions about these terms? Email us at hi@vroom.com and we will get back to you."
          ],
          bullets: []
        }
      ]
    }
  end

  defp legal_content(:privacy) do
    %{
      eyebrow: "Privacy Policy",
      title: "Your data, explained simply.",
      description:
        "This policy explains what Vroom collects, why we need it, who we share it with and the choices you have. We only ask for what we need to run the commute safely.",
      sections: [
        %{
          title: "1. What this policy covers",
          paragraphs: [
            "This policy applies when you use the Vroom website, install the app, create an account, book a seat or offer a stage. It explains how we handle personal data under the Kenya Data Protection Act, 2019."
          ],
          bullets: []
        },
        %{
          title: "2. Information we collect",
          paragraphs: [
            "We collect information you give us and information created when you use Vroom:"
          ],
          bullets: [
            "Your phone number, name, profile photo, gender and travel preferences.",
            "Identity verification information, including a selfie and national ID or driving licence details for drivers.",
            "Booking details such as route, stage, seat, date and time.",
            "Chat messages sent through Vroom.",
            "Reviews and ratings you give or receive.",
            "Device information, app version, approximate location and error logs used to keep the service working."
          ]
        },
        %{
          title: "3. How we use your information",
          paragraphs: ["We use your data to:"],
          bullets: [
            "Match riders with drivers and confirm seats.",
            "Verify identities and keep the community safe.",
            "Run bookings, wallet credits, refunds and customer support.",
            "Prevent fraud, misuse and payment abuse.",
            "Improve the app and understand which routes need more drivers.",
            "Meet legal and regulatory obligations."
          ]
        },
        %{
          title: "4. Who we share it with",
          paragraphs: [
            "We do not sell your personal data. We share only what is needed:"
          ],
          bullets: [
            "With the rider or driver you match with, limited to what is needed for the trip.",
            "With identity verification and payment partners who help us confirm users and process fees.",
            "With service providers who host, secure or support the platform.",
            "With authorities or regulators when the law requires it.",
            "With a buyer if the business is sold or merged, under the same privacy commitments."
          ]
        },
        %{
          title: "5. Location and live trip sharing",
          paragraphs: [
            "We use location to find nearby stages and to power live trip sharing. Live location is only shared while a trip is active and only with the person you choose. Vroom does not track your location in the background when you are not using the app."
          ],
          bullets: []
        },
        %{
          title: "6. Payments and contact details",
          paragraphs: [
            "Vroom collects the booking fee. Fuel money is paid directly between rider and driver, so we do not need to hold your payment card or fuel payment. Phone and payment details stay hidden in chat until the 4-digit meet-up code is checked."
          ],
          bullets: []
        },
        %{
          title: "7. How long we keep data",
          paragraphs: [
            "We keep account and trip records for as long as your account is active and for a reasonable period afterwards for safety, legal, tax and dispute reasons. When data is no longer needed, we delete or anonymise it."
          ],
          bullets: []
        },
        %{
          title: "8. How we protect it",
          paragraphs: [
            "We use access controls, encryption in transit and careful vendor management. No system is completely secure, but we work to protect your data and will tell affected users and the relevant authority if a serious breach occurs."
          ],
          bullets: []
        },
        %{
          title: "9. Your rights",
          paragraphs: [
            "Under Kenyan law you can ask to see, correct or delete the personal data we hold about you, object to certain uses, or ask for a copy. Email hi@vroom.com and we will respond within a reasonable time.",
            "If you are not satisfied with our response, you can contact the Office of the Data Protection Commissioner in Kenya."
          ],
          bullets: []
        },
        %{
          title: "10. Cookies and small files",
          paragraphs: [
            "The Vroom website uses a small number of cookies and local storage to keep you signed in, remember preferences and make the app installable and offline-friendly. We do not use advertising cookies to follow you around the internet."
          ],
          bullets: []
        },
        %{
          title: "11. Changes and contact",
          paragraphs: [
            "We may update this policy when the product or the law changes. The date above shows the latest version.",
            "Privacy questions or requests: hi@vroom.com."
          ],
          bullets: []
        }
      ]
    }
  end

  defp legal_content(:community) do
    %{
      eyebrow: "Community Guidelines",
      title: "How we share the road, together.",
      description:
        "Vroom only works if riders and drivers look out for each other. These guidelines explain the behaviour that keeps every stage safe and every match worth taking.",
      sections: [
        %{
          title: "1. Respect comes first",
          paragraphs: [
            "Every person on Vroom is someone's neighbour, colleague or family member. Treat them the way you would want to be treated at your own stage."
          ],
          bullets: [
            "No harassment, threats, insults or intimidation.",
            "No discrimination based on gender, tribe, religion, disability, age or background.",
            "Keep chat about the trip. Do not send unwanted personal content."
          ]
        },
        %{
          title: "2. Be on time and keep in touch",
          paragraphs: [
            "A matched seat is a promise. Be at the agreed stage at the agreed time. If plans change, message in the app as early as possible so the other person can adjust."
          ],
          bullets: [
            "Drivers have 15 minutes to accept a match before it expires.",
            "Use the app to communicate — not personal phone calls before you meet.",
            "Frequent no-shows or last-minute cancellations can limit your account."
          ]
        },
        %{
          title: "3. Safety at the stage",
          paragraphs: ["Before you get in or let someone in:"],
          bullets: [
            "Check the plate and the vehicle match the app.",
            "Share the 4-digit meet-up code only when you are face to face.",
            "Share your live trip with someone you trust when you can.",
            "Do not get in if something feels wrong. Leave and report it.",
            "Wear seatbelts. Drivers must not use their phone while driving."
          ]
        },
        %{
          title: "4. Keep payments honest",
          paragraphs: [
            "Vroom keeps only one small booking fee and the rest goes directly to the driver. Off-app deals put both sides at risk and break the trust the community depends on."
          ],
          bullets: [
            "Do not ask anyone to pay or meet outside Vroom to avoid the booking fee.",
            "Do not share phone or payment numbers before the meet-up code is checked.",
            "Never send fuel money before you meet."
          ]
        },
        %{
          title: "5. Reviews should be honest",
          paragraphs: [
            "Reviews help the next commuter make a safe choice. Rate the trip you actually had, not the person you wish you had met."
          ],
          bullets: [
            "Do not threaten a bad review to get a discount or special treatment.",
            "Do not write reviews for trips that did not happen.",
            "Report a serious issue instead of turning the review into a fight."
          ]
        },
        %{
          title: "6. Report — don't retaliate",
          paragraphs: [
            "If someone breaks these guidelines, report the trip in the app or email hi@vroom.com. Do not confront, follow or dox the other person. If you are in immediate danger, call 999 first."
          ],
          bullets: []
        },
        %{
          title: "7. What happens after a report",
          paragraphs: [
            "We review reports with the trip details, chat and payment records. Depending on what we find, we may give a warning, pause matching, require extra verification, suspend the account or involve the authorities. We will not share your report with the other side unless we need to for safety or the law requires it."
          ],
          bullets: []
        },
        %{
          title: "8. Accounts can be removed",
          paragraphs: [
            "Serious or repeated breaches — violence, fraud, harassment, fake identity checks or safety risks — can lead to permanent removal from Vroom. Everyone deserves a stage where they feel safe."
          ],
          bullets: []
        },
        %{
          title: "9. Help us keep it human",
          paragraphs: [
            "Nairobi commutes are busy, hot and sometimes frustrating. A little patience goes a long way. If you see someone struggling at a stage, help if it is safe to do so, and tell us about anything that would make the experience better."
          ],
          bullets: []
        },
        %{
          title: "10. Contact",
          paragraphs: [
            "Questions, ideas or a concern about someone's behaviour? Email hi@vroom.com. For emergencies, always call 999."
          ],
          bullets: []
        }
      ]
    }
  end

  defp faqs do
    [
      %{
        q: "Do you hold my fuel money?",
        a:
          "Never. Vroom only collects one small booking fee. Your fuel share goes straight to the driver when you meet — we do not hold or pass on your money."
      },
      %{
        q: "What if the driver cancels or does not show up?",
        a:
          "Every booking gives the driver 15 minutes to respond. If they decline or time out, your booking fee goes back to your wallet automatically — no support ticket needed."
      },
      %{
        q: "How do you keep riders safe?",
        a:
          "Every driver passes an ID and selfie check before listing a stage. You also see their car, plate and rating. At the stage, check the plate and share your 4-digit code before the payment details open."
      },
      %{
        q: "Will the driver see my phone number?",
        a:
          "Not before you meet. Your phone and payment details stay hidden in chat until the 4-digit meet-up code is checked, so the first real contact happens at the stage."
      },
      %{
        q: "Will it work on a budget phone or a slow connection?",
        a:
          "Yes. Vroom installs from your browser in seconds, opens when the signal drops, and keeps you updated by SMS if app alerts are not available."
      },
      %{
        q: "What does it cost?",
        a:
          "You pay one small, flat booking fee per seat. Drivers pay a non-refundable virtual-stage fee to activate a stage; accepting a match is free. The fuel share is agreed per seat before you book, and new accounts get free launch credits."
      }
    ]
  end
end
