# Vroom â€” Driver Journey, End to End

**Consolidated backlog:** [GAPS_AND_PENDING.md](GAPS_AND_PENDING.md) â€” gaps and pending driver/rider items.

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
**complete** when the riderâ€™s geolocation reaches the destination stage.

**Business model:** Vroom is a **matchmaking platform**. The rider pays the **matchmaking
fee**; the driver pays a **non-refundable virtual-stage fee per trip**. The driverâ€™s per-seat
fuel share and Lipa na Pochi number are shown to the traveller; the fuel share is paid
directly and is never processed, collected, held or reconciled by Vroom. There is **no
driver acceptance fee** in the target model.

**Verdict:** the driver happy path is partly wired. Accept â†’ handshake PIN now matches the
current code. The remaining structural gaps are the missing virtual-stage fee/activation and
the fact that production is still on demo/sandbox providers with simulated verification.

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
| 7 | Reaches driver readiness | `/driver` | `Accounts.driver_ready?/1` = verified KYC + vehicle + Pochi | **Closed** |
| 8 | Publishes a virtual stage | `/driver/create` | Origin/destination, departure, per-seat fuel share (display only), open seats, women-only; AI advisor; WhatsApp share copy. **Stage starts `pending_activation`.** | **Closed** |
| 9 | Pays the non-refundable virtual-stage fee and is accepted into the stage | `/driver/create`, `/driver/trips/:id/activate` | Fee paid from driver credits, wallet or M-Pesa. Stage becomes `open` and enters matching only after settlement. | **Closed** |
| 10 | Shares the stage | WhatsApp / `/trip/:id` | Public preview link; route alerts for waiting travellers are fulfilled | **Closed** |
| 11 | Receives a match request | `/driver` | Pending request list plus push/SMS notification | **Closed** |
| 11 | Accepts the request (free) | `/driver` | No driver acceptance fee; seats removed, PIN generated, booking moves to `accepted`, traveller notified. **Matching is successful/ends here.** | **Closed** |
| 13 | Handshake PIN | `/rides/:id` | Driver meets the traveller and enters the 4-digit PIN; success moves the booking to `in_transit` | **Closed** |
| 13b | Post-accept safety | `/rides/:id` | Driver can cancel an accepted match, mark the traveller no-show, or let the 20-minute PIN window expire. All paths refund the traveller and reopen the seats. | **Closed** |
| 14 | Starts the ride | `/rides/:id` | Ride is now `in_transit`; Pochi reveal and chat are active | **Closed** |
| 15 | Runs the ride | `/rides/:id` | Guarded chat, driver location updates, active-ride state | **Partial â€” live tracking link not surfaced** |
| 16 | Ride completes | `/rides/:id` | Destination geofence auto-completes the ride once the shared GPS is within 200 m of the destination stage; receipt, COâ‚‚ impact and two-sided rating follow. Manual **Complete ride** is a fallback. | **Closed** |
| 17 | Checks wallet | `/wallet` | Virtual-stage-fee debit, credits, refunds (stage fee is non-refundable), top-ups | **Closed** |
| 18 | Reviews past rides/earnings | â€” | Only a completed-ride count exists; no list or earnings history | **Not closed** |

---

## 2. What is genuinely closed

- Phone session â†’ rider/driver view selection.
- Driver onboarding: profile, vehicle, Pochi number, readiness gate.
- Driver verification submission + admin approval/rejection + reset.
- â€œComplete setupâ€ gate: no verified KYC, vehicle and Pochi means no listing or accepting.
- Stage publishing with route, seats, departure, per-seat fuel share (display only), AI advice and WhatsApp copy.
- Route-alert fulfilment when a matching stage is published.
- Match request inbox with accept/decline; push/SMS notification.
- Driver acceptance is free; the only driver-side fee is the non-refundable virtual-stage fee paid before activation.
- Seat removal, PIN generation and acceptance broadcast.
- Accept â†’ handshake PIN order matches the current implementation.
- PIN verification â†’ `in_transit`; wrong-PIN limit.
- Completion by the driverâ€™s **Complete ride** button, impact calculation, receipt, wallet
  ledger and two-sided rating/review summary. Target trigger is destination-stage geofence;
  the manual button is the current fallback and is tracked as a gap.
- Admin â€œdelete driver documentsâ€ resets the driver and forces re-verification.

---

## 3. Gaps and where the loop breaks

### P0 â€” The target flow has no virtual-stage fee or activation

**Where:** `VirtualStage.Transit.create_trip/2` and `DriverLive.CreateTrip`.

The target flow says the driver publishes a stage, pays a **non-refundable virtual-stage
fee**, and is then **accepted into the virtual stage**. The current code inserts the trip
directly as `open`: there is no stage fee, no activation payment, no â€œpending stage approvalâ€
state and no wallet/M-Pesa charge for the stage itself.

The only driver-side fee today is `Billing.charge_driver/3`, charged when the driver accepts a
match. That fee is **removed in the target model**; the driver pays the stage fee instead.

**Close it:** add a driver matchmaking/stage-fee price to `PlatformSettings`, a stage activation state (for
example `pending_payment â†’ active`), a stage-fee funding path, and only list the stage for
matching after activation is paid.

---

### P1 â€” Ride completion still uses a manual button, not destination geofence

The target trigger is the riderâ€™s geolocation matching the destination stage. The current UI
only exposes a driver **Complete ride** button after `in_transit`; there is no geofence
completion, and a ride can stay `in_transit` indefinitely.

**Close it:** complete the booking idempotently when the rider reaches the destination stage,
with a manual fallback for denied GPS/dead zones and a stale-ride timeout.

---

### P0 â€” Production is still demo/sandbox

The running service has `VROOM_DEMO_MODE=1` and Daraja sandbox credentials. Driver verification
therefore uses **demo photos and simulated AI review**, and the M-Pesa driver-fee top-up is a
sandbox flow. Real driver onboarding and real driver-fee collection are not production-ready.

**Close it:** live Daraja credentials, real KYC provider (or an explicit manual-review
production process), SMS/Firebase OTP, and removal of demo mode from the production service.

---

### P0 â€” Driver verification is simulated, not a real trust gate

`/driver/verify` collects ID front/rear, selfie, car/plate and liveness into
`driver_verifications`, but approval is an admin action over **simulated AI findings**. There
is no real Smile ID/National ID match in the current path. The driver can be marked verified
without an external identity check.

**Effect:** the â€œverified driverâ€ badge is not a production-grade trust signal.

**Close it:** wire the real Smile ID (or equivalent) client and webhook to
`Verifications.approve/reject`, keep admin review as an override, and record the provider
reference.

---

### P1 â€” Vehicle onboarding still uses a URL, not a photo upload

The spec requires a driver vehicle photo upload with client-side compression and Vision AI
auto-fill (make/model/colour/plate). The current onboarding vehicle form still exposes
**Car photo URL** unless a verified verification photo exists. The verification flow can
upload a car/plate photo, but the normal vehicle form does not.

**Effect:** a driver without a completed verification has to supply a URL; the AI
extraction/auto-fill loop is not closed.

**Close it:** reuse the upload + `AI.extract_vehicle_details/2` flow in the vehicle step and
copy the approved car photo onto the vehicle automatically.

---

### P1 â€” No stage lifecycle: edit, close, cancel or expire

Published trips are listed on the dashboard with only a share link. There is no:

- edit trip details,
- close/cancel a stage,
- expire a stage after departure,
- pause new requests.

**Effect:** stale stages can remain open and receive requests after the intended departure;
a driver cannot stop a listing without database/admin intervention.

**Close it:** add trip status transitions (`open â†’ closed/cancelled/completed`), an
auto-expire worker, and edit/cancel controls on the dashboard.

---

### P1 â€” No driver cancellation or no-show resolution after acceptance

Once a booking is `accepted`, the driver has no cancel action and the system has no timeout
for a ride that never starts. If the driver cannot make it, the travellerâ€™s fee remains held;
if the traveller does not show, the driver has no â€œtraveller no-showâ€ action.

**Close it:** add driver cancel (with reason and traveller refund), traveller no-show, and a
stale-accepted timeout/refund path.

---

### P1 â€” Stage-fee activation/payment UI is missing

The target model charges the driver a non-refundable virtual-stage fee at publish/activation.
No stage-fee payment/activation UI exists yet. The current driver-fee top-up sheet is attached
to match acceptance and must move to the stage activation flow.

**Close it:** build stage-fee payment and activation, make the top-up sheet reactive to
`wallet_updated`, and remove the acceptance-fee top-up.

---

### P1 â€” PIN lock and no-show have no resolution path

After five wrong PINs, the driver is locked out and an AI dispute dossier is queued, but the
booking remains `accepted`. There is no admin resolution action, refund, cancellation or
â€œre-verify PINâ€ flow.

**Close it:** add an admin resolution state and a traveller/driver safety escalation route.

---

### P1 â€” Live tracking is generated but never shown to the driver

`live_share_token` is created for the booking and `/track/:token` exists, but no driver screen
links to it. The spec expects the live tracking URL to be active after PIN verification.

**Close it:** expose a â€œShare live trackingâ€ action on the in-transit driver screen, gated on
PIN verification, with expiry/revoke.

---

### P2 â€” No driver ride/earnings history

The dashboard shows a completed-ride count and wallet ledger, but no list of past rides,
stage-fee history, cancellation/refund history or completed-ride receipts. This makes
reconciliation and support difficult.

**Close it:** add a driver history section backed by `completed_rides_for_driver/1` and the
wallet ledger.

---

## 4. Driver loop with break points

```text
Login -> Setup -> Vehicle + Pochi -> Verification -> Admin approve
   |        |                   |                           |              |
   |        |                   |                           |              +-- P0 simulated KYC/AI
   |        |                   |                           +-- P1 vehicle photo URL/AI loop not closed
   |        |                   +-- P1 fuel share is set per stage at publish
   |        +-- P0 sandbox/demo production
   v
Publish stage (+ fuel share) -> Pay non-refundable virtual-stage fee -> Accepted into stage
       |                    |                       |
       |                    |                       +-- P0 not implemented
       |                    +-- P0 no virtual-stage fee activation
       +-- P2 no editable/cancellable stage lifecycle
                                   |
                                   v
          Receive request -> Accept (free) [matching ends] -> Handshake PIN [matching complete] -> In transit
                                   |                    |                |
                                   |                    |                +-- P1 live tracking link missing
                                   |                    +-- Closed: PIN after accept
                                   +-- P1 top-up retry UI missing
                                                                        |
                                                                        v
                                                               Ride completes
                                                                        |
                                                           P2 no driver history; ride completion is manual, not geofence
```

---

## 5. Recommended closure order

1. Make the driversâ€™ production trust loop real: live KYC provider, real OTP, live Daraja.
2. ~~Add the **non-refundable virtual-stage fee + activation** state before the stage is matchable.~~ Closed.
3. ~~Remove the driver acceptance fee and its top-up flow from `accept_booking/2`.~~ Closed.
4. Add vehicle photo upload + AI extraction in onboarding.
5. Add stage edit/close/cancel and departure expiry.
6. Add driver cancellation, traveller no-show and accepted-booking timeout/refund.
7. Add **destination-stage geofence completion** with a manual fallback.
8. Expose live tracking after PIN.
9. Add driver ride/earnings history.
10. Add a resolution path for PIN-locked/no-show bookings.

---

## 6. Source references

- [PROJECT_SPEC-v2.md â€” driver flow, acceptance and meetup](../PROJECT_SPEC-v2.md)
- [docs/TESTER_GUIDE.md â€” traveller and driver demo script](TESTER_GUIDE.md)
- [docs/ROADMAP.md â€” booking state machine, acceptance and refunds](ROADMAP.md)
- [lib/virtual_stage_web/live/driver_live/dashboard.ex](../lib/virtual_stage_web/live/driver_live/dashboard.ex)
- [lib/virtual_stage_web/live/driver_live/create_trip.ex](../lib/virtual_stage_web/live/driver_live/create_trip.ex)
- [lib/virtual_stage_web/live/onboarding_live/setup.ex](../lib/virtual_stage_web/live/onboarding_live/setup.ex)
- [lib/virtual_stage_web/live/driver_verify_live.ex](../lib/virtual_stage_web/live/driver_verify_live.ex)
- [lib/virtual_stage/transit.ex](../lib/virtual_stage/transit.ex)
- [lib/virtual_stage_web/live/ride_live/active.ex](../lib/virtual_stage_web/live/ride_live/active.ex)
