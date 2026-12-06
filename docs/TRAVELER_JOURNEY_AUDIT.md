# Vroom — Riding Journey, End to End

**Consolidated backlog:** [GAPS_AND_PENDING.md](GAPS_AND_PENDING.md) — gaps and pending driver/rider items.

**Audit scope:** the traveller path as implemented in the current workspace, checked against
[PROJECT_SPEC-v2.md](../PROJECT_SPEC-v2.md), [docs/TESTER_GUIDE.md](TESTER_GUIDE.md) and
[docs/ROADMAP.md](ROADMAP.md).

**Updated riding flow:**

```text
Login -> Profile -> Rider view -> Explore/search -> Match
      -> Pick seats -> Pay matchmaking fee -> Wait for driver
      -> Driver accepts (matching successful / ends)
      -> Handshake PIN (matching complete) -> Lipa na Pochi
      -> GPS reaches destination stage (ride complete)
      -> Receipt -> Rating -> Wallet
```

**Matching lifecycle:** matching is successful/ends when the **driver accepts** after the
rider has paid the matchmaking fee. The handshake PIN makes matching **complete**. The ride is
**complete** when the rider’s geolocation reaches the destination stage. Lipa na Pochi is paid
directly and is outside the platform.

**Business model:** Vroom is a **matchmaking platform**. The rider pays the **matchmaking
fee**; the driver pays a **non-refundable virtual-stage fee per trip**. The per-seat **fuel
share is display-only** and is paid directly to the driver through the displayed Lipa na Pochi
number; Vroom never processes, collects, holds or reconciles fuel money.

**Cross-flow note:** the driving flow now matches the riding order:
**Accept (no acceptance fee; rider has paid matchmaking fee) → Handshake PIN → In transit**.
See [DRIVER_JOURNEY_AUDIT.md](DRIVER_JOURNEY_AUDIT.md).

**Rider navigation (unchanged in this iteration):** the shipped rider bottom nav remains
`Home · Explore · Ride · History · Wallet`. The proposed rider navigation
`Stages · Rides · Account` (Stages replaces Explore; Rides merges the current ride and history;
Account becomes the wallet/alerts/settings hub; header bell for notifications) is
**PROPOSED and pending product approval — it is NOT shipped**. See
[ALIGNED_REQUIREMENTS.md](ALIGNED_REQUIREMENTS.md) section 5.2. Do not test or document the
rider navigation as `Stages · Rides · Account` until it is approved and implemented.

**Verdict:** the shipped happy path is fully wired to the aligned model, and the previously
tracked privacy, navigation-continuity, cancellation, seat-hold, payment-reconciliation,
tracking, completion, history and payer-preference gaps are closed in the current cycle (see
`GAPS_AND_PENDING.md`). The real-world loop is **not production-ready** because production still
runs on demo/sandbox providers — real Daraja, real OTP and real KYC are the open P0.

## 1. The intended loop

```text
Landing / PWA install
        |
        v
Phone OTP login
        |
        v
Profile onboarding (name, gender, avatar, vibes)
        |
        v
Choose rider view
        |
        v
Explore: search / filters / AI query
        |
        v
Swipe deck -> seat map -> choose seat(s)
        |
        v
Matchmaking-fee checkout: free credit -> wallet -> M-Pesa STK
        |
        +-------------------+
        |                   |
        v                   v
pending_driver        pending_payment
(wallet/credit)       (M-Pesa STK)
        |                   |
        |             STK callback / retry
        +---------+---------+
                  |
                  v
           Driver accepts   <-- matching successful / ends
                  |
                  v
     Accepted: handshake PIN + chat
                  |
                  v
       Driver enters PIN correctly
                  |
                  v
 in_transit: Lipa na Pochi + live tracking
                  |
                  v
       GPS reaches destination stage (ride complete)
                  |
                  v
 Green receipt -> rating -> AI review summary
                  |
                  v
       Matchmaking fee visible in wallet
```

> Both updated flows use the same order: accept → handshake PIN. The cross-flow alignment gaps
> tracked in this audit (activation gate, PIN privacy, pending-request navigation, cancellation,
> seat holds, M-Pesa reconciliation, tracking, completion, history and payer preference) have been
> closed in the current cycle. Production providers remain the open P0. Fuel share is
> intentionally outside the platform and is not counted as a gap.

The automated proof of this path is
[`test/virtual_stage_web/live/traveller_journey_test.exs`](../test/virtual_stage_web/live/traveller_journey_test.exs).
It covers OTP → rider view → explore → seat → wallet payment → driver accept → PIN →
Pochi unlock → completion → rating → wallet, plus the empty-wallet M-Pesa path and the
“Notify me” fallback.

---

## 2. Step-by-step, what actually happens

| # | Traveller action | Screen / route | What the system does | State |
| :--- | :--- | :--- | :--- | :--- |
| 0 | Opens the site, installs the PWA | `/` | Landing page, install prompt, public trip links, auth-aware header | **Closed** |
| 1 | Enters phone, receives OTP, signs in | `/login` | OTP record (5 min TTL, 5 attempts), signed session handoff via `/auth/confirm` | **Closed in demo; not production-ready** |
| 2 | Completes profile | `/onboarding` | Name, gender, avatar upload, vibe tags; launch credits already assigned | **Closed** |
| 3 | Chooses rider view | `/choose-role` | Session role `traveler`; redirect to `/explore` | **Closed** |
| 4 | Searches for a ride | `/explore` | Manual origin/destination/date/passengers, women-only/vibe filters, AI commute parser | **Closed, with fallback** |
| 5 | Swipes / matches | `/explore` | PostGIS corridor matching, verified-driver card, seat availability | **Closed** |
| 6 | Picks a seat | seat map | `SeatSelectorComponent`; selected seats held in LiveView state | **Closed — pending-payment/driver/accepted bookings hold their seats under the trip lock** |
| 7 | Pays the Vroom matchmaking fee | payment sheet | `Transit.request_booking/3`: credit → wallet → M-Pesa; booking becomes `pending_driver` or `pending_payment`; 15 min driver expiry or 10 min payment expiry is scheduled | **Closed for wallet/credit; real M-Pesa is sandbox** |
| 8 | Waits for the driver | `/rides/:id` | Pending-payment STK waiting state, resend number, check status; then pending-driver countdown. `/ride`, the rider shortcut and `/rides/:id` resume the waiting request | **Closed** |
| 9 | Driver accepts | driver dashboard / Request tab | Seats removed, PIN generated, traveller pushed to the ride. **Matching is successful/ends here. Accepting a match is free for the driver.** | **Closed** |
| 10 | Meets driver and reads PIN | `/rides/:id` | Traveller sees PIN and car/plate; driver enters PIN. Phone and Lipa na Pochi stay masked until `pin_verified_at`. | **Closed** |
| 10b | Post-accept safety | `/rides/:id` | If the driver cancels, marks a no-show, or the PIN window expires, the match is released, the matchmaking fee is refunded and the seats reopen. | **Closed** |
| 11 | Pays fuel share directly | Pochi card | Number unlocked after PIN, amount shown, dial/copy action. **Fuel share is display-only and settled off-platform by design.** | **Closed — no platform settlement expected** |
| 12 | Rides / chats | `/rides/:id` | Chat guard masks phone/Pochi numbers until PIN; the private live-tracking link is exposed after PIN | **Closed** |
| 13 | Ride completes | `/rides/:id` | Rider/driver geolocation reaches the destination stage; the app auto-completes idempotently at the 200 m destination geofence, with manual **Complete ride** as fallback. Receipt/impact generated. | **Closed** |
| 14 | Rates driver | `/rides/:id` | Review stored, rating refreshed, AI summary job enqueued | **Closed** |
| 15 | Checks wallet | `/wallet` | Matchmaking-fee/refund/top-up ledger | **Closed** |
| 16 | Looks for past rides | `/rides` | Traveller ride history: active/pending rides, completed receipts and closed rides, each linked back to `/rides/:id` | **Closed** |

---

## 3. What is genuinely closed

- **Search and matching:** corridor search, date/passenger filters, women-only/vibe filters,
  PostGIS pickup/dropoff ordering, empty-result “Notify me”.
- **Happy-path booking:** credit → wallet → M-Pesa funding order, booking state machine,
  15-minute driver-response expiry with refund, 10-minute pending-payment expiry.
- **Driver side of the loop:** pending request notification, accept/decline (accept is free in
  the target model), refund on decline/timeout, seat removal, PIN generation.
- **Handshake:** PIN verification, invalid-PIN limit, move to `in_transit`, Pochi card
  data and chat unlock after PIN.
- **Ride completion:** the rider’s geolocation reaching the destination stage auto-completes the
  ride idempotently at the 200 m geofence; the driver **Complete ride** button is the manual
  fallback for denied GPS/dead zones. Impact calculation, green receipt, rating, wallet debit and
  review summary follow completion.
- **Route-alert demand loop:** “Notify me” rows are fulfilled when a matching trip is
  published, with push/SMS fallback.
- **PWA:** installable shell, offline fallback, push permission flow, public tracking route.
- **Fuel share/Pochi (by design):** the driver shows the per-seat fuel share and Pochi
  number; the traveller pays directly. Vroom does not collect, process or reconcile fuel
  money, so no platform-side fuel settlement is expected.

---

## 4. Gaps and where the loop breaks

### Flow alignment status

| Item | Updated riding flow | Updated driving flow | Current code |
| :--- | :--- | :--- | :--- |
| Rider view | Required | Required | Closed |
| Matchmaking fee to Vroom | Pay per seat | n/a | Closed in demo; real Daraja sandbox |
| Driver virtual-stage fee | Stage only appears after driver pays/activates | Required and non-refundable per trip | Closed: stages publish `pending_activation` and only become matchable after the fee is settled |
| Handshake PIN | After driver accepts | After accept (no acceptance fee) | Accept → PIN |
| Driver acceptance fee | None — free | None — free | Free (closed) |
| Fuel share per seat | Display only; paid direct via Pochi | Set/displayed by driver | Entered on `/driver/create`; not platform-collected |
| Matching end | Driver accepts | Driver accepts | Closed |
| Ride completion | GPS reaches destination stage → receipt → rating → wallet | Same | Closed: 200 m destination geofence auto-completes; manual **Complete ride** fallback |
| Rider ride history / receipts | Reopen a completed receipt or impact record | n/a | Closed: `/rides` history/receipt index |
| Saved M-Pesa payer number | Reuse the payer number for STK top-ups | n/a | Closed: wallet stores/uses/resets the payer number |
| In-app notifications | Match, PIN, stage, ride and route-alert updates | Same | Closed: `/notifications` inbox |

### Rider navigation proposal (pending approval — not shipped)

The current, shipped rider bottom navigation is `Home · Explore · Ride · History · Wallet`. The
open proposal is `Stages · Rides · Account`:

| Proposed tab | Replaces | Would contain |
| :--- | :--- | :--- |
| **Stages** | Explore | Corridor search/swipe deck, seat map and route alerts. |
| **Rides** | Ride + History | Current/active ride resume merged with completed rides and receipts. |
| **Account** | Wallet + Settings | Wallet, M-Pesa payer preference, alerts/notifications, settings and role switch. |

The proposal also makes the header notification bell the notifications entry point.

**Status: PROPOSED and pending product approval. Not shipped.** Rider navigation was not
changed in the driver-navigation iteration; no rider tab, badge or active-state rule above is
implemented. Approved driver navigation is documented in
[ALIGNED_REQUIREMENTS.md](ALIGNED_REQUIREMENTS.md) section 5.1.

---

### P1 — Virtual-stage activation gate (Closed)

Stages are created as `pending_activation` and only enter Explore/matching after the
non-refundable virtual-stage fee is settled; unpaid stages stay private. See
`GAPS_AND_PENDING.md` S2.

---

### P0 — Production is still a demo/sandbox, not a real payment loop

**Where:** Render environment and payment/demo wiring.

- `VROOM_DEMO_MODE=1` is active in production.
- `DARAJA_BASE_URL` is `https://sandbox.safaricom.co.ke` with the sandbox shortcode.
- `VROOM_FIREBASE_LOGIN=0` and no Africa's Talking credentials are configured, so real OTP
  delivery is not available; the login UI exposes the dev OTP in demo mode.
- Demo mode makes the ride page render **“Simulate M-Pesa confirmation”**. That action calls
  the same confirmation path as a real callback, so a traveller can mark the matchmaking fee paid
  without paying.

**Effect:** the observed traveller loop can complete, but it is a simulated loop. It does not
prove a real user can log in or pay.

**Close it:** configure production Daraja credentials/shortcode/passkey, set
`DARAJA_BASE_URL=https://api.safaricom.co.ke`, configure a real OTP provider (or Firebase
phone auth), remove `VROOM_DEMO_MODE`, and ensure the simulate-payment button is never
rendered when live payments are enabled.

---

### P0 — Lipa na Pochi and the driver’s phone before PIN verification (Closed)

Phone and Lipa na Pochi are only rendered after `pin_verified_at`; the pre-PIN UI shows a
locked-contact notice and phone contact stays inside the guarded chat. See
`GAPS_AND_PENDING.md` R1.

---

### P0 — Pending requests disappear from navigation (Closed)

`Transit.current_booking_for/1` includes `pending_payment` and `pending_driver`, so
`RoleRouting.traveler_path/1`, the `/ride` shortcut and the bottom nav resume the waiting
request instead of dropping the traveller back on Explore. See `GAPS_AND_PENDING.md` R2.

---

### P1 — Traveller cancellation, no-show and accepted timeout (Closed)

The traveller can cancel pending/accepted bookings with a refund and seat release. Driver
cancel, traveller no-show and the 20-minute accepted timeout release the match and refund the
fee, and PIN-locked bookings have an admin resolution path. See `GAPS_AND_PENDING.md` R3/D5/D7.

---

### P1 — Seat reservation for pending bookings (Closed)

Pending-payment, pending-driver and accepted bookings reserve their seat positions under the
trip row lock, so duplicate requests and double charges are rejected and seats reopen on
decline/cancel/expiry. See `GAPS_AND_PENDING.md` R4.

---

### P1 — Late M-Pesa callback after expiry (Closed)

Expiry now fails the pending checkout, and a late successful Daraja callback is reconciled to
the wallet exactly once (idempotent) instead of being lost. See `GAPS_AND_PENDING.md` R5.

---

### P1 — Live tracking link (Closed)

The in-transit ride screen exposes the private `live_share_token` tracker (`/track/:token`)
with Web Share/clipboard, gated on PIN verification. See `GAPS_AND_PENDING.md` S4.

---

### P0 — Destination-stage geofence completion (Closed)

`Transit.update_location/3` calls `check_destination_geofence/3`, which completes in-transit
bookings idempotently once the shared GPS is within 200 m of the destination stage. The driver
**Complete ride** button remains the manual fallback for denied GPS/dead zones. See
`GAPS_AND_PENDING.md` S6.

### P2 — Traveller ride history and receipt index (Closed)

`/rides` lists active/pending rides, completed receipts and closed rides, each linked back to
`/rides/:id`, backed by the traveller bookings query. See `GAPS_AND_PENDING.md` R7.

---

### P2 — Saved M-Pesa payer number (Closed)

The wallet stores, uses and resets a payer number for STK top-ups, and the ride checkout
defaults to it. See `GAPS_AND_PENDING.md` R8.

---

### P2 — In-app notification centre (Closed)

`/notifications` is a persisted inbox for match, PIN, stage, ride and route-alert events with
read/unread state; the header bell opens it. See `GAPS_AND_PENDING.md` S5.

---

## 5. The loop, with break points marked

```text
Search -> Match -> Seat -> Pay Vroom fee -> Wait for driver -> Accepted
   |        |        |          |                 |              |
   |        |        |          |                 +-- accept → handshake PIN (both flows aligned)
   |        |        |          +-- Closed: stage must be activated after virtual-stage fee
   |        |        |          |                 |              +-- Closed: Pochi/phone only after PIN
   |        |        |          |                 +-- Closed: pending request resumes from nav
   |        |        |          +-- P0 sandbox/demo can fake payment
   |        |        +-- Closed: seats reserved for pending payment/driver/accepted
   |        +-- Closed: traveller cancel / no-show / accepted timeout
   +-- Closed: /rides history and receipt index
                                      |
                                      v
                              PIN verified -> in_transit
                                      |
                                      +-- Closed: private tracking link exposed
                                      +-- fuel share is paid off-platform by design (not a gap)
                                      v
                         Ride completes (Closed: destination geofence 200 m + manual fallback)
                                      |
                                      +-- Closed: PIN timeout / cancel / no-show exits
                                      v
                              Receipt -> Rating -> Wallet
                                      |
                                      +-- Closed: /rides historical ride list
```

---

## 6. Recommended closure order

1. ~~Decide the canonical PIN/accept order.~~ Closed: accept → handshake PIN is the aligned
   order for both flows.
2. **Make production real:** live Daraja, real OTP/Firebase, remove demo mode, remove the
   simulate-payment control from live builds. *(open P0)*
3. ~~Gate stages on virtual-stage activation: only show paid/active stages in Explore.~~ Closed
   (`GAPS_AND_PENDING.md` S2).
4. ~~Fix the handshake privacy leak: Pochi/phone only after `pin_verified_at`.~~ Closed (R1).
5. ~~Keep the traveller oriented: pending-request nav, countdown and retry/cancel.~~ Closed (R2).
6. ~~Add safe exits: traveller cancel, no-show report, accepted-booking timeout/refund,
   PIN-lock resolution.~~ Closed (R3/D5/D7).
7. ~~Close the payment race: reserve seats for pending payments, reject duplicate pending
   requests, and reconcile late callbacks after expiry.~~ Closed (R4/R5).
8. ~~Expose the tracking link after PIN.~~ Closed (S4).
9. ~~Add ride history, saved payer number and the notification/route-alert inbox.~~ Closed
   (R7/R8/S5).
10. Post-launch: the rider navigation proposal `Stages · Rides · Account` awaits product
    approval (do not ship without it), plus the remaining AI/notification polish.

---

## 7. Source references

- [ALIGNED_REQUIREMENTS.md — navigation and UX (driver tabs shipped; rider proposal pending)](ALIGNED_REQUIREMENTS.md)
- [PROJECT_SPEC-v2.md — traveller flow and handshake](../PROJECT_SPEC-v2.md)
- [docs/TESTER_GUIDE.md — scripted traveller journey](TESTER_GUIDE.md)
- [docs/ROADMAP.md — booking state machine and workflow](ROADMAP.md)
- [README.md — product summary and routes](../README.md)
- [lib/virtual_stage/transit.ex](../lib/virtual_stage/transit.ex)
- [lib/virtual_stage_web/live/traveler_live/explore.ex](../lib/virtual_stage_web/live/traveler_live/explore.ex)
- [lib/virtual_stage_web/live/ride_live/active.ex](../lib/virtual_stage_web/live/ride_live/active.ex)
- [test/virtual_stage_web/live/traveller_journey_test.exs](../test/virtual_stage_web/live/traveller_journey_test.exs)
- [docs/DRIVER_JOURNEY_AUDIT.md — corrected driving flow](DRIVER_JOURNEY_AUDIT.md)
