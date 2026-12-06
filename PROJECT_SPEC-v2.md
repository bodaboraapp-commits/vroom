# MASTER AI CODING AGENT PROMPT & PROJECT SPECIFICATION

> **SYSTEM INSTRUCTIONS FOR AI CODING AGENT (Cursor / Windsurf / Claude Code / Cline):**
> You are a Principal Elixir / Phoenix LiveView, Geospatial & Applied AI Systems Engineer. Read this entire `PROJECT_SPEC.md` carefully before writing any code. Build **Virtual Stage**, a mobile-first Progressive Web App (PWA) for commuter carpooling in Kenya, strictly adhering to the Elixir/Phoenix architecture, PostGIS geospatial queries, `Ecto.Multi` concurrency rules, Oban background workers, multimodal AI intelligence pipelines, security boundaries, and the exact Cyan/Slate UI Design Guardrails defined below.
> **Execution Rule:** Build strictly phase-by-phase (Section 8). Write complete, production-ready Elixir, HEEx, SQL, and JS Hook code. Never leave `TODO` placeholders, stubbed webhooks, or mock database logic.
> **Compatibility Rule:** Every LiveView template, JS Hook and PWA asset must satisfy the browser/device support matrix, permission fallbacks and connectivity rules in **Section 10**. A screen that only works in Chrome on a fast connection is considered incomplete.

---

## 1. Project Overview & Core Business Model
**Product Name:** Virtual Stage
**Concept:** A high-trust, AI-assisted, gamified carpooling and commuter matchmaking Progressive Web App (PWA) ("Tinder for Public Transit") built for Kenyan commuter corridors (e.g., Ruiru, Thika Road, Mombasa Road, Waiyaki Way to Nairobi CBD).
*   **Drivers** create "Virtual Bus Stops" (scheduled trips along fixed routes with selectable seats, AI-recommended fuel splits, and safe stage landmarks).
*   **Travelers** input their pickup/dropoff (or search via natural language), filter by route and commuter preferences ("vibes"), swipe right on matching verified drivers, and pick their exact seat on a Right-Hand Drive top-down car seat map.
*   **Zero-Escrow Matchmaking Fee Model:**
    *   The platform **never holds or processes fuel money**.
    *   The platform collects only **matchmaking fees**: a fixed **rider matchmaking fee** per booking/seat, plus a **non-refundable virtual-stage fee per trip** from the driver to publish/activate the stage (configured dynamically by Admin in KES).
    *   There is **no driver acceptance fee** in the target model; accepting a match is free for the driver.
    *   The driver shows the per-seat fuel share and **Lipa na Pochi (Pochi la Biashara)** number; the traveler pays the driver directly *only* after meeting physically and verifying the **4-digit Handshake PIN**. Vroom does not process, collect, hold or reconcile that fuel share.
    *   If a driver declines or fails to respond within **15 minutes**, the traveler's paid matchmaking fee automatically converts into **in-app wallet credits** (`wallet_balance_kes`) for instant reuse.
    *   Matching is **successful/ends** when the driver accepts after the rider has paid; the handshake PIN makes matching **complete**; the ride is **complete** when the rider’s geolocation reaches the destination stage.

---

## 2. Tech Stack & Dependencies
*   **Language & Framework:** Elixir `1.17+` / Phoenix `1.7+` with **Phoenix LiveView** (`--binary-id` UUID primary keys).
*   **Frontend & PWA:** Tailwind CSS + Alpine.js / Phoenix JS Hooks (`phx-hook`) + `manifest.json` + Service Worker (`sw.js`) + Web Push VAPID (`web_push_encryption`).
*   **Browser & Device Targets (Section 10):** Android Chrome `110+` (primary market), Samsung Internet, Brave and Opera/Opera Mini (with a data-saver warning banner if WebSockets/JS are stripped); iOS Mobile Safari `16.4+` (Web Push and home-screen PWA support) plus WebKit-based iOS browsers (Chrome/Firefox on iOS); desktop Chrome, Edge, Safari and Firefox rendering the centered `max-w-[430px]` mobile frame.
*   **Cross-Browser Fallback Layer (Section 10):** feature-detected hardware APIs (camera, geolocation, clipboard, USSD), a `PwaInstallHook` for Android `beforeinstallprompt` and iOS "Add to Home Screen" guidance, client-side `<canvas>` image compression, a LiveView reconnection pill, and a service-worker offline shell (`offline.html`). No unguarded `navigator.*` or `window.*` API may be called.
*   **Database & Geospatial:** PostgreSQL `16+` with **PostGIS** + **Ecto** + **`geo_postgis`** (`~> 3.7`).
*   **Background Jobs & Timers:** **Oban** (`~> 2.18`) for 15-minute booking expiration & auto-wallet refunds, SMS dispatching, AI review summarization, and daily demand forecasting.
*   **Real-Time PubSub:** `Phoenix.PubSub` for live GPS coordinates, real-time chat with AI anti-bypass guarding, and instant Lipa na Pochi card reveal upon PIN verification.
*   **Applied AI Layer:** Structured LLM & Vision API integration via Elixir **`Req`** (`~> 0.5`) (compatible with OpenAI / Gemini multimodal endpoints) executed non-blockingly via LiveView `assign_async/3` and Oban workers.
*   **3P Biometric Selfie KYC:** **Smile ID** (SmartSelfie™ + National ID/DL Web SDK) via JS Hook + HMAC-verified webhook (`POST /webhooks/kyc`) for instant automated approval (`verified` / `failed`).
*   **Payments (Matchmaking Fees Only):** **Safaricom Daraja API** (M-Pesa STK Push) via `Req` for wallet top-ups, rider matchmaking fees and non-refundable driver virtual-stage fees. Fuel share is never processed.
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
3.  **3P Selfie Verification (`/verify`):** Required before creating driver trips; optional trust badge for travelers. Mounts **Smile ID Web SDK** (`navigator.mediaDevices.getUserMedia`) for live selfie + National ID/DL match. The camera step is feature-detected: on HTTPS it uses `getUserMedia`, handles `NotAllowedError` / `NotFoundError` with actionable copy, and always offers a `<input type="file" accept="image/*" capture="environment">` fallback for older Android WebViews and desktop (Section 10.3). Smile ID webhook (`POST /webhooks/kyc`) updates `kyc_status = :verified` and broadcasts via `PubSub` to advance the UI automatically.
4.  **AI-Assisted Driver Vehicle & Pochi Setup:**
    *   Driver snaps a photo of their vehicle (camera hook, else file input; downscaled client-side to max `1280px` wide JPEG quality `0.8` before upload — Section 10.6); **Vision AI (`Services.AI.extract_vehicle_details/1`)** auto-fills Make, Model, Color, and Kenyan License Plate (`KCA 123X`), verifies photo clarity, and flags duplicate plates.
    *   Driver registers their **Lipa na Pochi phone number** (`pochi_phone_number`).

### C. Driver Flow: Creating a "Virtual Bus Stop" (`/driver/create`)
1.  Selects Origin ("Virtual Stage") and Destination via Google Places JS Hook, with a manual stage picker fallback (Section 10.3) when GPS/Places is denied, times out or is unavailable.
2.  **AI Safe Stage & Fuel-Split Advisor (`assign_async`):** Suggests well-lit, traffic-safe pickup landmarks (e.g., Shell/Rubis petrol stations, footbridges, malls) along the corridor and recommends an optimal KES fuel-split range based on route distance.
3.  Toggles open seat positions on Right-Hand Drive layout (`front_left`, `rear_right`, `rear_middle`, `rear_left`) and sets Departure Time.
4.  The driver sets the per-seat fuel share (display only) and pays a **non-refundable virtual-stage fee per trip** to publish/activate the stage. Accepting a match does not charge a driver fee.
5.  **AI WhatsApp Viral Copy Generator:** Generates a one-tap shareable WhatsApp group message tailored to the route, departure time, and driver vibe tags alongside the OpenGraph link (`/trip/:id`).

### D. Traveler Flow: Smart Search, Swipe Deck & Top-Down Seat Map (`/explore`)
1.  Traveler inputs Pickup, Dropoff, Date (`Today`, `Tomorrow`, `Pick Date`), and Passenger Count (`1–4`), **or** types a natural-language query (e.g., *"Women-only ride from Kahawa Sukari to Westlands tomorrow at 7:30 AM"*) parsed via `Services.AI.parse_commute_query/1`.
2.  **PostGIS Matching:** Finds `open` trips where pickup is within `1,500m` (`st_dwithin`) of `route_polyline`, dropoff is within `1,500m` further along the line (`st_line_locate_point`), and `available_seats >= seats_needed`.
3.  **Swipe Deck (`SwipeCardHook`):** Displays verified driver badge, car details, display-only fuel share, rider matchmaking fee, and a crisp 1-line **AI Review & Vibe Summary** (`user.ai_review_summary`). Swipe Left (`swiped_left`) or Swipe Right (opens `SeatSelectorComponent`).
4.  **Seat Map & Checkout:** Traveler taps `+` seat hotspots (or `Any Seat`) and taps `Confirm`. Rider matchmaking fee (`traveler_stage_fee_kes * count`) is deducted in strict order:
    1. `free_traveler_credits`
    2. `wallet_balance_kes`
    3. **M-Pesa STK Push** via Daraja API.
5.  Once paid, booking moves to `pending_driver` and schedules an **Oban delayed job** (`ExpireBookingWorker`) for `15 minutes`.

### E. Driver Acceptance & Oban Auto-Refund
1.  Driver receives Web Push + SMS + live banner alert. Push is attempted only after feature detection; if `push_subscription` is `nil` or the push service returns `410 Gone`, `PushNotifyWorker` falls back to Africa's Talking SMS for **Match Request Received**, **Match Accepted** and **PIN Verified** (Section 10.4).
2.  **Accept (`Transit.accept_booking/2`):** No driver acceptance fee in the target model (the non-refundable virtual-stage fee is collected at publish/activation instead). Inside `Ecto.Multi` (`lock: "FOR UPDATE"`), verifies `selected_seats` are still open, removes them from `open_seat_positions`, decrements `available_seats`, generates a random 4-digit `meetup_pin`, sets `status = :accepted`, cancels the Oban timeout job, and unlocks real-time chat.
3.  **AI Meetup Landmark Tip:** Upon acceptance, an async task posts an AI-generated visual meetup landmark tip into the booking chat (e.g., *"Suggested meetup point: Rubis Petrol Station exit along Thika Superhighway"*).
4.  **Decline or 15-Min Timeout (`Transit.decline_booking/2` & `ExpireBookingWorker`):** Sets `status = :declined` and **atomically refunds `traveler_fee_paid_kes` into `users.wallet_balance_kes`** (or restores promo credit) with a `WalletTransaction` audit record.

### F. Physical Meetup: 4-Digit Handshake PIN & Lipa na Pochi Reveal (`/rides/:booking_id`)
1.  **Anti-Bypass Chat Guard:** While `booking.status == :accepted` (prior to PIN verification), `Chat.send_message/3` runs `Services.AI.screen_chat_message/1` to detect and mask raw Kenyan phone/Pochi numbers (`07...`, `01...`, `+254...`, obfuscated digits) so parties cannot bypass the stage fee before meeting.
2.  At the physical stage, traveler verifies car plate/driver selfie and reads their **4-digit `meetup_pin`** aloud to the driver.
3.  Driver enters the 4 digits on their keypad (`Transit.verify_meetup_pin/3`).
4.  **Atomic Side Effects:**
    *   Validates PIN (max 5 attempts), logs `pin_verified_at` and GPS `meetup_verified_point`, and sets `status = :in_transit`.
    *   Broadcasts `{:pin_verified, booking}` via `Phoenix.PubSub` to traveler's LiveView.
    *   **Traveler Screen Instantly Reveals Lipa na Pochi Card:** Shows driver's `pochi_phone_number`, total fuel share (`fuel_share_price_kes * seats_booked`), a One-Tap Copy button (Clipboard API with `document.execCommand('copy')` fallback), and a `Dial *334#` shortcut that renders `href="tel:*334#"` on mobile and a "Dial *334# on your phone" helper badge on desktop (Section 10.3).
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
        └── ui_components.ex        # SplitHeader, RouteTimeline, PinBoxes, PochiCard, BottomCTA,
                                    # ConnectionStatusPill, PwaInstallBanner, IosInstallModal, UssdHelperBadge

assets/js/hooks/
├── pwa_install.js        # Android beforeinstallprompt + iOS A2HS modal state
├── swipe_card.js         # pointer/touch swipe deck (top 2 cards, passive listeners)
├── camera_capture.js     # getUserMedia + NotAllowedError/NotFoundError/file fallback
├── geo_tracker.js        # geolocation timeout + manual stage/Places fallback
├── pochi_copy.js         # Clipboard API + document.execCommand('copy') fallback
└── image_compress.js     # <canvas> downscale to 1280px / JPEG 0.8 before upload

priv/static/
├── manifest.json         # display standalone, portrait, maskable 192/512 icons, theme #6EC6E2
├── sw.js                 # app shell + fonts + offline.html cache strategy
└── offline.html          # static offline fallback (no PII, no auth state)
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

### 5. Cross-Browser Install, Permission & Connectivity UI
*   **Reconnection pill (never a dead end):** Wire LiveView's `phx-disconnected` / `phx-connected` events to a non-intrusive top pill (`fixed top-4 inset-x-4 z-[60] mx-auto max-w-[430px] rounded-full bg-[#1E293B] text-white text-xs font-semibold py-2 px-4 shadow-lg`) reading **"Reconnecting to Virtual Stage…"**. The pill must never block the current screen or discard form state; hide it automatically once the socket reconnects.
*   **Install banner (Android/Chromium):** Dismissible banner above the bottom navigation reading **"Install Virtual Stage app"** with `Install` and `Later` actions, shown only after the deferred `beforeinstallprompt` event is captured. Suppress it when `display-mode: standalone` matches or the user dismissed it (persist `vs_install_dismissed` for 14 days in `localStorage`).
*   **iOS Add-to-Home-Screen guidance:** iOS Safari never fires `beforeinstallprompt`. Detect iOS + `window.navigator.standalone === false` and render a tailored modal/card with the Safari **Share (⍐) → "Add to Home Screen" → Add** steps, plus a "Not on Safari?" note. Never show the Android install button on iOS.
*   **Data-saver / no-JS banner:** When Opera Mini or a data-saving proxy strips WebSockets/JS, render a slim `<noscript>`/connection banner: **"Data-saving mode detected — open in Chrome or Safari for live seats."** Static public pages (`/trip/:id`, `/track/:token`) must still render server-side.
*   **Camera & permission screens:** Always pair a live camera attempt with a visible file-input fallback and retry action. Permission copy must explain HTTPS, browser settings and the fallback; a denied camera can never block trip creation or KYC submission.
*   **Geolocation fallback UI:** If `getCurrentPosition` is denied or times out indoors, show **"Search for your stage"** (manual stage picker / Google Places search) instead of an error-only state. Never block checkout, tracking or trip creation on GPS.
*   **Clipboard & USSD helpers:** Copy actions show a `"Copied!"` toast; if the Clipboard API fails, the `execCommand('copy')` path must still work. Mobile viewports render `href="tel:*334#"`; desktop viewports render a **"Dial *334# on your phone"** helper badge instead of a dead `tel:` link.
*   **Text and targets:** Compatibility UI must obey the same rules as every other screen: `text-xs` minimum (`12px`), `44px × 44px` tap targets, `min-h-[100dvh]` (never `100vh`), and the centered `max-w-[430px]` frame on desktop.

---

## 8. Step-by-Step Build Execution Plan

Execute in this strict order:
1.  **Phase 1 — Project, PWA Setup & Compatibility Shell:** Run `mix phx.new virtual_stage --binary-id`. Add `:geo_postgis`, `:oban`, `:req`, `:web_push_encryption`, `:bcrypt_elixir`. Configure `Postgrex.Types` with `Geo.PostGIS.Extension`, self-hosted Google Fonts (`Plus Jakarta Sans` & `Inter`), and custom Tailwind color tokens. Create `manifest.json` (`display: "standalone"`, `orientation: "portrait"`, maskable `192x192` and `512x512` icons, `theme_color: "#6EC6E2"`), `sw.js` (app shell + fonts + `/offline.html` caching; never cache `/live`), `offline.html`, the `PwaInstallHook` (Android `beforeinstallprompt` banner + iOS `navigator.standalone` A2HS modal), the connection-status pill, and the `<noscript>`/data-saver banner (Section 10).
2.  **Phase 2 — Database & Atomic Contexts:** Create all 10 Ecto migrations (Section 6). Build `Accounts`, `Billing`, `Transit`, `Chat`, and `Insights` contexts with `Ecto.Multi` row-locking (`FOR UPDATE`), PostGIS route matching, 4-digit PIN generation, and `ExpireBookingWorker` Oban auto-refunds. Implement `PushNotifyWorker` critical-alert delivery with the Web Push → Africa's Talking SMS fallback contract (`push_subscription` nil or `410 Gone`, Section 10.4).
3.  **Phase 3 — Applied AI Service & Oban Intelligence Workers:** Implement `Services.AI` (`extract_vehicle_details/1`, `suggest_stage_and_fuel/3`, `generate_whatsapp_copy/1`, `parse_commute_query/1`, `screen_chat_message/1`) and Oban workers (`SummarizeReviewsWorker`, `DailyDemandDigestWorker`, `GenerateDisputeDossierWorker`). AI image inputs must accept the client-compressed upload (Section 10.6) and no AI feature may assume camera/GPS availability; every AI call keeps the local fallback so slow 3G or a missing provider never blocks a booking.
4.  **Phase 4 — Auth, Smile ID KYC & Admin AI/Pricing Center:** Implement `AuthLive.Login` + `Services.AfricasTalking`, `KycLive.Verify` + `SmileIdHook` + `WebhookController.smile_id/2`, `AdminLive.Settings`, and `AdminLive.Insights`. Wire the camera permission flow (HTTPS check, `NotAllowedError`/`NotFoundError` copy, file-input fallback — Section 10.3) and the push-permission flow (feature detection, iOS "install first" reminder, SMS fallback messaging — Section 10.4).
5.  **Phase 5 — Driver Virtual Stage, AI Vehicle Scan & WhatsApp OpenGraph:** Build `DriverLive.CreateTrip` (AI car photo auto-fill with camera/file-input fallback and `<canvas>` compression, Google Places with manual stage fallback, AI fuel/stage advisor, open seat toggles, Pochi validation, AI WhatsApp share copy) and `TripLive.PublicPreview` with dynamic OpenGraph `<meta>` tags and a server-rendered (no-JS) share preview.
6.  **Phase 6 — Traveler AI Search, Swipe Deck, Top-Down Seat Map & M-Pesa STK:** Build `TravelerLive.Explore` (with NL search bar + `SwipeCardHook` using pointer/touch events with passive listeners and graceful mouse/keyboard support), `SeatSelectorComponent` (Right-Hand Drive), `WalletLive.Index`, and `Services.MpesaDaraja` + `WebhookController.mpesa_stk/2`. Include the Reconnecting pill, form-state preservation on flaky 3G/4G, the clipboard fallback and the desktop USSD helper badge (Sections 10.3 and 10.5).
7.  **Phase 7 — 4-Digit PIN Handshake, Guarded Chat, Pochi Reveal & Live GPS:** Build `RideLive.Active` (Traveler PIN display, Driver PIN keypad, `PubSub` Pochi card reveal, AI-guarded LiveView chat) and `TripLive.PublicTrack` (`GeoTrackerHook` with `enableHighAccuracy: true`, `timeout: 10000`, manual search fallback if GPS is denied/times out, and a server-rendered map for emergency contacts on low-end browsers).
8.  **Phase 8 — Cross-Browser & Device Compatibility Gate (Section 10):** Run the Section 10.8 acceptance matrix on Android Chrome `110+`, Samsung Internet, Brave, Opera/Opera Mini (data saver), iOS Safari `16.4+` (browser tab and installed), iOS Chrome/Firefox (WebKit), and desktop Chrome/Edge/Safari/Firefox. Verify install prompts, camera/file fallback, geolocation denial/timeout fallback, clipboard fallback, USSD helper, push/SMS fallback, reconnection pill, offline page and 3G-throttled image compression before sign-off.
9.  **Phase 9 — Carbon & Impact Engine (Section 11):** Add the impact migration (users/bookings/platform_settings), `VirtualStage.Impact`, atomic `Transit.complete_booking/2` credits, the post-trip Green Receipt + Web Share, eco badges, wallet milestone widget, and the Admin Climate & ESG dashboard/CSV export. Verify the CO₂ maths, `FOR UPDATE` increments on both users, metric-ton aggregates, and CSV grouping by `verified_org_domain`.

---

## 9. Security, Privacy & Concurrency Guardrails
*   **Zero Premature Pochi or PIN Exposure:** Never load or assign `driver.pochi_phone_number` into the traveler's LiveView socket assigns until `booking.pin_verified_at != nil`. Never assign `booking.meetup_pin` into the driver's LiveView socket assigns.
*   **Anti-Bypass Chat Enforcement:** Run `Services.AI.screen_chat_message/1` on every message sent while `booking.status == :accepted` to redact phone/Pochi numbers prior to physical PIN verification.
*   **Seat-Level Concurrency:** `Transit.accept_booking/2` must lock the `trips` row (`FOR UPDATE`) and verify `booking.selected_seats` are still present in `trip.open_seat_positions` before confirming.
*   **PIN Brute-Force Lock & AI Dispute Trigger:** Lock PIN verification on a booking after `5` failed attempts (`pin_attempts >= 5`) and automatically enqueue `Workers.GenerateDisputeDossierWorker`.
*   **Idempotent Webhooks & Resilient AI:** Verify HMAC signatures (Smile ID) and `CheckoutRequestID` uniqueness (M-Pesa Daraja) inside database transactions. Wrap all `Services.AI` HTTP requests in `try/rescue` with strict timeouts so external AI latency never disrupts core transit operations.
*   **Secure-Context Permission Handling:** Camera, geolocation, clipboard and push APIs may only be requested from an explicit user gesture on an HTTPS origin. Every call is feature-detected and wrapped in `try/rescue` / error-callback handling, so a denied permission can never crash a LiveView or block a booking (Section 10.3).
*   **No PII in Client Caches:** The service worker caches only static app-shell assets (`/`, `/offline.html`, fonts, hashed CSS/JS). Booking data, PINs, Pochi numbers, GPS coordinates and auth/session state are never written to `CacheStorage` or `localStorage` (Section 10.7).

---

## 10. Web App, Cross-Browser & Device Compatibility Guardrails

These rules are **mandatory** for every LiveView template, JS Hook, service-worker
asset and API integration. The product is used on budget Android phones on 3G
along Thika Road, Mombasa Road and Waiyaki Way, and on iPhones in Nairobi CBD.
A feature that only works in one browser or on a fast connection is a defect.

### 10.1 Supported Browsers, Engines & Device Matrix

| Platform | Browser | Minimum / Notes | Required behavior |
| :--- | :--- | :--- | :--- |
| Android (primary) | Chrome for Android | `v110+`, Chromium engine | Full PWA, Web Push, camera, GPS, clipboard, install banner |
| Android | Samsung Internet | Current Chromium-based release | Same as Chrome; verify clipboard + install prompt |
| Android | Brave | Current Chromium release | Same as Chrome; verify shields do not strip WebSockets |
| Android | Opera / Opera Mini | Current | Full in Opera; **data-saver warning banner** if WebSockets/JS are stripped (Opera Mini) |
| iOS | Mobile Safari | **iOS 16.4+** for Web Push + home-screen PWA | Full app in Safari; push only after "Add to Home Screen" |
| iOS | Chrome / Firefox on iOS | Current (WebKit engine only) | Must work identically to Safari; no Chromium-only APIs |
| Desktop | Chrome, Edge | Current | Centered `max-w-[430px]` frame; install prompt optional |
| Desktop | Safari, Firefox | Current | Centered frame; `tel:` shows the desktop "Dial *334#" helper |

*   **Feature floor:** the JS bundle targets ES2020 (matching the Phoenix esbuild
    target); every API is feature-detected before use and every hook must
    degrade to a working fallback when the API is missing.
*   **Real-time floor:** if the WebSocket cannot connect, LiveView must fall back
    to its long-poll transport; if even that fails, static pages (public preview
    and public tracker) must still render server-side.
*   **Unsupported browsers:** show a non-blocking notice with a link to the
    supported list; never render a blank screen.

### 10.2 PWA Installation (Android) & iOS Safari "Add to Home Screen"

**Manifest requirements (exact):**

```json
{
  "name": "Virtual Stage — commute together",
  "short_name": "Virtual Stage",
  "start_url": "/",
  "scope": "/",
  "display": "standalone",
  "orientation": "portrait",
  "background_color": "#F8FAFC",
  "theme_color": "#6EC6E2",
  "icons": [
    { "src": "/images/pwa-192.png", "sizes": "192x192", "type": "image/png", "purpose": "any" },
    { "src": "/images/pwa-512.png", "sizes": "512x512", "type": "image/png", "purpose": "any" },
    { "src": "/images/pwa-maskable-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable" }
  ]
}
```

*   **Android/Chromium:** register a `PwaInstallHook` that captures and defers
    `beforeinstallprompt`, then renders a clean dismissible **"Install Virtual
    Stage App"** banner. `Install` calls `deferredPrompt.prompt()` and records the
    `userChoice` outcome; `Later` persists `vs_install_dismissed` for 14 days.
    Suppress the banner when `window.matchMedia('(display-mode: standalone)').matches`.
*   **iOS Safari:** `beforeinstallprompt` does not exist. Detect iOS via UA and
    `window.navigator.standalone`; when it is `false`, render the tailored
    **Share (⍐) → "Add to Home Screen" → Add** instructional modal with the iOS
    share icon. When `navigator.standalone === true` (installed), never show
    install prompts.
*   **Desktop:** no install nag; the app renders in the centered device frame.
    Optionally surface a subtle "Install" affordance only if the browser fires
    `beforeinstallprompt`.
*   **Theme metadata:** include `<meta name="theme-color" content="#6EC6E2">`,
    `apple-mobile-web-app-capable`, `apple-mobile-web-app-status-bar-style`,
    `apple-touch-icon`, and the manifest link in `root.html.heex`.

### 10.3 Hardware APIs & Permission Fallbacks

All hardware APIs are **progressive enhancements**. Never call them directly
without feature detection, never call them outside a user gesture, and never
let a denied permission block a flow.

**Camera — `navigator.mediaDevices.getUserMedia` (Smile ID selfie KYC, AI car/plate scan)**
*   Require a **secure context** (`window.isSecureContext` / HTTPS); otherwise show
    the secure-context explanation and use the file fallback.
*   Feature-detect `navigator.mediaDevices?.getUserMedia` before calling.
*   Handle `NotAllowedError` (permission denied → explain browser settings and
    offer retry/file input), `NotFoundError` (no camera → file input),
    `NotReadableError` (camera busy), and `OverconstrainedError` (fallback to
    `facingMode: { ideal: "environment" }` then default).
*   Always provide the fallback:
    `<input type="file" accept="image/*" capture="environment">` for older Android
    WebViews and desktop, then validate type/size and compress client-side (10.6).
*   Stop every `MediaStream` track when the hook is destroyed or the user closes
    the camera to release the LED/privacy indicator.

**Geolocation — `navigator.geolocation`**
*   Feature-detect `"geolocation" in navigator`.
*   `getCurrentPosition` and `watchPosition` use
    `{ enableHighAccuracy: true, timeout: 10000, maximumAge: 5000 }`.
*   On `PERMISSION_DENIED`, `POSITION_UNAVAILABLE` or `TIMEOUT`, fall back to the
    manual Google Places / stage picker; never surface a dead-end error screen.
*   The public tracker and stage search remain usable without GPS; live tracking
    simply shows "waiting for driver location" until a fix arrives.

**Clipboard & USSD — Lipa na Pochi reveal**
*   Copy: attempt `navigator.clipboard.writeText(number)`; on rejection or when
    the Clipboard API is missing, fall back to a temporary `<textarea>` +
    `document.execCommand('copy')`. Show a `"Copied!"` toast on success and a
    "long-press to copy" helper on failure.
*   USSD: on mobile viewports render `<a href="tel:*334#">Dial *334#</a>`; on
    desktop render a non-link **"Dial *334# on your phone"** helper badge instead
    of a broken `tel:` link.

### 10.4 Web Push Notification & SMS Fallback

*   **Feature detection first:** only request permission when
    `'serviceWorker' in navigator && 'PushManager' in window`; otherwise hide the
    enable-push control and explain that SMS alerts will be used.
*   **iOS rule:** iOS Safari only supports Web Push for **installed** home-screen
    PWAs. On iOS, prompt the user to add the app to the Home Screen first, then
    request notification permission from within the installed PWA. Never show a
    notification-permission button in an iOS browser tab.
*   **Subscription storage:** store `{endpoint, keys:{p256dh, auth}}` in
    `users.push_subscription`; send with VAPID (`Services.Push.WebPush`,
    RFC 8291 `aes128gcm` payload encryption).
*   **Mandatory SMS fallback:** `PushNotifyWorker` sends the Web Push only when a
    subscription exists. If `push_subscription` is `nil`, delivery errors, or the
    push service returns **`410 Gone`** (or `404`), clear the stale subscription
    and send the same alert via **Africa's Talking SMS**. This is mandatory for
    critical alerts: **Match Request Received**, **Match Accepted**, **PIN
    Verified**. Non-critical alerts may be push-only.
*   **User control:** a settings toggle must explain the fallback ("Push
    notifications on. SMS fallback is used if push cannot be delivered.").

### 10.5 Low-Bandwidth & Intermittent Connectivity (3G/4G, dead zones)

Commuters pass through dead zones on Thika Road, Mombasa Road and Waiyaki Way;
the app must survive a dropped socket without losing work.

*   **Reconnection UI:** handle LiveView `phx-disconnected` / `phx-reconnecting` /
    `phx-connected` events; show a non-intrusive top pill
    **"Reconnecting to Virtual Stage…"** while disconnected, auto-hidden on
    reconnect. Never replace the whole screen with an error page.
*   **Form-state preservation:** keep forms server-driven (LiveView) so typed
    values survive reconnects; never force a page reload or clear inputs on
    disconnect. Use `phx-disable-with` to prevent duplicate submits offline.
*   **Minimal payloads:** defer non-critical `assign_async` work, paginate
    chat/ledger, compress images before upload, and avoid polling. Seat/booking
    actions must have optimistic-disabled state while pending.
*   **Graceful timeouts:** network calls use bounded timeouts (`5s` interactive AI,
    `15s` background); failures fall back to local heuristics rather than blocking.
*   **Offline messaging:** when the service worker serves the offline page, show
    "You are offline — your stage fee, PIN and chat are safe and will resume."

### 10.6 Client-Side Image Compression (vehicle photo, avatar)

*   Before any vehicle/avatar upload, read the file with `createImageBitmap` (or
    an `<img>` + `canvas` fallback), downscale to a **maximum width of 1280px**
    (preserve aspect ratio, never upscale), and export **JPEG quality `0.8`**
    (`canvas.toBlob(..., 'image/jpeg', 0.8)`).
*   Reject unsupported types and oversized originals (e.g. > 12MB) with friendly
    copy; enforce a server-side size/type cap as well.
*   Respect EXIF orientation where available (`createImageBitmap(file, { imageOrientation: 'from-image' })`).
*   Show upload progress and allow retry on 3G; never lose the selected file on a
    transient failure. Server-side AI/vision receives the compressed asset URL.

### 10.7 Service Worker Caching & Offline Fallback

*   **App shell cache:** a small public precache only: `/offline.html`, the
    manifest and install icons. Root `/` is not precached because it can be
    personalized. Fonts, app bundles and authenticated pages are fetched at
    runtime. See Section 10.10.
*   **Strategies:** cache-first for digested static assets and fonts/images;
    network-first for unversioned entrypoints and navigation; never intercept
    `/live`, `/phoenix`, WebSocket or poll transports.
*   **Offline page:** navigation failures resolve to `/offline.html` with a
    "Try again" action and no sensitive data. Authenticated navigation is never
    written to CacheStorage.
*   **Cache safety:** version the cache (`virtual-stage-v8`), activate cleans old
    caches, and never cache API responses, booking data, PINs, Pochi numbers,
    KYC/driver photos or GPS coordinates. The worker registers on localhost and
    HTTPS; production installability requires HTTPS.
*   **Updates:** a new service worker calls `skipWaiting()` + `clients.claim()`;
    beacons/pushes may wake the app and must not depend on a stale cached shell.

### 10.8 Acceptance Criteria & Compatibility Test Matrix

A release is blocked until all of the following pass on the Section 10.1 matrix:

| Area | Acceptance criterion |
| :--- | :--- |
| Install (Android) | Install banner appears only when eligible, dismisses correctly, and installed app opens at `/` in standalone/portrait |
| Install (iOS) | A2HS modal shows Safari Share steps; installed app detects standalone and hides install prompts |
| Camera | Camera flow works on HTTPS; denying permission or no-camera shows the file-input fallback and still completes KYC/vehicle setup |
| Geolocation | Denied/timeout GPS shows the manual stage picker and never blocks booking |
| Clipboard | Copy works via Clipboard API and via `execCommand` fallback; "Copied!" toast shown |
| USSD | Mobile shows `tel:*334#`; desktop shows "Dial *334# on your phone" badge |
| Push | Permission requested only when serviceWorker + PushManager exist; iOS guidance shown; 410/nil subscription triggers SMS fallback |
| Reconnect | Toggling the network shows "Reconnecting to Virtual Stage…" without losing form state, then hides on reconnect |
| Offline | Offline navigation serves `/offline.html`; `/live` is never cached; PII never in CacheStorage |
| Compression | A 5MB phone photo is downscaled to ≤1280px JPEG 0.8 and uploads successfully over throttled 3G |
| Desktop | All screens render in the centered `max-w-[430px]` frame in Chrome, Edge, Safari and Firefox |

Manual QA must include at least: one budget Android device (Chrome +
Opera Mini data-saver), one Samsung Internet device, one iOS device (Safari tab
and installed PWA), and desktop Chrome/Safari/Firefox with DevTools 3G
throttling and offline mode.

### 10.9 Enforcement Rules & Anti-Patterns

*   **Never** call `navigator.geolocation`, `navigator.mediaDevices`,
    `navigator.clipboard`, `Notification`, `PushManager` or `serviceWorker`
    without feature detection and a working fallback path.
*   **Never** assume Web Push exists (iOS), assume a camera exists, assume GPS is
    granted, or assume the Clipboard API is available.
*   **Never** block a booking, payment, PIN verification or chat on a permission
    prompt, a slow network call, or an AI response.
*   **Never** cache PII, session cookies, booking payloads or GPS in the service
    worker cache or `localStorage`.
*   **Never** use UA sniffing except for the documented iOS install guidance and
    the Opera Mini data-saver banner; everything else uses feature detection.
*   **Never** ship unguarded ES2020+ syntax beyond the build target, inline vendor
    scripts, or external asset URLs that break the offline shell.
*   **Always** preserve the Cyan/Slate design system, 44px touch targets,
    `min-h-[100dvh]`, the centered device frame, and `text-xs` minimum typography
    across every browser and fallback screen.

---

### 10.10 Full-Feature PWA Optimization (Authoritative Reference: `PWA.md`)

The PWA is the same Phoenix/LiveView application, not a reduced or separately
built mobile product. It must expose the complete feature set online: sign-in,
role selection, explore, seat map, stage-fee payment, booking, handshake PIN,
Pochi reveal, chat, live GPS, driver verification, wallet, settings, admin and
support. Device/network adaptations may remove decorative cost only; they must
never hide a route, form, payment method, map, permission prompt or action.

**Weight budget and loading**

* The service-worker precache contains only the public shell (roughly <=150 KB):
  `/offline.html`, the manifest and install icons. Never precache `/` (it can be
  personalized), authenticated ride HTML, booking data, KYC images, driver
  photos or GPS.
* Only the regular Lufga weight is preloaded; other weights use
  `font-display: swap`. Firebase and Google Maps stay behind dynamic `import()`
  and load on first use only.
* Digested CSS/JS is cache-first; unversioned `app.js`/`app.css` is
  network-first so deploys are not pinned. Static image/font entries use a
  1.2 MB per-response cache cap.

**Environment hints (`assets/js/pwa_environment.js`)**

| Attribute on `<html>` | Trigger | Effect |
| :--- | :--- | :--- |
| `data-network="slow"` / `data-save-data="true"` | Save-Data or `slow-2g`/`2g`/`3g` | Data-saver banner, hide `[data-pwa-heavy]` decorative blocks, remove blur |
| `data-device="low-end"` | `deviceMemory <= 2` or `hardwareConcurrency <= 4` | Disable ping/spin/pulse, backdrop blur and heavy shadows |
| `data-motion="reduced"` | `prefers-reduced-motion` | Collapse animation/transition durations |
| `data-network="fast"` / `data-device="standard"` | Default | Full visual treatment |

The adapter also lazy-loads below-the-fold images and listens for online/offline
and connection changes. All functional flows must remain usable under every
combination of these attributes; CI/manual QA must verify slow 3G and a 2 GB
Android phone.

**Service worker and privacy**

* Cache version is `virtual-stage-v8`; bump it whenever the strategy or
  precache list changes. Activation deletes older caches.
* Navigation is network-first with `/offline.html` fallback. Authenticated pages
  are never cached. `/live`, `/phoenix`, `/auth`, `/admin`, `/verifications`,
  `/driver-photo` and `/api` are never intercepted or cached; responses with
  `Set-Cookie` or `Cache-Control: no-store` are never stored.
* Offline UI must not display cached PII, PINs, Pochi numbers or GPS data.
* The install manifest must keep `scope: /`, `start_url: /`, standalone launch,
  shortcuts, `launch_handler: navigate-existing` and `handle_links: preferred`.

**Acceptance**

Tests/manual QA must confirm: offline navigation serves `/offline.html`; slow
3G does not block booking/PIN/chat/payment; low-end phone keeps all screens
usable; reconnect clears the banner without losing form state; installed app
opens standalone at `/`; `mix precommit` passes; `/`, `/offline.html`,
`/manifest.json` and `/sw.js` return 200.

---

## 11. Carbon & Impact Engine (Sustainability Telemetry & Feel-Good Gamification)

Virtual Stage must prove its core promise with numbers: every completed shared
ride removes a solo car from a Kenyan corridor and keeps CO₂ out of the air.
Section 11 defines the schema, the exact calculation, the atomic crediting, the
rider/driver celebration UI and the corporate/university ESG reporting.

### 11.1 Database Schema (additive migration only)

```sql
-- users: lifetime sustainability ledger (maintained atomically on completion)
ALTER TABLE users
  ADD COLUMN total_co2_saved_kg NUMERIC(10,2) NOT NULL DEFAULT 0.00,
  ADD COLUMN total_shared_rides INT NOT NULL DEFAULT 0;

-- bookings: immutable per-ride impact receipt
ALTER TABLE bookings
  ADD COLUMN segment_distance_km NUMERIC(10,2) DEFAULT 0.00,
  ADD COLUMN co2_saved_kg NUMERIC(10,2) DEFAULT 0.00;

-- platform_settings: admin-tunable emission baseline
ALTER TABLE platform_settings
  ADD COLUMN co2_factor_kg_per_km NUMERIC(6,4) NOT NULL DEFAULT 0.1800;
```

Rules:
*   `co2_factor_kg_per_km` is the **only** emission constant; it defaults to
    `0.1800` kg CO₂/km (a Kenyan petrol saloon baseline) and is editable by
    admins alongside stage fees. Guard rails: `> 0` and `<= 1.0` kg/km.
*   `bookings.segment_distance_km` and `bookings.co2_saved_kg` are written once,
    at completion, and never mutated afterwards (the Green Receipt is immutable).
*   `users.total_co2_saved_kg` / `total_shared_rides` are lifetime counters kept
    in the same transaction as the booking completion.

### 11.2 Impact Calculation & Atomic Completion

New context: **`VirtualStage.Impact`** (`lib/virtual_stage/impact/impact.ex`).

**Completion trigger** — the target trigger is the **rider’s device geolocation matching the destination stage** while the booking is `in_transit`. Completion runs idempotently with the rider’s location update; a manual fallback is allowed when geolocation is denied or unavailable. The current demo uses a driver **Complete ride** button until the geofence trigger is built.

**Segment distance** — when a booking transitions to `:completed`:
1.  Primary source: PostGIS
    `ST_Distance(pickup_point, dropoff_point)` on the `GEOGRAPHY(Point, 4326)`
    columns, divided by `1000.0` for kilometres.
2.  Fallback: if the points are identical (distance `0`), compute a straight-line
    **Haversine** distance from the two `Geo.Point` coordinates.
3.  Clamp to a **minimum of `1.0 km`** so a same-stage handoff still records a
    meaningful, honest segment.

**CO₂ saved** — `co2_saved_kg = segment_distance_km * seats_booked * co2_factor_kg_per_km`
using `Decimal` (no floats in the database write), rounded to 2 decimal places.

**Atomic `Ecto.Multi` credit** inside `Transit.complete_booking/2`:
*   lock and update the booking (`status: :completed`, `segment_distance_km`,
    `co2_saved_kg`);
*   lock both users (`FOR UPDATE`) and atomically add:
    *   Traveler `total_co2_saved_kg += booking.co2_saved_kg`,
        `total_shared_rides += 1`;
    *   Driver `total_co2_saved_kg += booking.co2_saved_kg`,
        `total_shared_rides += 1`;
*   only after the transaction commits: mark the trip complete and broadcast
    `{:booking_completed, booking}` over PubSub. Any failure rolls the whole
    credit back — counters can never drift from completed bookings.

**`Impact.humanize_impact/1`** — cumulative totals into relatable Kenyan
metaphors:

| Field | Formula | UI label |
| :--- | :--- | :--- |
| `trees_equivalent` | `floor(total_co2_saved_kg / 20.0)` | **Karura Forest Tree Equivalents** |
| `fuel_liters_saved` | `round(total_co2_saved_kg / 2.31, 1)` | **Litres of Petrol Kept Off Rush Hour** |
| `cars_off_road` | `total_shared_rides` | **Solo Cars Removed from Traffic** |

Also return `next_tree_kg`, `kg_to_next_tree` and `tree_progress_percent`
(`total_co2_saved_kg` modulo `20 kg`) for the milestone progress bar.

### 11.3 Feel-Good Driver & Traveler UI

Design guardrails remain Section 7: cyan `#6EC6E2`, slate `#3E4C5E`,
`rounded-3xl` cards, `text-xs` minimum, 44px tap targets, `phx-disable-with`.

*   **Post-Trip “Green Receipt” celebration (RideLive.Active):** rendered below
    the Pochi summary when `booking.status == :completed` and
    `co2_saved_kg > 0`:
    *   Copy: *“Awesome commute! You saved `{co2_saved_kg} kg of CO₂` today —
        removing a solo car from `{origin} → {destination}` traffic.”*
    *   Show the segment distance, seats shared, and the local-tree equivalent.
    *   **“Share My Eco-Impact”** button uses the Web Share API
        (`navigator.share`) with a pre-formatted WhatsApp Status/social message
        (route, kg CO₂, tree equivalent, Virtual Stage link). Feature-detect:
        clipboard fallback with a “Copied!” toast when `navigator.share` is
        unavailable; never fail silently.
    *   Both rider and driver see the receipt (the ride removed a car either
        way).
*   **Eco badge on swipe cards & profiles:** a subtle pill
    **🌱 {total_co2_saved_kg} kg CO₂ saved** appears on a driver's swipe card
    (`TravelerLive.Explore` → `PreviewComponents.trip_card`) and on the user's
    profile header (`SettingsLive.Index`) only when `total_co2_saved_kg > 0`.
    Reusable `UiComponents.eco_badge/1` component; no layout shift when absent.
*   **Eco-Impact Milestone Widget (WalletLive.Index):** a clean 3-stat card:
    **CO₂ Saved (kg)**, **Karura Trees Equivalent**, **Litres of Fuel Saved**,
    plus **Solo Cars Removed**, a progress bar toward the next 20 kg tree
    milestone (`kg_to_next_tree` / `tree_progress_percent`), and an explainer
    line (“Calculated from your completed rides × the platform CO₂ baseline”).

### 11.4 Admin Sustainability & Corporate ESG Dashboard

Add **“Platform Climate & Traffic Impact”** to the admin dashboard (`/admin`)
using `VirtualStage.Admin` aggregates:
*   **Total Platform CO₂ Avoided (metric tons)** = `SUM(users.total_co2_saved_kg) / 1000`, 2 dp.
*   **Total Solo Cars Removed** = `SUM(users.total_shared_rides)`.
*   **Total Litres of Fuel Saved** = `SUM(total_co2_saved_kg) / 2.31`, 1 dp.
*   **Top 5 Greenest Commuter Corridors** = completed bookings joined to trips,
    grouped by `origin_name → destination_name`, ordered by `SUM(co2_saved_kg)`.
*   **ESG export:** `phx-click="export_esg_csv"` triggers a CSV download from
    `GET /admin/esg_report.csv` (admin-guarded controller), grouped by
    `users.verified_org_domain`: `org_domain, verified_users, shared_rides,
    co2_saved_kg, trees_equivalent`. Only aggregate, non-PII fields leave the
    platform; domains without rides are omitted.
*   **CO₂ factor admin control:** Pricing (`/admin/pricing`) exposes
    `co2_factor_kg_per_km` next to the stage fees with the default
    `0.1800 kg/km` explained; saving updates the singleton settings row and all
    future completions.

### 11.5 Acceptance Criteria & Tests

| Area | Acceptance criterion |
| :--- | :--- |
| Migration | All five columns exist with the defaults above; existing rows are backfilled by defaults |
| Distance | `ST_Distance/1000` is used; identical points fall back to Haversine and clamp to `>= 1.0 km` |
| CO₂ maths | `distance × seats × factor` matches to 2 dp, including multi-seat bookings, and respects an edited factor |
| Atomicity | Completing a booking increments **both** users exactly once; repeated completion attempts return `{:error, :invalid_status}` and never double-credit |
| Green receipt | Completed ride renders the CO₂ message, origin → destination and a working share button (share or clipboard fallback) |
| Eco badges | Cards/profile show the badge only when `total_co2_saved_kg > 0` |
| Wallet widget | Three stats + progress bar render and advance in 20 kg milestones |
| Admin | Climate section sums match the users table; Top 5 corridors ordered by CO₂; CO₂ factor saves from Pricing |
| ESG CSV | Admin download returns `text/csv` with one row per verified org domain and totals matching the dashboard |
| Security | Non-admins cannot open `/admin/esg_report.csv`; CSV never contains phone numbers or individual user rows |

### 11.6 Security, Privacy & Fairness Guardrails

*   **No PII in shares or ESG:** the Web Share message contains only route, CO₂,
    tree count and the app link. The ESG CSV groups by organisation domain and
    exposes aggregate counters only — never names, phones or raw GPS.
*   **Server-authoritative numbers:** the receipt, badges and widget all read
    server-calculated columns; clients never submit distance or CO₂ values.
*   **Atomic, idempotent credits:** only the `:in_transit → :completed`
    transition may credit impact; the transaction and `FOR UPDATE` row locks
    make retries safe.
*   **Honest baseline:** the factor defaults to `0.1800 kg/km` and is bounded
    (`0 < factor <= 1.0`); admins changing it cannot make the app claim
    physically impossible savings. The UI labels the numbers as estimates based
    on the platform baseline.
