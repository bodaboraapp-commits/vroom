# Vroom — Driver Journey, End to End

**Consolidated backlog:** [GAPS_AND_PENDING.md](GAPS_AND_PENDING.md) — gaps and pending driver/rider items.

**Audit scope:** the driver path as implemented in the current workspace, checked against
[PROJECT_SPEC-v2.md](../PROJECT_SPEC-v2.md), [docs/TESTER_GUIDE.md](TESTER_GUIDE.md) and
[docs/ROADMAP.md](ROADMAP.md). The riding side is documented in
[docs/TRAVELER_JOURNEY_AUDIT.md](TRAVELER_JOURNEY_AUDIT.md).

**Canonical driver flow (corrected):**

```text
Login -> Profile -> Rider/Driver view -> Driver setup
      -> Vehicle + Lipa na Pochi -> Driver verification
      -> Admin approval -> Publish virtual stage (+ fuel share per seat)
      -> pay non-refundable virtual-stage fee -> accepted into the virtual stage
      -> Receive match request -> Accept (free for driver)
      -> Handshake PIN (matching complete) -> In transit
      -> GPS reaches destination stage (ride complete)
      -> Receipt / rating -> Wallet
```

**Matching lifecycle:** matching is successful/ends when the **driver accepts** after the
rider has paid the matchmaking fee. The handshake PIN makes matching **complete**. The ride is
**complete** when the rider’s geolocation reaches the destination stage.

**Business model:** Vroom is a **matchmaking platform**. The rider pays the **matchmaking
fee**; the driver pays a **non-refundable virtual-stage fee per trip**. The driver’s per-seat
fuel share and Lipa na Pochi number are shown to the traveller; the fuel share is paid
directly and is never processed, collected, held or reconciled by Vroom. There is **no
driver acceptance fee** in the target model.

**Verdict:** the driver happy path is wired to the aligned model. A stage is published as
`pending_activation`, activated by a non-refundable virtual-stage fee, then matched;
driver acceptance is free. Production providers remain a separate P0.

**Navigation (approved bottom nav, shipped in the current iteration):** the driver view uses
exactly four tabs — **Request · Stage · Trips · Account** — mapping to `/driver/requests`,
`/driver`, `/driver/history` and `/settings`. The **Request** tab is a dedicated queue: pending
match requests with **Accept**/**Decline**, a 15-minute response countdown (an unanswered request
expires and refunds the traveller), and an **Active trips** list for meetup-pending and
on-the-road rides; the screen reloads live over PubSub as requests arrive or change. Accepting is
free, moves the booking to `accepted` and opens `/rides/:id` for the PIN. **Stage** is the
dashboard/creator (highlighted for `/driver`, `/driver/create` and the stage edit/activation
routes on the bottom nav), **Trips** is `/driver/history` (active-trip resume plus completed
trips and receipts) and **Account** is `/settings` (highlighted for `/settings` and `/wallet` in
the driver view).

The bottom nav shows count badges for pending requests (Request), active trips (Trips) and
incomplete driver setup (Account) on every driver screen, including `/settings` and `/wallet`.
The approved landing rule is shipped: "Request when a request is pending, otherwise Stage", with
readiness gates (`/onboarding?role=driver`, `/driver/verify`) running first. On desktop the
driver rail shows **Request**, **Stage** and **Trips** plus the Account group (Notifications,
Wallet, Settings, Verify identity); there is no separate Offer shortcut, so stage creation is
reached from the Stage tab. Its page-title→section mapping highlights the right item on every
driver screen (Stage for dashboard/create/edit/activate, Trips, Request and the Account-group
items). Remaining non-blocking polish (`GAPS_AND_PENDING.md` D10): the shared `/rides/:id` ride
screen does not highlight **Trips** for a driver. See
[ALIGNED_REQUIREMENTS.md](ALIGNED_REQUIREMENTS.md) section 5.1.

---

## 1. Step-by-step driver journey

| # | Driver action | Screen / route | What the system does | State |
| :--- | :--- | :--- | :--- | :--- |
| 0 | Signs in with phone OTP | `/login` | OTP session handoff; new account gets launch credits | **Closed in demo; production OTP not configured** |
| 1 | Completes profile | `/onboarding` | Name, gender, avatar upload, vibes | **Closed** |
| 2 | Chooses driver view | `/choose-role` | Session role `driver`; routes by readiness | **Closed** |
| 3 | Adds vehicle and Pochi | `/onboarding?role=driver` | Vehicle make/model/colour/plate and Pochi number. Fuel share is set per stage later, by decision. | **Closed** |
| 4 | Adds Lipa na Pochi number | `/onboarding?role=driver` | `pochi_phone_number`; required for readiness | **Closed** |
| 5 | Submits driver verification | `/driver/verify` | ID front/rear, selfie, car/plate photo, liveness; status `pending` | **Closed in demo; simulated AI review** |
| 6 | Waits for admin approval | `/admin/verifications` | Admin approves/rejects; approval sets `kyc_status = :verified` and copies the verified car photo onto the vehicle | **Closed** |
| 7 | Reaches driver readiness | `/driver` (**Stage** tab) | `Accounts.driver_ready?/1` = verified KYC + vehicle + Pochi | **Closed** |
| 8 | Publishes a virtual stage | `/driver/create` (**Stage** tab) | Origin/destination, departure, per-seat fuel share (display only), open seats, women-only; AI advisor; WhatsApp share copy. **Stage starts `pending_activation`.** | **Closed** |
| 9 | Pays the non-refundable virtual-stage fee and is accepted into the stage | `/driver/create`, `/driver/trips/:id/activate` (**Stage** tab) | Fee paid from driver credits, wallet or M-Pesa. Stage becomes `open` and enters matching only after settlement. | **Closed** |
| 10 | Shares the stage | WhatsApp / `/trip/:id` | Public preview link; route alerts for waiting travellers are fulfilled | **Closed** |
| 11 | Receives a match request | `/driver/requests` (**Request** tab) | Pending request queue with the traveller, seats and corridor, a live 15-minute response countdown, plus push/SMS notification. An unanswered request expires and refunds the traveller. | **Closed** |
| 12 | Accepts or declines the request (accept is free) | `/driver/requests` (**Request** tab) | Accept: no driver acceptance fee; seats removed, PIN generated, booking moves to `accepted`, traveller notified, driver opens `/rides/:id`. **Matching is successful/ends here.** Decline refunds the traveller and drops the request. The same screen lists active trips. | **Closed** |
| 13 | Handshake PIN | `/rides/:id` (reached from the **Request** accept or the **Trips** tab) | Driver meets the traveller and enters the 4-digit PIN; success moves the booking to `in_transit` | **Closed** |
| 13b | Post-accept safety | `/rides/:id` | Driver can cancel an accepted match, mark the traveller no-show, or let the 20-minute PIN window expire. All paths refund the traveller and reopen the seats. | **Closed** |
| 14 | Starts the ride | `/rides/:id` | Ride is now `in_transit`; Pochi reveal and chat are active | **Closed** |
| 15 | Runs the ride | `/rides/:id` | Guarded chat, driver location updates, active-ride state and the shareable private live-tracking link | **Closed** |
| 16 | Ride completes | `/rides/:id` | Destination geofence auto-completes the ride once the shared GPS is within 200 m of the destination stage; receipt, CO₂ impact and two-sided rating follow. Manual **Complete ride** is a fallback. | **Closed** |
| 17 | Checks wallet | `/wallet` (via the **Account** tab, `/settings`) | Virtual-stage-fee debit, credits, refunds (stage fee is non-refundable), top-ups | **Closed** |
| 18 | Reviews past rides/earnings | `/driver/history` (**Trips** tab) | Completed rides, receipts, CO₂, stage-fee spend and the direct fuel-share reference | **Closed** |

### Navigation touchpoints

| Journey step(s) | Tab | Route |
| :--- | :--- | :--- |
| 7–9 Driver readiness, publish and activation | **Stage** | `/driver`, `/driver/create`, `/driver/trips/:id/activate` |
| 11–12 Request queue, accept and decline | **Request** | `/driver/requests` |
| 13–16 PIN, active trip and completion | **Trips** | active trip from `/driver/history`, then `/rides/:id` |
| 17 Wallet, stage-fee history, vehicle/KYC/Pochi, role switch | **Account** | `/settings` (wallet at `/wallet`) |
| 18 Completed trips and receipts | **Trips** | `/driver/history` |

Landing logic (shipped): a driver with a pending match request lands on **Request**; otherwise on
**Stage**. Badges (shipped): Request pending count, Trips active-trip count and Account
setup-needed badge on the driver screens. On desktop the rail highlights the right item on every
driver screen (Stage for dashboard/create/edit/activate, Trips, Request and the Account-group
items). Remaining non-blocking polish (D10): the shared `/rides/:id` ride screen does not
highlight **Trips** for a driver.

---

## 2. What is genuinely closed

- Phone session → rider/driver view selection.
- Driver onboarding: profile, vehicle, Pochi number, readiness gate.
- Driver verification submission + admin approval/rejection + reset.
- “Complete setup” gate: no verified KYC, vehicle and Pochi means no listing — the driver home
  and stage creator redirect to onboarding/verification, and a driver cannot publish while the
  gate fails.
- Stage publishing with route, seats, departure, per-seat fuel share (display only), AI advice and WhatsApp copy.
- Route-alert fulfilment when a matching stage is published.
- Match request inbox with accept/decline, a 15-minute response countdown with auto-expiry/refund,
  and push/SMS notification. The inbox lives on its own **Request** tab (`/driver/requests`),
  alongside an **Active trips** list and live PubSub refresh.
- Driver bottom navigation: **Request · Stage · Trips · Account** with the four-tab bottom bar,
  the request queue, Stage/Trips/Account active states, count badges and the Requests-first
  landing rule. The only remaining polish (D10, non-blocking) is the shared `/rides/:id` Trips
  highlight for a driver.
- Driver acceptance is free; the only driver-side fee is the non-refundable virtual-stage fee paid before activation.
- Seat removal, PIN generation and acceptance broadcast.
- Accept → handshake PIN order matches the current implementation.
- PIN verification → `in_transit`; wrong-PIN limit.
- Completion: destination-stage geofence (200 m) auto-completes the ride; impact calculation,
  receipt, wallet ledger and two-sided rating/review summary follow. The driver **Complete ride**
  button remains a fallback for denied GPS or dead zones.
- Admin “delete driver documents” resets the driver and forces re-verification.

---

## 3. Gaps and where the loop breaks

### P0 - Virtual-stage fee and activation (Closed)

**Where:** `VirtualStage.Transit.create_trip/2`, `Transit.activate_trip/4` and
`DriverLive.CreateTrip`.

Stages are created as `pending_activation`; the driver pays the non-refundable virtual-stage
fee from driver credits, wallet or M-Pesa; only then does the stage become `open` and
matchable. The driver acceptance fee and its top-up sheet have been removed.

---

### P1 — Destination-stage geofence completion (Closed)

Ride completion now triggers from the rider’s device geolocation: `Transit.update_location/3`
calls `check_destination_geofence/3`, which completes in-transit bookings idempotently once the
shared GPS is within 200 m of the destination stage. The driver **Complete ride** button remains
a fallback for denied GPS or dead zones. See `GAPS_AND_PENDING.md` S6.

---

### P0 — Production is still demo/sandbox

The running service has `VROOM_DEMO_MODE=1` and Daraja sandbox credentials. Driver verification
therefore uses **demo photos and simulated AI review**, and the M-Pesa driver-fee top-up is a
sandbox flow. Real driver onboarding and real driver-fee collection are not production-ready.

**Close it:** live Daraja credentials, real KYC provider (or an explicit manual-review
production process), SMS/Firebase OTP, and removal of demo mode from the production service.

---

### P0 — Driver verification is simulated, not a real trust gate

`/driver/verify` collects ID front/rear, selfie, car/plate and liveness into
`driver_verifications`, but approval is an admin action over **simulated AI findings**. There
is no real Smile ID/National ID match in the current path. The driver can be marked verified
without an external identity check.

**Effect:** the “verified driver” badge is not a production-grade trust signal.

**Close it:** wire the real Smile ID (or equivalent) client and webhook to
`Verifications.approve/reject`, keep admin review as an override, and record the provider
reference.

---

### P1 — Vehicle onboarding photo upload (Closed)

The onboarding vehicle step now has a real photo upload (`/onboarding?role=driver`):
`Transit.update_vehicle_photo/3` stores the bytes on the vehicle, serves them from
`/vehicle-photo/:id`, and the form falls back to the verified verification photo when one exists.
Manual make/model/colour/plate entry remains. The AI extraction/auto-fill enhancement is
post-launch and not a launch blocker (see `GAPS_AND_PENDING.md` D2).

---

### P1 — Stage lifecycle: edit, close, cancel and expire (Closed)

The **Stage** tab (`/driver`) lists published stages with their lifecycle controls: edit a
stage, close/cancel it with confirmation, activate a pending stage, and let a departure-expiry
worker close stale stages. See gap D4 in [GAPS_AND_PENDING.md](GAPS_AND_PENDING.md).

---

### P1 - Driver cancellation, no-show and accepted timeout (Closed)

A driver can cancel an accepted match (with reason), mark the traveller as a no-show, or let the
20-minute PIN window expire. Each path refunds the traveller, reopens the seats and notifies the
other side. See `GAPS_AND_PENDING.md` D5.

---

### P1 - Stage-fee activation/payment UI (Closed)

`/driver/create` and `/driver/trips/:id/activate` show the activation amount and credit,
wallet and M-Pesa funding options. `/driver` links pending stages to activation.

---

### P1 - PIN lock resolution and no-show (Closed)

After five wrong PINs the driver is locked out and an AI dispute dossier is queued. Admin can
reissue the handshake PIN or cancel the booking with a refund, and the driver cancel /
traveller no-show actions release the seats. See `GAPS_AND_PENDING.md` D7.

---

### P1 — Live tracking link (Closed)

`live_share_token` is created for each booking and `/track/:token` renders the public tracker.
Once the booking is `in_transit`, the shared ride screen exposes the private **Live tracking**
card with **Share tracking link** (Web Share/clipboard), gated on PIN verification. See
`GAPS_AND_PENDING.md` S4.

---

### P2 — Driver ride/earnings history (Closed)

The **Trips** tab (`/driver/history`) lists completed rides, receipts, CO₂, stage-fee spend and
the direct fuel-share reference, backed by the driver-history query and the wallet ledger. See
gap D8 in [GAPS_AND_PENDING.md](GAPS_AND_PENDING.md).

---

## 4. Driver loop with break points

```text
Login -> Setup -> Vehicle + Pochi -> Verification -> Admin approve
   |        |                   |                           |              |
   |        |                   |                           |              +-- P0 simulated KYC/AI
   |        |                   |                           +-- Closed: vehicle photo upload (AI auto-fill post-launch)
   |        |                   +-- P1 fuel share is set per stage at publish
   |        +-- P0 sandbox/demo production
   v
Publish stage (+ fuel share) -> Pay non-refundable virtual-stage fee -> Accepted into stage
       |                    |                       |
       |                    |                       +-- Closed: activation gate
       |                    +-- Closed: non-refundable virtual-stage fee
       +-- Closed: stage edit/close/cancel/expiry (Stage tab)
                                   |
                                   v
          Receive request -> Accept (free) [matching ends] -> Handshake PIN [matching complete] -> In transit
                                   |                    |                |
                                   |                    |                +-- Closed: private live tracking link
                                   |                    +-- Closed: PIN after accept
                                   +-- Closed: accept is free (no fee or top-up on accept)
                                                                        |
                                                                        v
                                                               Ride completes (Closed: destination geofence 200 m + manual fallback)
                                                                        |
                                                           Driver history: closed (Trips tab)
```

---

## 5. Recommended closure order

1. Make the drivers’ production trust loop real: live KYC provider, real OTP, live Daraja.
2. ~~Add the **non-refundable virtual-stage fee + activation** state before the stage is matchable.~~ Closed.
3. ~~Remove the driver acceptance fee and its top-up flow from `accept_booking/2`.~~ Closed.
4. ~~Add vehicle photo upload in onboarding.~~ Closed (AI extraction is post-launch).
5. ~~Add stage edit/close/cancel and departure expiry.~~ Closed.
6. ~~Add driver cancellation, traveller no-show and accepted-booking timeout/refund.~~ Closed.
7. ~~Add **destination-stage geofence completion** with a manual fallback.~~ Closed.
8. ~~Expose live tracking after PIN.~~ Closed.
9. ~~Add driver ride/earnings history.~~ Closed.
10. ~~Add a resolution path for PIN-locked/no-show bookings.~~ Closed.
11. ~~Ship the approved driver bottom navigation (Request · Stage · Trips · Account).~~ Shipped
    in the current iteration (queue, count badges, active states and the Requests-first landing
    included).
12. Close the remaining non-blocking driver-nav polish: highlight **Trips** on the shared
    `/rides/:id` ride screen for a driver (`GAPS_AND_PENDING.md` D10).

---

## 6. Source references

- [ALIGNED_REQUIREMENTS.md — navigation and UX, driver tabs](ALIGNED_REQUIREMENTS.md)
- [PROJECT_SPEC-v2.md — driver flow, acceptance and meetup](../PROJECT_SPEC-v2.md)
- [lib/virtual_stage_web/live/driver_live/requests.ex](../lib/virtual_stage_web/live/driver_live/requests.ex)
- [lib/virtual_stage_web/live/driver_live/history.ex](../lib/virtual_stage_web/live/driver_live/history.ex)
- [lib/virtual_stage_web/components/preview_components.ex](../lib/virtual_stage_web/components/preview_components.ex)
  — driver bottom navigation tabs, active screens and count badges
- [lib/virtual_stage_web/components/layouts.ex](../lib/virtual_stage_web/components/layouts.ex)
  — desktop driver rail and page-title→section active mapping
- [lib/virtual_stage_web/role_routing.ex](../lib/virtual_stage_web/role_routing.ex)
  — driver landing logic: readiness gates, then Requests-first
- [docs/TESTER_GUIDE.md — traveller and driver demo script](TESTER_GUIDE.md)
- [docs/ROADMAP.md — booking state machine, acceptance and refunds](ROADMAP.md)
- [lib/virtual_stage_web/live/driver_live/dashboard.ex](../lib/virtual_stage_web/live/driver_live/dashboard.ex)
- [lib/virtual_stage_web/live/driver_live/create_trip.ex](../lib/virtual_stage_web/live/driver_live/create_trip.ex)
- [lib/virtual_stage_web/live/onboarding_live/setup.ex](../lib/virtual_stage_web/live/onboarding_live/setup.ex)
- [lib/virtual_stage_web/live/driver_verify_live.ex](../lib/virtual_stage_web/live/driver_verify_live.ex)
- [lib/virtual_stage/transit.ex](../lib/virtual_stage/transit.ex)
- [lib/virtual_stage_web/live/ride_live/active.ex](../lib/virtual_stage_web/live/ride_live/active.ex)
