# MASTER AI CODING AGENT PROMPT & PROJECT SPECIFICATION

> **SYSTEM INSTRUCTIONS FOR AI CODING AGENT (Cursor / Windsurf / Claude Code / Cline):**
> You are a Principal Elixir / Phoenix LiveView, Geospatial & Applied AI Systems Engineer. Read this entire `PROJECT_SPEC.md` carefully before writing any code. Build **Virtual Stage**, a mobile-first Progressive Web App (PWA) for commuter carpooling in Kenya, strictly adhering to the Elixir/Phoenix architecture, PostGIS geospatial queries, `Ecto.Multi` concurrency rules, Oban background workers, multimodal AI intelligence pipelines, security boundaries, and the exact Cyan/Slate UI Design Guardrails defined below.
> **Execution Rule:** Build strictly phase-by-phase (Section 8). Write complete, production-ready Elixir, HEEx, SQL, and JS Hook code. Never leave `TODO` placeholders, stubbed webhooks, or mock database logic.

---

## 1. Project Overview & Core Business Model
**Product Name:** Virtual Stage
**Concept:** A high-trust, AI-assisted, gamified carpooling and commuter matchmaking Progressive Web App (PWA) ("Tinder for Public Transit") built for Kenyan commuter corridors (e.g., Ruiru, Thika Road, Mombasa Road, Waiyaki Way to Nairobi CBD).
*   **Drivers** create "Virtual Bus Stops" (scheduled trips along fixed routes with selectable seats, AI-recommended fuel splits, and safe stage landmarks).
*   **Travelers** input their pickup/dropoff (or search via natural language), filter by route and commuter preferences ("vibes"), swipe right on matching verified drivers, and pick their exact seat on a Right-Hand Drive top-down car seat map.
*   **Zero-Escrow Regulatory-Clean Payment Model:**
    *   The platform **never holds or processes fuel money**.
    *   The platform only collects a fixed **Virtual Stage Fee** from the traveler and driver upon match confirmation (configured dynamically by Admin in KES).
    *   Travelers pay the driver's fuel share directly via **Lipa na Pochi (Pochi la Biashara)** *only* after meeting physically at the stage and verifying identity with a **4-digit Handshake PIN**.
    *   If a driver declines or fails to respond within **15 minutes**, the traveler's paid Virtual Stage Fee automatically converts into **in-app wallet credits** (`wallet_balance_kes`) for instant reuse.

---

## 2. Tech Stack & Dependencies
*   **Language & Framework:** Elixir `1.17+` / Phoenix `1.7+` with **Phoenix LiveView** (`--binary-id` UUID primary keys).
*   **Frontend & PWA:** Tailwind CSS + Alpine.js / Phoenix JS Hooks (`phx-hook`) + `manifest.json` + Service Worker (`sw.js`) + Web Push VAPID (`web_push_encryption`).
*   **Database & Geospatial:** PostgreSQL `16+` with **PostGIS** + **Ecto** + **`geo_postgis`** (`~> 3.7`).
*   **Background Jobs & Timers:** **Oban** (`~> 2.18`) for 15-minute booking expiration & auto-wallet refunds, SMS dispatching, AI review summarization, and daily demand forecasting.
*   **Real-Time PubSub:** `Phoenix.PubSub` for live GPS coordinates, real-time chat with AI anti-bypass guarding, and instant Lipa na Pochi card reveal upon PIN verification.
*   **Applied AI Layer:** Structured LLM & Vision API integration via Elixir **`Req`** (`~> 0.5`) (compatible with OpenAI / Gemini multimodal endpoints) executed non-blockingly via LiveView `assign_async/3` and Oban workers.
*   **3P Biometric Selfie KYC:** **Smile ID** (SmartSelfie™ + National ID/DL Web SDK) via JS Hook + HMAC-verified webhook (`POST /webhooks/kyc`) for instant automated approval (`verified` / `failed`).
*   **Payments (Stage Fees Only):** **Safaricom Daraja API** (M-Pesa STK Push) via `Req` for wallet top-ups and single Virtual Stage Fee payments.
*   **SMS & OTP:** **Africa's Talking** SMS API via `Req` for 6-digit login OTPs.
*   **Maps & Routing:** Google Maps JavaScript API (Places Autocomplete, Directions polyline encoding, live tracking map).

---

## 3. End-to-End User Flows & Business Rules

### A. Admin Dynamic Pricing, Launch Offers & AI Operations (`PlatformSettings`)
*   Protected `/admin` LiveView (`User.role == :admin`) controls a singleton `platform_settings` row:
    *   `driver_stage_fee_kes` (Decimal, default `50.00`)
    *   `traveler_stage_fee_kes` (Decimal, default `30.00`)
    *   `launch_offer_active` (Boolean, default `true`)
    *   `launch_free_traveler_swipes` (Integer, default `3`)
    *   `launch_free_driver_matches` (Integer, default `3`)
    *   `ai_features_enabled` (Boolean, default `true`)
*   **Admin AI Ops Center (`/admin/insights`):** Displays daily AI Route Demand & Supply Gap forecasts (synthesized from unmatched traveler "Notify Me" alerts vs. active trips) and AI Dispute Dossiers for flagged bookings (5 failed PIN attempts or GPS mismatch).

### B. Phone OTP Onboarding & Automated 3P Selfie KYC
1.  **Phone OTP (`/login`):** User enters Kenyan phone (`+254...`). Phoenix hashes a 6-digit OTP (5-min TTL, max 5 attempts) and sends via Africa's Talking. New accounts automatically receive `launch_free_traveler_swipes` and `launch_free_driver_matches` if `launch_offer_active == true`.
2.  **Profile Setup:** Name, gender, avatar photo, vibe tags (`Quiet Ride`, `Chatty`, `Music On`, `AC On`, `No Smoking`), optional corporate/university email verification.
3.  **3P Selfie Verification (`/verify`):** Required before creating driver trips; optional trust badge for travelers. Mounts **Smile ID Web SDK** (`navigator.mediaDevices.getUserMedia`) for live selfie + National ID/DL match. Smile ID webhook (`POST /webhooks/kyc`) updates `kyc_status = :verified` and broadcasts via `PubSub` to advance the UI automatically.
4.  **AI-Assisted Driver Vehicle & Pochi Setup:**
    *   Driver snaps a photo of their vehicle; **Vision AI (`Services.AI.extract_vehicle_details/1`)** auto-fills Make, Model, Color, and Kenyan License Plate (`KCA 123X`), verifies photo clarity, and flags duplicate plates.
    *   Driver registers their **Lipa na Pochi phone number** (`pochi_phone_number`).

### C. Driver Flow: Creating a "Virtual Bus Stop" (`/driver/create`)
1.  Selects Origin ("Virtual Stage") and Destination via Google Places JS Hook.
2.  **AI Safe Stage & Fuel-Split Advisor (`assign_async`):** Suggests well-lit, traffic-safe pickup landmarks (e.g., Shell/Rubis petrol stations, footbridges, malls) along the corridor and recommends an optimal KES fuel-split range based on route distance.
3.  Toggles open seat positions on Right-Hand Drive layout (`front_left`, `rear_right`, `rear_middle`, `rear_left`) and sets Departure Time.
4.  Listing is **100% free**. Driver only pays `driver_stage_fee_kes` when accepting a match.
5.  **AI WhatsApp Viral Copy Generator:** Generates a one-tap shareable WhatsApp group message tailored to the route, departure time, and driver vibe tags alongside the OpenGraph link (`/trip/:id`).

### D. Traveler Flow: Smart Search, Swipe Deck & Top-Down Seat Map (`/explore`)
1.  Traveler inputs Pickup, Dropoff, Date (`Today`, `Tomorrow`, `Pick Date`), and Passenger Count (`1–4`), **or** types a natural-language query (e.g., *"Women-only ride from Kahawa Sukari to Westlands tomorrow at 7:30 AM"*) parsed via `Services.AI.parse_commute_query/1`.
2.  **PostGIS Matching:** Finds `open` trips where pickup is within `1,500m` (`st_dwithin`) of `route_polyline`, dropoff is within `1,500m` further along the line (`st_line_locate_point`), and `available_seats >= seats_needed`.
3.  **Swipe Deck (`SwipeCardHook`):** Displays verified driver badge, car details, fuel split, stage fee, and a crisp 1-line **AI Review & Vibe Summary** (`user.ai_review_summary`). Swipe Left (`swiped_left`) or Swipe Right (opens `SeatSelectorComponent`).
4.  **Seat Map & Checkout:** Traveler taps `+` seat hotspots (or `Any Seat`) and taps `Confirm`. Stage fee (`traveler_stage_fee_kes * count`) is deducted in strict order:
    1. `free_traveler_credits`
    2. `wallet_balance_kes`
    3. **M-Pesa STK Push** via Daraja API.
5.  Once paid, booking moves to `pending_driver` and schedules an **Oban delayed job** (`ExpireBookingWorker`) for `15 minutes`.

### E. Driver Acceptance & Oban Auto-Refund
1.  Driver receives Web Push + SMS + live banner alert.
2.  **Accept (`Transit.accept_booking/2`):** Deducts `driver_stage_fee_kes` (from `free_driver_credits`, `wallet_balance_kes`, or STK Push). Inside `Ecto.Multi` (`lock: "FOR UPDATE"`), verifies `selected_seats` are still open, removes them from `open_seat_positions`, decrements `available_seats`, generates a random 4-digit `meetup_pin`, sets `status = :accepted`, cancels the Oban timeout job, and unlocks real-time chat.
3.  **AI Meetup Landmark Tip:** Upon acceptance, an async task posts an AI-generated visual meetup landmark tip into the booking chat (e.g., *"Suggested meetup point: Rubis Petrol Station exit along Thika Superhighway"*).
4.  **Decline or 15-Min Timeout (`Transit.decline_booking/2` & `ExpireBookingWorker`):** Sets `status = :declined` and **atomically refunds `traveler_fee_paid_kes` into `users.wallet_balance_kes`** (or restores promo credit) with a `WalletTransaction` audit record.

### F. Physical Meetup: 4-Digit Handshake PIN & Lipa na Pochi Reveal (`/rides/:booking_id`)
1.  **Anti-Bypass Chat Guard:** While `booking.status == :accepted` (prior to PIN verification), `Chat.send_message/3` runs `Services.AI.screen_chat_message/1` to detect and mask raw Kenyan phone/Pochi numbers (`07...`, `01...`, `+254...`, obfuscated digits) so parties cannot bypass the stage fee before meeting.
2.  At the physical stage, traveler verifies car plate/driver selfie and reads their **4-digit `meetup_pin`** aloud to the driver.
3.  Driver enters the 4 digits on their keypad (`Transit.verify_meetup_pin/3`).
4.  **Atomic Side Effects:**
    *   Validates PIN (max 5 attempts), logs `pin_verified_at` and GPS `meetup_verified_point`, and sets `status = :in_transit`.
    *   Broadcasts `{:pin_verified, booking}` via `Phoenix.PubSub` to traveler's LiveView.
    *   **Traveler Screen Instantly Reveals Lipa na Pochi Card:** Shows driver's `pochi_phone_number`, total fuel share (`fuel_share_price_kes * seats_booked`), One-Tap Copy button, and `Dial *334#` shortcut.
    *   Activates live GPS tracking URL (`/track/:live_share_token`).
5.  **Post-Trip Rating & AI Summary Refresh:** When either party submits a rating/review, `Workers.SummarizeReviewsWorker` (Oban) updates `user.ai_review_summary`.

---

## 4. AI Intelligence Layer Specifications (`Services.AI` & Oban Workers)

All AI calls must use structured JSON outputs (`response_format: %{type: "json_object"}`), enforce strict timeouts (`5_000ms` for interactive LiveView calls, `15_000ms` for Oban background workers), and fail gracefully without ever blocking core booking/payment transactions.

| Feature | Target User | Execution Mode | Input -> Structured JSON Output |
| :--- | :--- | :--- | :--- |
| **1. Vehicle Photo & Plate Extractor** | Driver | LiveView `assign_async/3` on car photo upload | Car image URL -> `%{make_model, color, license_plate, is_clear_photo, confidence}` |
| **2. Safe Stage & Fuel-Split Advisor** | Driver | LiveView `assign_async/3` on route selection | Origin, destination, distance km -> `%{recommended_fuel_min_kes, recommended_fuel_max_kes, safe_landmarks: [String.t()]}` |
| **3. WhatsApp Viral Copy Generator** | Driver | LiveView event `"generate_share_copy"` | Route, time, seats, vibe tags, link -> `%{whatsapp_message}` |
| **4. Natural Language Commute Parser** | Traveler | LiveView event `"ai_search"` | Raw prompt text -> `%{origin_query, destination_query, date_offset_days, time_window, seats_needed, women_only}` |
| **5. Driver Review & Vibe Summarizer** | Traveler | Oban `SummarizeReviewsWorker` (post-rating) | Last 20 review texts + vibe tags -> `%{one_line_summary}` stored in `users.ai_review_summary` |
| **6. Anti-Bypass Chat Guard** | Platform / Both | Synchronous fast check (<400ms regex + LLM fallback) in `Chat.send_message/3` | Message text + `booking.status` -> `%{contains_contact_info, sanitized_content, warning_banner}` |
| **7. Route Demand & Supply Digest** | Admin | Oban Cron Worker (daily 05:00 EAT) | Unmatched route searches + completed trips -> `%{top_underserved_corridors, recommended_promo_actions}` stored in `admin_ai_insights` |
| **8. Dispute & PIN Anomaly Dossier** | Admin | Oban `GenerateDisputeDossierWorker` (on 5th failed PIN or dispute flag) | Booking GPS logs, PIN attempts, chat history -> `%{risk_level, timeline_summary, recommended_action}` |

---

## 5. Detailed Elixir Application Architecture & Modules

```text
lib/
├── virtual_stage/
│   ├── accounts/
│   │   ├── user.ex                 # Schema: phone, pochi_phone_number, kyc_status, wallet_balance_kes, credits, vibe_tags, ai_review_summary
│   │   ├── phone_otp.ex            # Schema: phone_number, otp_hash, expires_at, attempts
│   │   └── accounts.ex             # Context: send_otp/1, verify_otp/2, apply_kyc_webhook/1, update_pochi/2
│   ├── billing/
│   │   ├── platform_setting.ex     # Singleton Schema: driver/traveler stage fees, launch offer flags, ai_features_enabled
│   │   ├── wallet_transaction.ex   # Schema: topup, stage_fee_debit, decline_refund_credit
│   │   └── billing.ex              # Context: get_settings/0, update_settings/1, debit_stage_fee/3, refund_to_wallet/2
│   ├── transit/
│   │   ├── vehicle.ex              # Schema: make_model, color, license_plate, car_photo_url, max_seats, ai_verified_plate
│   │   ├── trip.ex                 # Schema: origin/dest PostGIS points, route_polyline, open_seat_positions, fuel_share_price_kes
│   │   ├── booking.ex              # Schema: selected_seats, meetup_pin, pin_verified_at, status, live_share_token, ai_dispute_dossier
│   │   ├── route_alert.ex          # Schema: unmatched traveler route requests for AI demand forecasting & notifications
│   │   └── transit.ex              # Context: create_trip/2, match_trips/1, request_booking/2, accept_booking/2, decline_booking/2, verify_meetup_pin/3
│   ├── chat/
│   │   ├── message.ex              # Schema: booking_id, sender_id, content, was_redacted_by_ai
│   │   └── chat.ex                 # Context: list_messages/1, send_message/3 (with Anti-Bypass Guard + PubSub broadcast)
│   ├── insights/
│   │   ├── admin_ai_insight.ex     # Schema: insight_date, summary_json, top_corridors
│   │   └── insights.ex             # Context: latest_daily_digest/0, flagged_bookings/0
│   ├── workers/
│   │   ├── expire_booking_worker.ex         # Oban: runs at +15m, auto-declines pending_driver & refunds traveler wallet
│   │   ├── push_notify_worker.ex            # Oban: sends Web Push VAPID + Africa's Talking SMS fallback
│   │   ├── summarize_reviews_worker.ex      # Oban: updates users.ai_review_summary after new rating
│   │   ├── daily_demand_digest_worker.ex    # Oban Cron: analyzes route_alerts vs trips for Admin AI Ops
│   │   └── generate_dispute_dossier_worker.ex # Oban: compiles timeline & recommendation on PIN lock/dispute
│   └── services/
│       ├── ai.ex                   # Req HTTP client for Vision Vehicle Scan, Fuel Advisor, NL Search, Chat Guard, Dossiers
│       ├── africas_talking.ex      # Req HTTP client for SMS OTP & match alerts
│       ├── mpesa_daraja.ex         # Req HTTP client for OAuth token & M-Pesa STK Push
│       └── smile_id.ex             # Signature generation & HMAC webhook verification for 3P Selfie KYC
└── virtual_stage_web/
    ├── controllers/
    │   └── webhook_controller.ex   # POST /webhooks/kyc & POST /webhooks/mpesa
    ├── live/
    │   ├── auth_live/login.ex      # Splash + +254 Phone Input + 6-Digit OTP Verification
    │   ├── kyc_live/verify.ex      # Smile ID Web SDK camera flow + real-time PubSub auto-redirect
    │   ├── traveler_live/
    │   │   ├── explore.ex          # Split-card route finder + AI NL search bar + SwipeCardHook deck
    │   │   └── seat_selector_component.ex # Right-Hand Drive top-down car seat picker modal
    │   ├── driver_live/
    │   │   ├── create_trip.ex      # Virtual stage creator + AI Safe Stage/Fuel advisor + AI WhatsApp copy
    │   │   └── dashboard.ex        # Incoming match requests (Accept/Decline) + active trips
    │   ├── ride_live/active.ex     # Traveler 4-digit PIN display / Driver PIN keypad / Pochi Reveal Card / Guarded Chat
    │   ├── trip_live/
    │   │   ├── public_preview.ex   # WhatsApp OpenGraph share landing page (/trip/:id)
    │   │   └── public_track.ex     # Live GPS tracking map for emergency contacts (/track/:token)
    │   ├── wallet_live/index.ex    # Wallet KES balance, free credits, transaction ledger, M-Pesa STK topup
    │   └── admin_live/
    │       ├── settings.ex         # Admin panel to edit KES stage fees, launch offers & AI toggles
    │       └── insights.ex         # Admin AI Demand Digest & Flagged Booking Dispute Dossiers
    └── components/
        └── ui_components.ex        # Reusable SplitHeader, RouteTimeline, PinBoxes, PochiCard, BottomCTA
```

---

## 6. Database Schema (PostgreSQL + PostGIS)

```sql
CREATE EXTENSION IF NOT EXISTS postgis;

-- 1. Platform Settings (Singleton Config Table for Admin)
CREATE TABLE platform_settings (
  id INT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  driver_stage_fee_kes NUMERIC(10,2) NOT NULL DEFAULT 50.00,
  traveler_stage_fee_kes NUMERIC(10,2) NOT NULL DEFAULT 30.00,
  launch_offer_active BOOLEAN NOT NULL DEFAULT TRUE,
  launch_free_traveler_swipes INT NOT NULL DEFAULT 3,
  launch_free_driver_matches INT NOT NULL DEFAULT 3,
  ai_features_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO platform_settings (id) VALUES (1) ON CONFLICT DO NOTHING;

-- 2. Users Table
CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name TEXT NOT NULL,
  phone_number TEXT UNIQUE NOT NULL,
  pochi_phone_number TEXT, -- Driver's Lipa na Pochi number (strictly hidden until PIN verified)
  role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'admin')),
  gender TEXT CHECK (gender IN ('male', 'female', 'other')),
  avatar_url TEXT,
  vibe_tags TEXT[] NOT NULL DEFAULT '{}',
  ai_review_summary TEXT, -- AI-generated 1-line commuter trust summary
  kyc_status TEXT NOT NULL DEFAULT 'unverified' CHECK (kyc_status IN ('unverified', 'pending', 'verified', 'failed')),
  kyc_provider_ref TEXT,
  verified_org_domain TEXT,
  wallet_balance_kes NUMERIC(10,2) NOT NULL DEFAULT 0.00,
  free_traveler_credits INT NOT NULL DEFAULT 0,
  free_driver_credits INT NOT NULL DEFAULT 0,
  push_subscription JSONB,
  rating_avg NUMERIC(3,2) NOT NULL DEFAULT 5.00,
  rating_count INT NOT NULL DEFAULT 0,
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Phone OTP Codes
CREATE TABLE phone_otps (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  phone_number TEXT NOT NULL,
  otp_hash TEXT NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  attempts INT NOT NULL DEFAULT 0,
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. Vehicles Table
CREATE TABLE vehicles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  make_model TEXT NOT NULL,
  color TEXT NOT NULL,
  license_plate TEXT UNIQUE NOT NULL,
  car_photo_url TEXT NOT NULL,
  ai_verified_plate BOOLEAN NOT NULL DEFAULT FALSE,
  max_seats INT NOT NULL CHECK (max_seats BETWEEN 1 AND 7),
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 5. Trips (Virtual Bus Stops)
CREATE TABLE trips (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  vehicle_id UUID NOT NULL REFERENCES vehicles(id),
  origin_name TEXT NOT NULL,
  origin_point GEOGRAPHY(Point, 4326) NOT NULL,
  destination_name TEXT NOT NULL,
  destination_point GEOGRAPHY(Point, 4326) NOT NULL,
  route_polyline GEOGRAPHY(LineString, 4326) NOT NULL,
  departure_time TIMESTAMPTZ NOT NULL,
  fuel_share_price_kes NUMERIC(10,2) NOT NULL,
  total_seats INT NOT NULL,
  available_seats INT NOT NULL,
  open_seat_positions TEXT[] NOT NULL DEFAULT ARRAY['front_left', 'rear_right', 'rear_left'],
  women_only BOOLEAN NOT NULL DEFAULT FALSE,
  current_lat DOUBLE PRECISION,
  current_lng DOUBLE PRECISION,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'full', 'in_progress', 'completed', 'cancelled')),
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_trips_route_polyline ON trips USING GIST (route_polyline);

-- 6. Bookings (Swipes, Seat Positions & Handshake PIN)
CREATE TABLE bookings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  trip_id UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
  traveler_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  seats_booked INT NOT NULL DEFAULT 1,
  selected_seats TEXT[] NOT NULL DEFAULT '{}',
  pickup_point GEOGRAPHY(Point, 4326) NOT NULL,
  dropoff_point GEOGRAPHY(Point, 4326) NOT NULL,
  traveler_fee_paid_kes NUMERIC(10,2) NOT NULL,
  driver_fee_paid_kes NUMERIC(10,2) NOT NULL DEFAULT 0.00,
  payment_source TEXT CHECK (payment_source IN ('free_credit', 'wallet', 'mpesa_stk')),
  mpesa_checkout_request_id TEXT,
  meetup_pin CHAR(4),
  pin_attempts INT NOT NULL DEFAULT 0,
  pin_verified_at TIMESTAMPTZ,
  meetup_verified_point GEOGRAPHY(Point, 4326),
  ai_dispute_dossier JSONB,
  status TEXT NOT NULL DEFAULT 'pending_payment' CHECK (
    status IN ('swiped_left', 'pending_payment', 'pending_driver', 'accepted', 'in_transit', 'declined', 'completed', 'cancelled')
  ),
  live_share_token UUID NOT NULL DEFAULT gen_random_uuid(),
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(trip_id, traveler_id)
);

-- 7. Wallet Ledger
CREATE TABLE wallet_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  booking_id UUID REFERENCES bookings(id),
  amount_kes NUMERIC(10,2) NOT NULL,
  type TEXT NOT NULL CHECK (type IN ('topup', 'stage_fee_debit', 'decline_refund_credit')),
  description TEXT,
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. Messages
CREATE TABLE messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES users(id),
  content TEXT NOT NULL,
  was_redacted_by_ai BOOLEAN NOT NULL DEFAULT FALSE,
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 9. Route Alerts (Unmatched Traveler Searches for AI Demand Forecasting)
CREATE TABLE route_alerts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  traveler_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  origin_name TEXT NOT NULL,
  origin_point GEOGRAPHY(Point, 4326) NOT NULL,
  destination_name TEXT NOT NULL,
  destination_point GEOGRAPHY(Point, 4326) NOT NULL,
  desired_time TIMESTAMPTZ NOT NULL,
  fulfilled BOOLEAN NOT NULL DEFAULT FALSE,
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 10. Admin AI Insights (Daily Demand & Supply Gap Digests)
CREATE TABLE admin_ai_insights (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  insight_date DATE UNIQUE NOT NULL,
  summary_markdown TEXT NOT NULL,
  top_corridors JSONB NOT NULL DEFAULT '[]',
  inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

---

## 7. Strict UI/UX Design Guardrails (AI Agent Enforcement Rules)

The AI coding agent **must** enforce every visual and ergonomic rule below across all HEEx templates and JS Hooks:

### 1. Color Palette & Typography
*   **Exact Color Tokens:**
    *   `brand-cyan`: `#6EC6E2` (Top split-header cards, active date tabs, selected passenger circles, seat map `+` hotspots, Confirm CTA on seat map).
    *   `brand-slate`: `#3E4C5E` (Primary pill CTAs, primary headings, high-contrast icons).
    *   `callout-navy`: `#1E293B` (Dark slate instructional callout box on seat selector).
    *   `surface-white`: `#FFFFFF` over `#F8FAFC` app background; muted captions `#94A3B8`.
*   **Fonts:** Load `Plus Jakarta Sans` (headings/buttons) and `Inter` (body/tabular numbers `tabular-nums`) in `root.html.heex`. Never render text smaller than `12px` (`text-xs`).

### 2. Mobile-First Layout & Viewport Discipline
*   **Device Frame:** Render every screen inside `max-w-[430px] mx-auto min-h-[100dvh] bg-[#F8FAFC] relative overflow-x-hidden shadow-2xl`.
*   **Dynamic Height:** Never use `h-screen` or `100vh`. Always use `min-h-[100dvh]` and `pb-[env(safe-area-inset-bottom)]`.
*   **Split-Card Signature Layout:** Core screens (`/explore`, `/trip/:id`, `/rides/:booking_id`) must use two vertical zones:
    *   **Top Cyan Zone:** `bg-[#6EC6E2] text-white rounded-b-[32px] px-6 pt-6 pb-8 shadow-sm`
    *   **Bottom White Zone:** `bg-white rounded-t-[32px] -mt-4 px-6 pt-7 pb-8 flex-1 flex flex-col justify-between`

### 3. Touch Targets & Input Ergonomics
*   **Minimum Tap Size (`44px × 44px`):** Every button, seat circle (`w-12 h-12`), passenger count circle (`w-11 h-11`), and swipe action button must be at least `44px × 44px` with `8px` minimum gap.
*   **Thumb-Zone CTAs:** Primary buttons sit at the bottom (`rounded-full py-4 w-full font-semibold text-base shadow-md active:scale-[0.98] transition-transform`).
*   **Mobile Keyboards:** Phone, OTP, and 4-digit PIN inputs must use `inputmode="numeric"`, `autocomplete="one-time-code"`, and `text-base` (`16px` minimum to prevent iOS Safari focus zoom).

### 4. Key Screen Component Specs
*   **Connected Route Timeline (`<.route_timeline>`):** Vertical line (`border-l-2 border-white/60`) linking hollow Origin circle (`○`) to solid Destination dot (`●`), with a floating white circular Swap button (`w-10 h-10 rounded-full bg-white text-[#3E4C5E] shadow-md`) on the right edge.
*   **Right-Hand Drive Top-Down Seat Map (`SeatSelectorComponent`):**
    *   Left half (`w-[54%]`): Clean top-down car interior graphic with the verified **Driver's avatar anchored in the Front-Right seat**.
    *   Hotspots (`w-12 h-12 rounded-full`): Overlaid on `front_left`, `rear_right`, `rear_middle`, and `rear_left`. Open seats = `bg-[#6EC6E2] text-white` with bold `+` icon; Selected = traveler's circular avatar with `ring-4 ring-[#6EC6E2]`; Booked = confirmed passenger avatar (`pointer-events-none`).
    *   Right half: *"Pick Your Seat"* title, dark `bg-[#1E293B]` callout box (*"Are you choosey? Tap a + spot to pick where you sit"*), live KES stage fee & Pochi fuel breakdown, `Any Seat` quick-pick link, and full-width `bg-[#6EC6E2]` `Confirm` button.
*   **Swipe Deck (`SwipeCardHook`):** Render only the top 2 cards in DOM. Display the driver's 1-line `ai_review_summary` pill cleanly below their rating. Support touch drag gestures *plus* explicit bottom circular `Pass (✕)` and `Match (✓)` buttons.
*   **4-Digit PIN & Lipa na Pochi Reveal (`RideLive.Active`):**
    *   Traveler PIN rendered in 4 distinct boxes (`w-14 h-16 rounded-2xl bg-[#F1F5F9] border-2 border-[#6EC6E2] text-3xl font-bold text-[#3E4C5E]`).
    *   Upon PIN verification, smoothly reveal the **Lipa na Pochi Payment Card** with Driver's Pochi number, total fuel split, `Copy Pochi Number` button (with `"Copied!"` toast), and `Dial *334#` shortcut.
*   **Subtle Non-Intrusive AI UX:** Never make AI features feel like a noisy chatbot. Render AI suggestions (Fuel-Split range, Safe Stage pills, WhatsApp share copy, and NL Search bar) as sleek native chips and cards inside the Cyan/Slate design system.
*   **Zero Dead-Ends:** Use `phx-disable-with` on all submits, pulsing skeleton cards while loading, and actionable empty states (*"No stages open right now"* + *"Notify Me"* button that creates a `route_alert` record).

---

## 8. Step-by-Step Build Execution Plan

Execute in this strict order:
1.  **Phase 1 — Project & PWA Setup:** Run `mix phx.new virtual_stage --binary-id`. Add `:geo_postgis`, `:oban`, `:req`, `:web_push_encryption`, `:bcrypt_elixir`. Configure `Postgrex.Types` with `Geo.PostGIS.Extension`, `manifest.json`, `sw.js`, Google Fonts (`Plus Jakarta Sans` & `Inter`), and custom Tailwind color tokens.
2.  **Phase 2 — Database & Atomic Contexts:** Create all 10 Ecto migrations (Section 6). Build `Accounts`, `Billing`, `Transit`, `Chat`, and `Insights` contexts with `Ecto.Multi` row-locking (`FOR UPDATE`), PostGIS route matching, 4-digit PIN generation, and `ExpireBookingWorker` Oban auto-refunds.
3.  **Phase 3 — Applied AI Service & Oban Intelligence Workers:** Implement `Services.AI` (`extract_vehicle_details/1`, `suggest_stage_and_fuel/3`, `generate_whatsapp_copy/1`, `parse_commute_query/1`, `screen_chat_message/1`) and Oban workers (`SummarizeReviewsWorker`, `DailyDemandDigestWorker`, `GenerateDisputeDossierWorker`).
4.  **Phase 4 — Auth, Smile ID KYC & Admin AI/Pricing Center:** Implement `AuthLive.Login` + `Services.AfricasTalking`, `KycLive.Verify` + `SmileIdHook` + `WebhookController.smile_id/2`, `AdminLive.Settings`, and `AdminLive.Insights`.
5.  **Phase 5 — Driver Virtual Stage, AI Vehicle Scan & WhatsApp OpenGraph:** Build `DriverLive.CreateTrip` (AI car photo auto-fill, Google Places, AI fuel/stage advisor, open seat toggles, Pochi validation, AI WhatsApp share copy) and `TripLive.PublicPreview` with dynamic OpenGraph `<meta>` tags.
6.  **Phase 6 — Traveler AI Search, Swipe Deck, Top-Down Seat Map & M-Pesa STK:** Build `TravelerLive.Explore` (with NL search bar + `SwipeCardHook`), `SeatSelectorComponent` (Right-Hand Drive), `WalletLive.Index`, and `Services.MpesaDaraja` + `WebhookController.mpesa_stk/2`.
7.  **Phase 7 — 4-Digit PIN Handshake, Guarded Chat, Pochi Reveal & Live GPS:** Build `RideLive.Active` (Traveler PIN display, Driver PIN keypad, `PubSub` Pochi card reveal, AI-guarded LiveView chat) and `TripLive.PublicTrack` (`GeoTrackerHook`).

---

## 9. Security, Privacy & Concurrency Guardrails
*   **Zero Premature Pochi or PIN Exposure:** Never load or assign `driver.pochi_phone_number` into the traveler's LiveView socket assigns until `booking.pin_verified_at != nil`. Never assign `booking.meetup_pin` into the driver's LiveView socket assigns.
*   **Anti-Bypass Chat Enforcement:** Run `Services.AI.screen_chat_message/1` on every message sent while `booking.status == :accepted` to redact phone/Pochi numbers prior to physical PIN verification.
*   **Seat-Level Concurrency:** `Transit.accept_booking/2` must lock the `trips` row (`FOR UPDATE`) and verify `booking.selected_seats` are still present in `trip.open_seat_positions` before confirming.
*   **PIN Brute-Force Lock & AI Dispute Trigger:** Lock PIN verification on a booking after `5` failed attempts (`pin_attempts >= 5`) and automatically enqueue `Workers.GenerateDisputeDossierWorker`.
*   **Idempotent Webhooks & Resilient AI:** Verify HMAC signatures (Smile ID) and `CheckoutRequestID` uniqueness (M-Pesa Daraja) inside database transactions. Wrap all `Services.AI` HTTP requests in `try/rescue` with strict timeouts so external AI latency never disrupts core transit operations.
