defmodule VirtualStageWeb.PreviewData do
  @moduledoc """
  In-memory fixtures for the early-iteration product preview.

  The preview deliberately renders below the real contexts: it never touches
  `VirtualStage.Repo`, so screens can be reviewed (and iterated on) before the
  migrations, seeds and LiveViews behind them are finished.
  """

  @pochi_phone "+254 712 000 111"

  def traveler do
    %{
      name: "Wanjiku",
      full_name: "Wanjiku Kamau",
      initials: "WK",
      phone: "+254 712 884 220",
      rating: 4.9,
      rides: 34,
      wallet: 1240.00,
      credits: 3,
      vibe: "Quiet Ride"
    }
  end

  def search do
    %{
      origin: "Ruiru",
      destination: "Nairobi CBD",
      via: "Thika Road",
      distance_km: 27,
      date: :today,
      passengers: 1,
      women_only: false
    }
  end

  def trips do
    [
      %{
        id: "brian",
        driver: %{
          name: "Brian Mwangi",
          initials: "BM",
          rating: 4.9,
          rides: 128,
          verified: true,
          tone: :cyan
        },
        vehicle: %{make_model: "Toyota Axio", color: "Silver", plate: "KDJ 421X"},
        layout: :sedan,
        total_seats: 4,
        seat_note: "4-seat sedan · RHD",
        origin: "Ruiru",
        destination: "Nairobi CBD",
        via: "Thika Road",
        departure: "7:15 AM",
        arrival: "8:00 AM",
        duration: "45 min",
        pickup: "Ruiru Stage · 3 min walk",
        dropoff: "Ronald Ngala St · CBD",
        price: 250,
        seats_left: 3,
        match: 96,
        women_only: false,
        vibes: ["Quiet Ride", "AC On", "No Smoking"],
        ai_summary: "Punctual, calm driver — regulars love the quiet AC ride.",
        ai_tip: "Meet at the Rubis forecourt, under the canopy lights.",
        landmarks: ["Rubis Petrol Station", "Kahawa Sukari Footbridge"],
        stops: [
          %{name: "Ruiru Stage", time: "7:15 AM"},
          %{name: "Kahawa Sukari", time: "7:24 AM"},
          %{name: "Roysambu", time: "7:38 AM"},
          %{name: "Nairobi CBD", time: "8:00 AM"}
        ]
      },
      %{
        id: "faith",
        driver: %{
          name: "Faith Wambui",
          initials: "FW",
          rating: 4.8,
          rides: 64,
          verified: true,
          tone: :violet
        },
        vehicle: %{make_model: "Honda Fit", color: "Pearl white", plate: "KCA 883T"},
        layout: :hatch,
        total_seats: 3,
        seat_note: "3-seat hatchback · RHD",
        origin: "Thika Road",
        destination: "Nairobi CBD",
        via: "Garden City",
        departure: "7:40 AM",
        arrival: "8:30 AM",
        duration: "50 min",
        pickup: "Kahawa Sukari · 5 min walk",
        dropoff: "Kencom · CBD",
        price: 200,
        seats_left: 2,
        match: 91,
        women_only: true,
        vibes: ["Chatty", "Music On", "No Smoking"],
        ai_summary: "Women-only favourite — warm, chatty and always on time.",
        ai_tip: "Meet outside the Kahawa Sukari footbridge — well lit.",
        landmarks: ["Kahawa Sukari Footbridge", "Garden City Mall"],
        stops: [
          %{name: "Kahawa Sukari", time: "7:40 AM"},
          %{name: "Garden City", time: "7:58 AM"},
          %{name: "Nairobi CBD", time: "8:30 AM"}
        ]
      },
      %{
        id: "kevin",
        driver: %{
          name: "Kevin Otieno",
          initials: "KO",
          rating: 4.7,
          rides: 212,
          verified: true,
          tone: :amber
        },
        vehicle: %{make_model: "Toyota Fielder", color: "Graphite", plate: "KBZ 155K"},
        layout: :sedan,
        total_seats: 4,
        seat_note: "4-seat wagon · RHD",
        origin: "Githurai",
        destination: "Nairobi CBD",
        via: "Mombasa Road",
        departure: "8:05 AM",
        arrival: "8:55 AM",
        duration: "50 min",
        pickup: "Githurai 45 · 2 min walk",
        dropoff: "Railways · CBD",
        price: 220,
        seats_left: 1,
        match: 88,
        women_only: false,
        vibes: ["Music On", "No Smoking", "AC On"],
        ai_summary: "Fast commuter, knows every shortcut on the 45 route.",
        ai_tip: "Meet at the Githurai 45 stage, next to the kiosks.",
        landmarks: ["Githurai 45 Stage", "Roysambu Roundabout"],
        stops: [
          %{name: "Githurai 45", time: "8:05 AM"},
          %{name: "Roysambu", time: "8:22 AM"},
          %{name: "Nairobi CBD", time: "8:55 AM"}
        ]
      }
    ]
  end

  def active_booking do
    %{
      ref: "VS-4826",
      status: :pending,
      pin: "4826",
      seconds_left: 900,
      seats: 1,
      seat: "front_left",
      layout: :sedan,
      total_seats: 4,
      seat_note: "4-seat sedan · RHD",
      pickup: "Ruiru Stage",
      meet_point: "Rubis Petrol Station · forecourt, exit 12",
      eta: "6 min",
      fuel_total: 250,
      stage_fee: 30,
      pochi: @pochi_phone,
      live_token: "vs-live-9f21",
      ai_tip: "Meet under the Rubis canopy. Ask for KDJ 421X — silver Axio.",
      chat: [
        %{
          from: :driver,
          text: "Karibu! I'm at the Rubis forecourt, black cap.",
          at: "6:58 AM",
          ai?: false
        },
        %{
          from: :ai,
          text: "AI meetup tip — Rubis forecourt is well-lit and has CCTV.",
          at: "6:59 AM",
          ai?: true
        }
      ]
    }
  end

  def driver do
    %{
      name: "Brian Mwangi",
      initials: "BM",
      tone: :cyan,
      rating: 4.9,
      rides: 128,
      verified: true,
      vehicle: "Toyota Axio · KDJ 421X",
      plate: "KDJ 421X",
      pochi: @pochi_phone,
      online: true,
      today_earnings: 1240,
      matches: 6,
      stage_fee: 50
    }
  end

  def driver_request do
    %{
      id: "req-amina",
      traveler: %{name: "Amina Wanjiru", initials: "AW", rating: 4.9, rides: 34},
      seats: 2,
      pickup: "Kahawa Sukari",
      dropoff: "Nairobi CBD",
      departure: "7:15 AM",
      fare: 500,
      stage_fee: 50,
      seconds_left: 874,
      ai_trust: "Verified commuter · 34 rides · always pays on time",
      ai_tip: "Suggested meetup: Rubis Petrol Station exit along Thika Superhighway."
    }
  end

  def driver_trips do
    [
      %{
        from: "Ruiru",
        to: "Nairobi CBD",
        time: "7:15 AM",
        seats: "2 / 3 seats",
        state: :open,
        color: :cyan
      },
      %{
        from: "Ruiru",
        to: "Westlands",
        time: "5:40 PM",
        seats: "3 / 3 seats",
        state: :full,
        color: :slate
      }
    ]
  end

  def wallet_transactions do
    [
      %{
        type: :refund,
        title: "Decline refund",
        subtitle: "Brian's ride · yesterday",
        amount: 30,
        pretty: "+ KES 30",
        icon: "hero-arrow-path"
      },
      %{
        type: :debit,
        title: "Stage fee · Ruiru → CBD",
        subtitle: "Today, 6:58 AM",
        amount: -30,
        pretty: "− KES 30",
        icon: "hero-clipboard-document-check"
      },
      %{
        type: :topup,
        title: "M-Pesa top-up",
        subtitle: "Mon, 4:12 PM",
        amount: 500,
        pretty: "+ KES 500",
        icon: "hero-phone"
      },
      %{
        type: :credit,
        title: "Launch offer credits",
        subtitle: "3 free traveler matches",
        amount: 0,
        pretty: "3 credits",
        icon: "hero-sparkles"
      }
    ]
  end

  def create_defaults do
    %{
      origin: "Ruiru",
      destination: "Nairobi CBD",
      departure: "07:15",
      price: 240,
      layout: :sedan,
      total_seats: 4,
      seats: ["front_left", "rear_left", "rear_middle", "rear_right"],
      vibes: ["Quiet Ride", "AC On"],
      plate: "KDJ 421X",
      make_model: "Toyota Axio",
      color: "Silver",
      scanning: false,
      ai_layout: "AI detected 4 seats · RHD sedan",
      advisor: %{min: 220, max: 260, suggested: 240, distance_km: 27},
      safe_landmarks: [
        "Rubis Petrol Station",
        "Kahawa Sukari Footbridge",
        "Garden City Mall"
      ],
      share_copy: nil,
      share_generating: false
    }
  end

  def whatsapp_copy do
    """
    🚗 *Virtual Stage* — Ruiru ➡️ Nairobi CBD
    ⏰ Departing 7:15 AM · via Thika Road
    🪑 3 seats · Quiet Ride · AC On
    💧 Fuel share KES 240 · Stage fee KES 30
    Verified driver ✅ Handshake PIN on meetup.
    Book: virtualstage.ke/trip/brian
    """
    |> String.trim()
  end

  def ai_examples do
    [
      "Women-only ride from Kahawa Sukari to Westlands tomorrow at 7:30 AM",
      "Quiet AC ride Ruiru to CBD today around 7",
      "3 seats from Githurai to Westlands this evening"
    ]
  end

  def vibes do
    ["Quiet Ride", "Chatty", "Music On", "AC On", "No Smoking"]
  end

  def landmarks do
    [
      %{name: "Rubis Petrol Station", note: "Well lit · CCTV · 3 min walk"},
      %{name: "Kahawa Sukari Footbridge", note: "Safe crossing · busy in the morning"},
      %{name: "Garden City Mall", note: "Guarded forecourt · matatu stage"}
    ]
  end
end
