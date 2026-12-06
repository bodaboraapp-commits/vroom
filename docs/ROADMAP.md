# Virtual Stage — module map, workflows and MVP increments

Product: a mobile-first matchmaking PWA ("Tinder for public transit") for Kenyan
commuter carpools. Drivers publish scheduled trips along fixed corridors with
selectable seats; travelers swipe through verified matches, pick a seat and pay
the rider **matchmaking fee**. Drivers pay a **non-refundable virtual-stage fee
per trip** to activate their listing. Fuel money never touches the platform: the
driver shows the per-seat fuel share and Lipa na Pochi number, and the traveler
pays the driver directly after the 4-digit handshake PIN proves the physical
meetup.

## 0. Locked product decisions

| Decision | Rule |
| :--- | :--- |
| Business model | Matchmaking platform only. Vroom collects the rider matchmaking fee and the driver virtual-stage fee. |
| Rider fee | Matchmaking fee per booking/seat; payable by free credit, wallet or M-Pesa. |
| Driver fee | Non-refundable **virtual-stage listing fee per trip**, paid at publish/activation; no separate driver acceptance fee. |
| Driver acceptance | Accepting a match is free for the driver; it locks the match and generates the handshake PIN. |
| Fuel share | Set by the driver **per stage at publish**; display-only in the app. Paid directly via the driver’s Lipa na Pochi number. Never collected, held or reconciled by Vroom. |
| Matching successful / ends | Rider is matched, rider has paid the matchmaking fee, and the driver accepts. |
| Matching complete | Handshake PIN is verified (`accepted → in_transit`). |
| Ride complete | Rider’s device geolocation matches the destination stage; receipt/impact then generated. |
| Roadmap order | **1 → 3 → 2**: 1) real providers (Daraja, OTP, KYC), 3) driver virtual-stage fee + activation, 2) trust/safety and recovery. |
| Driver navigation | Approved bottom navigation: **Request · Stage · Trips · Account** with count badges. A driver with a pending request lands on Request, otherwise on Stage. See `ALIGNED_REQUIREMENTS.md` section 5.1. |
| Rider navigation | **Unchanged in this iteration** (`Home · Explore · Ride · History · Wallet`). The `Stages · Rides · Account` redesign is **proposed only, pending approval — not shipped**. |

## 1. System map

```
web (Phoenix LiveView) ── PubSub ──> screens update instantly
   │
   ├── Accounts  ── phone OTP login, profile, Pochi number, Smile ID KYC, push subscription
   ├── Billing   ── platform settings, stage fees, wallet + ledger, M-Pesa STK checkout
   ├── Transit   ── trips, PostGIS matching, seat-locked bookings, handshake PIN, tracking, ratings
   ├── Chat      ── guarded ride chat + AI meetup tip
   ├── Insights  ── AI demand digest + flagged dispute dossiers
   ├── RouteCatalog ── Kenyan stages/corridors, offline fallback for Google Directions
   ├── Services (behaviours + live/local implementations)
   │     Sms, Payments (Daraja), Kyc (Smile ID), Push (VAPID + RFC 8291),
   │     Routing (Google Directions), AI (OpenAI-compatible + local heuristics)
   └── Workers (Oban)
         ExpireBookingWorker, PushNotifyWorker, SummarizeReviewsWorker,
         DailyDemandDigestWorker (cron 05:00 EAT), GenerateDisputeDossierWorker
```

### Database (PostgreSQL + PostGIS)

| Table | Purpose |
| :--- | :--- |
| `platform_settings` | singleton: stage fees, launch offer, AI toggle |
| `users` | phone identity, Pochi number, KYC state, wallet, credits, vibes, AI review summary |
| `phone_otps` | bcrypt/PBKDF2 hashed 6 digit codes, 5 min TTL, 5 attempts |
| `vehicles` | car details, plate uniqueness, AI verified plate flag |
| `trips` | geography origin/destination/polyline, seats, GIST index |
| `bookings` | seats, fees, handshake PIN, PIN attempts, live share token, dispute dossier |
| `wallet_transactions` | append-only ledger (topup, debit, refund) |
| `messages` | guarded chat, `was_redacted_by_ai` |
| `route_alerts` | unmatched traveler searches → demand forecasting |
| `admin_ai_insights` | daily digest rows |
| `reviews` | post-trip ratings that feed `rating_avg` + AI summary (internal extension) |
| `mpesa_checkout_requests` | idempotency for every STK push (internal extension) |
| `oban_jobs` / `oban_peers` | background jobs |

## 2. Core workflows

### Booking state machine

```
                        seat select + rider matchmaking fee
        open trip ─────────────────────────────► pending_payment
             ▲                                        │  STK confirmed
             │                                        ▼
             │                                   pending_driver ──────┐
             │                                     │         │         │
             │                    driver accepts    │         │ decline │ 15 min Oban timeout
             │                                     ▼         ▼         ▼
             │                                  accepted   declined  declined (+ refund)
             │                                     │  (wallet credit / promo restored)
             │                     driver enters PIN │
             │                                     ▼
             │                                 in_transit
             │                                     │  rider GPS reaches destination
             └──────────── seats released ◄─── completed ──► rating → AI review summary
```

> **Matching boundary:** matching is **successful/ends when the driver accepts**
> (`pending_driver → accepted`) after the rider has paid the matchmaking fee. The handshake
> PIN then makes matching **complete** (`accepted → in_transit`); the ride itself completes
> when the rider’s geolocation reaches the destination stage.

### Request booking (traveler)

1. `Explore` calls `Transit.match_trips/1` — PostGIS `ST_DWithin(route, pickup,
   1500m)`, `ST_DWithin(route, dropoff, 1500m)` and
   `ST_LineLocatePoint(pickup) < ST_LineLocatePoint(dropoff)`, plus seats, date,
   women-only and vibe filters.
2. Swipe right opens the right-hand-drive seat map (`SeatsState` shows open vs
   booked positions).
3. `Transit.request_booking/3` runs inside `Ecto.Multi`: lock trip `FOR UPDATE`,
   re-validate seats, insert/revive booking, charge in strict order
   **free credit → wallet → M-Pesa STK**.
4. Instant funding → `pending_driver` + Oban `ExpireBookingWorker` at +15 min.
   STK → `pending_payment` until the idempotent webhook confirms.

### Driver acceptance

`Transit.accept_booking/2` (Ecto.Multi, `FOR UPDATE` on booking + trip):
verify ownership/status, verify every `selected_seats` is still open, remove the
seats, decrement `available_seats`, generate the random 4 digit `meetup_pin`, set
`accepted`, cancel the expiry job, unlock chat, push-notify the traveler and post
the AI meetup landmark tip into the thread. **No driver acceptance fee is charged
in the target model**; the driver pays the non-refundable virtual-stage fee when
the stage is published/activated. Acceptance is free. The current code charges the stage fee on
accept and must be migrated.

### Decline / timeout refund

`Transit.decline_booking/3` and `ExpireBookingWorker` both call the same atomic
decline path: refund promo credit or wallet money with a `WalletTransaction`
audit row, set `declined`, notify the traveler, cancel the timer.

### Physical meetup: 4 digit handshake

1. Traveler shows `meetup_pin` (only ever assigned to the traveler socket).
2. Driver types it into the keypad; `Transit.verify_meetup_pin/4` locks the row,
   enforces a 5 attempt limit, records `pin_verified_at` + `meetup_verified_point`,
   moves the booking to `in_transit` and broadcasts `{:pin_verified, booking}`.
3. Only then does the traveler's LiveView load `driver.pochi_phone_number` and
   reveal the Lipa na Pochi card (fuel share × seats, copy button, `*334#`), and
   the live tracking link becomes active.
4. The 5th failed PIN enqueues `GenerateDisputeDossierWorker` for the admin.

### Ride completion by destination geofence

After PIN verification the ride is `in_transit`. The target completion trigger is the
rider’s device geolocation matching the destination stage (with a manual fallback for denied
GPS or dead zones). On arrival, `complete_booking/2` writes `completed`, computes distance/CO₂,
credits both users, generates the receipt/rating flow and sets the trip to `completed`.
The current code exposes only a manual **Complete ride** button; automatic geofence completion
is pending.

### AI layer (all structured JSON, 5s interactive / 15s background, graceful
fallback to local heuristics)

| # | Feature | Entry point |
| :--- | :--- | :--- |
| 1 | Vehicle photo & plate extraction | `AI.extract_vehicle_details/2` (driver onboarding) |
| 2 | Safe stage + fuel split advisor | `AI.suggest_stage_and_fuel/4` (driver create trip) |
| 3 | WhatsApp viral copy | `AI.generate_whatsapp_copy/2` (driver share) |
| 4 | Natural language commute parser | `AI.parse_commute_query/1` (explore search bar) |
| 5 | Review & vibe summarizer | `AI.summarize_reviews/3` → `SummarizeReviewsWorker` |
| 6 | Anti-bypass chat guard | `AI.screen_chat_message/1` → `Chat.send_message/3` |
| 7 | Route demand & supply digest | `AI.route_demand_digest/1` → `DailyDemandDigestWorker` |
| 8 | Dispute & PIN anomaly dossier | `AI.dispute_dossier/1` → `GenerateDisputeDossierWorker` |

## 3. MVP and incremental delivery

The spec mandates 7 phases. Below is how they map to shippable increments. Each
increment should end with `mix precommit` green and a demo path.

### MVP (Increment 1) — "a real commute can be matched, paid for and met"
- [x] Phone OTP login, sessions, profile + vibe tags
- [x] Admin settings (fees, launch offer, AI toggle)
- [x] Driver vehicle + Pochi setup, create virtual stage with corridor polyline
- [x] PostGIS matching + swipe deck data
- [x] Right-hand-drive seat map selection
- [x] Rider matchmaking fee in strict funding order (credit → wallet → STK) with Oban expiry
- [x] Driver accept/decline with seat-level `FOR UPDATE` locking and refunds
- [x] 4 digit PIN handshake, Pochi card reveal, live tracking data
- [x] Wallet ledger + M-Pesa STK webhook (idempotent)
- [x] Guarded ride chat
- [x] Context/unit + LiveView test suite (110 tests)

### Increment 2 — "trust and safety" (Phase 3/4)
- [x] Smile ID KYC service + HMAC webhook + PubSub auto-advance
- [x] Driver KYC gate before listing trips
- [x] Anti-bypass chat guard (regex + optional LLM)
- [x] KYC verify screen (simulated flow + Smile ID parameters + PubSub auto-advance)
- [ ] Corporate / university email verification badge

### Increment 3 — "AI operations" (Phase 3/4)
- [x] AI service with provider abstraction + local heuristics
- [x] 8 AI features implemented end to end
- [x] Daily demand digest worker + `/admin/insights` data
- [x] Dispute dossier worker on PIN lock
- [x] Admin AI ops center (`/admin/insights`): digest, corridor gaps, flagged dossiers

### Increment 4 — "AI-assisted driver"
- [x] Fuel/stage advisor data + WhatsApp copy generator
- [x] Vehicle photo extraction endpoint
- [x] Driver setup vehicle form (AI plate extraction endpoint ready; file upload optional next)
- [x] AI WhatsApp copy shown with `wa.me` share link after publishing

### Increment 5 — "AI-assisted traveler"
- [x] Natural language search parser
- [x] Explore NL search bar wired to `AI.parse_commute_query/1`
- [x] Route alerts ("Notify Me") table + creation
- [x] Notify-me route alerts persisted (matching notifications = next increment)

### Increment 6 — "PWA + growth"
- [x] manifest + service worker + offline shell strategy (files in `priv/static`)
- [x] Web Push VAPID keys, RFC 8291 encryption, notification click routing
- [x] OpenGraph public trip landing data
- [x] PWA install hook, push permission flow, service worker registration
- [ ] WhatsApp deep link campaign tracking (next growth increment)

### Increment 7 — "driver navigation" (shipped in the current iteration)
- [x] Driver bottom navigation with singular labels: **Request · Stage · Trips · Account**
- [x] Request tab → `/driver/requests`: pending match-request queue with accept/decline and an
      empty state that links to **Offer a stage**
- [x] Stage tab → `/driver`: offer a stage and manage, activate, edit, close or expire stages
- [x] Trips tab → `/driver/history`: active-trip resume plus completed history and receipts
- [x] Account tab → `/settings`: wallet, stage-fee history, vehicle/KYC/Pochi, preferences and
      the rider/driver role switch
- [x] Active states and the desktop driver rail (Request, Stage, Trips; no separate Offer
      shortcut — stage creation stays in the Stage tab)
- [x] Desktop rail page-title→section active mapping for every driver screen (Match requests →
      Request, Driver dashboard/Offer a stage/Edit stage → Stage, Trips/Driver history → Trips,
      Settings/Wallet → their Account-group items)
- [x] Header notification bell in the app chrome
- [x] Driver nav count badges on every driver screen (Request pending count, Trips active-trip
      count, Account setup-needed marker), including `/settings` and `/wallet`
- [x] Requests-first driver landing (`/driver/requests` when a request is pending, otherwise
      `/driver`, after the readiness gates)
- [ ] Remaining non-blocking polish (`GAPS_AND_PENDING.md` D10): highlight **Trips** on the
      shared `/rides/:id` ride screen for the driver view
- [ ] Rider navigation proposal `Stages · Rides · Account` — **PROPOSED and pending approval,
      not shipped**; rider navigation is unchanged in this iteration

## 4. Suggested next steps

1. ~~Finish the LiveView screens~~ — done: auth, KYC, onboarding, explore, seat
   selector, driver create/dashboard, ride (PIN/pochi/chat/rating), wallet,
   settings, admin settings + AI ops, public preview and live tracker.
2. Wire the remaining AI actions (`assign_async/3`) in the driver and traveler
   screens.
3. Add LiveView tests for the critical paths: seat fee deduction, accept with
   concurrent seats, PIN lock, Pochi reveal only after PIN verification.
4. Production release: `mix phx.gen.release`, `mix assets.deploy`, set provider
   env vars and register the webhook URLs.

## 5. Security invariants to preserve

1. `driver.pochi_phone_number` is never assigned to a traveler socket before
   `booking.pin_verified_at != nil`.
2. `booking.meetup_pin` is never assigned to the driver socket.
3. Seat acceptance locks `trips` and validates `open_seat_positions` first.
4. PIN verification locks the booking after 5 attempts and enqueues a dossier.
5. Webhooks are HMAC / unique-checkout-id verified inside transactions; a retried
   callback cannot double credit or double confirm.
6. AI failures never block a booking, payment or meetup (timeout + local fallback).
