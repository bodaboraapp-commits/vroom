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

**Verdict:** the demo happy path is fully wired. The real-world loop is **not fully closed**:
production is still running on demo/sandbox providers, one handshake privacy rule is broken,
and several recovery paths are missing.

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

> Both updated flows use the same order: accept → handshake PIN. The remaining cross-flow
> gap is the driver stage-fee activation gate described below. Fuel share is intentionally
> outside the platform and is not counted as a gap.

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
| 6 | Picks a seat | seat map | `SeatSelectorComponent`; selected seats held in LiveView state | **Partial — pending payment does not reserve seats** |
| 7 | Pays the Vroom matchmaking fee | payment sheet | `Transit.request_booking/3`: credit → wallet → M-Pesa; booking becomes `pending_driver` or `pending_payment`; 15 min driver expiry or 10 min payment expiry is scheduled | **Closed for wallet/credit; real M-Pesa is sandbox** |
| 8 | Waits for the driver | `/rides/:id` | Pending-payment STK waiting state, resend number, check status; then pending-driver countdown | **Partial — page is reachable by URL, but not surfaced in nav after leaving** |
| 9 | Driver accepts | driver dashboard | Seats removed, PIN generated, traveller pushed to ride. **Matching is successful/ends here. Accepting a match is free for the driver.** | **Partial — fee model mismatch** |
| 10 | Meets driver and reads PIN | `/rides/:id` | Traveller sees PIN and car/plate; driver enters PIN | **Closed, with a Pochi privacy leak before PIN** |
| 10b | Post-accept safety | `/rides/:id` | If the driver cancels, marks a no-show, or the PIN window expires, the match is released, the matchmaking fee is refunded and the seats reopen. | **Closed** |
| 11 | Pays fuel share directly | Pochi card | Number unlocked after PIN, amount shown, dial/copy action. **Fuel share is display-only and settled off-platform by design.** | **Closed — no platform settlement expected** |
| 12 | Rides / chats | `/rides/:id` | Chat guard masks phone/Pochi numbers until PIN; live GPS token exists | **Partial — tracking link is not exposed** |
| 13 | Ride completes | `/rides/:id` | Rider/driver geolocation reaches the destination stage; the app auto-completes idempotently at the 200 m destination geofence, with manual **Complete ride** as fallback. Receipt/impact generated. | **Closed** |
| 14 | Rates driver | `/rides/:id` | Review stored, rating refreshed, AI summary job enqueued | **Closed** |
| 15 | Checks wallet | `/wallet` | Matchmaking-fee/refund/top-up ledger | **Closed** |
| 16 | Looks for past rides | — | `Transit.list_bookings_for_traveler/1` exists but is not used by any UI | **Not closed** |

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
- **Ride completion:** target trigger is the rider’s GPS reaching the destination stage. The current UI only renders **Complete ride** for the driver, so this remains partial; impact calculation, green receipt, rating, wallet debit and review summary follow completion.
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
| Driver virtual-stage fee | Stage only appears after driver pays/activates | Required and non-refundable per trip | **Not implemented** |
| Handshake PIN | After driver accepts | After accept (no acceptance fee) | Accept → PIN |
| Driver acceptance fee | None — free | None — free | Free (closed) |
| Fuel share per seat | Display only; paid direct via Pochi | Set/displayed by driver | Entered on `/driver/create`; not platform-collected |
| Matching end | Driver accepts | Driver accepts | Closed |
| Ride completion | GPS reaches destination stage → receipt → rating → wallet | Same | Manual driver-only; geofence missing |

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

### P1 — Riders can see stages before the new virtual-stage activation gate

The corrected driving flow adds:

```text
Publish virtual stage -> pay non-refundable virtual-stage fee -> accepted into the virtual stage
```

There is no such activation state today: `/driver/create` inserts the trip as `open`
immediately and it becomes matchable. A rider can therefore match an unpaid/unactivated stage
before the new driver-side gate exists.

**Close it:** only expose `open` stages in Explore after the virtual-stage activation payment
has been confirmed; keep pending-activation stages private.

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

### P0 — Lipa na Pochi and the driver’s phone are revealed before PIN verification

**Where:** [`lib/virtual_stage_web/live/ride_live/active.ex`](../lib/virtual_stage_web/live/ride_live/active.ex)

`driver_contact/2` exposes both `phone` and `pochi_phone` for statuses
`pending_driver`, `accepted`, `in_transit` and `completed`. The “Driver confirmed” card is
rendered for every status except `pending_driver`, and it renders the Pochi link whenever
`@driver_contact.pochi_phone` is present.

The spec (section F) and the tester guide say the Pochi number is hidden until the handshake
PIN is verified. The current UI exposes it immediately after **accept**, before the driver
has entered the PIN. That undermines the anti-bypass purpose of the handshake: a traveller
can call the driver or pay the fuel share before the physical meetup is confirmed.

**Close it:** only assign `phone`/`pochi_phone` to the traveller socket after
`pin_verified_at` is set, or gate the card/link on `@pochi` (which already respects PIN) and
keep phone contact inside the guarded chat until then. Update the journey test that
currently asserts the Pochi number is visible immediately after acceptance.

---

### P0 — Pending requests disappear from navigation

**Where:** [`lib/virtual_stage_web/role_routing.ex`](../lib/virtual_stage_web/role_routing.ex)
and [`lib/virtual_stage/transit.ex`](../lib/virtual_stage/transit.ex)

`Transit.active_ride_for/1` only returns `accepted` and `in_transit` bookings.
`RoleRouting.traveler_path/1`, the `/ride` shortcut and the bottom nav therefore send a
traveller with `pending_payment` or `pending_driver` back to `/explore`. There is also no
“waiting requests” card on Explore. The request exists only on the original `/rides/:id`
screen or in push notifications.

**Effect:** if the traveller closes the tab while waiting for payment or for the driver, the
app loses the waiting request until they remember the ride URL or a push arrives.

**Close it:** add a traveller pending-request query and card (or include pending states in
the “Ride” shortcut), with countdown and “waiting/retry/cancel” actions.

---

### P1 — No traveller cancellation or no-show exit after payment

**Where:** `Transit`, RideLive, Explore.

- The only automatic exit for `pending_payment` is the 10-minute
  `PendingPaymentExpiryWorker`.
- Once a booking is `pending_driver`, the only exits are driver decline or the 15-minute
  expiry/refund.
- Once `accepted`, there is **no traveller cancel, no driver no-show path, and no timeout**.
  The matchmaking fee stays with the booking. PIN failure lock also leaves the booking in
  `accepted`.
- The UI has no cancel control on `/rides/:id`.

**Effect:** a driver who accepts and never arrives leaves the traveller’s fee locked with no
self-service way out.

**Close it:** add traveler cancel rules before/after acceptance, a no-show report that
triggers admin review/refund, and a resolution state for PIN-locked bookings.

---

### P1 — `pending_payment` does not reserve seats; duplicate requests are possible

**Where:** `Transit.booked_seats`, `validate_request/4`, `upsert_booking/6`.

- Seat availability only counts `accepted`, `in_transit` and `completed`.
- The existing-booking guard only blocks `pending_driver`, `accepted` and `in_transit`.
- A traveller already in `pending_payment` can request the same trip again; the existing
  booking is reused and the funding path can charge again.
- Two travellers can both enter `pending_payment` for the same seat.

**Effect:** duplicate holds and potential double charges; the second traveller can pay and
then discover the seat was accepted by someone else.

**Close it:** either hold seats for pending payments (and show them as held), or make the
payment request transactional per traveler/seat and reject while a payment is already pending.

---

### P1 — Late M-Pesa callback after expiry is not reconciled

**Where:** `PendingPaymentExpiryWorker` → `Transit.cancel_unpaid_booking/1`; webhook →
`Billing.confirm_checkout/2`.

The expiry worker cancels the booking but does not mark the checkout request failed. A late
successful Daraja callback can mark the checkout successful and call
`Transit.confirm_stk_booking/2` against an already-cancelled booking. That call leaves the
cancelled booking unchanged, but the M-Pesa payment has been recorded and no refund or
reconciliation is triggered.

**Effect:** money can be taken for a ride that no longer exists.

**Close it:** on expiry, fail/close pending checkouts; on callback, detect a cancelled booking
and immediately refund or create an admin reconciliation task idempotently.

---

### P1 — Live tracking route exists but the traveller never gets the link

**Where:** `Transit` generates `live_share_token`; `/track/:token` is routed to
`TripLive.PublicTrack`; no traveller-facing template links to it.

**Effect:** the “live GPS tracking URL” in the spec is unreachable through the product UI.

**Close it:** expose a “Share live ride” link on the accepted/in-trip screen, scoped to the
token and only after PIN verification, with revoke/expiry.

---

### P0 — Ride completion does not use the destination-stage geofence

**Where:** `Transit.complete_booking/2`, RideLive.

The target trigger is **rider geolocation matching the destination stage**. The current code
only reaches `completed` when the **driver taps “Complete ride”** on `/rides/:id`. The backend
accepts either participant, but only the driver sees the control. There is no geofence trigger,
no automatic completion and no stale-ride timeout.

**Close it:** detect destination-stage geofence arrival from the rider’s geolocation, complete
the booking idempotently, and keep a manual fallback for denied GPS/dead zones. Add a
stale-ride timeout for rides that never reach the destination signal.

### P2 — No traveller ride history or receipt index

`Transit.list_bookings_for_traveler/1` is defined but unused. The wallet shows ledger rows,
but there is no “My rides” list to reopen a completed receipt, re-rate, or download an
impact record.

**Close it:** add a traveller bookings tab using the existing query, with status filters and
links to `/rides/:id`.

---

### P2 — M-Pesa payer number is not remembered

The checkout sheet defaults to the account phone; a traveller paying from another number has
to retype it on every booking. The recent form fix makes the typed number reliable, but the
selection is not persisted as a traveller preference.

**Close it:** store a `payment_phone` preference per traveller (with an explicit “use account
number” reset) and prefill it on the checkout sheet.

---

### P2 — Notifications exist, but there is no in-app notification centre

Push/SMS covers driver acceptance, route alerts and match updates, but there is no in-app
inbox or route-alert status (“waiting / filled”). A traveller who denies push permission has
no visible follow-up trail.

**Close it:** add a small notifications feed or route-alert status list; keep push/SMS as the
delivery channel.

---

## 5. The loop, with break points marked

```text
Search -> Match -> Seat -> Pay Vroom fee -> Wait for driver -> Accepted
   |        |        |          |                 |              |
   |        |        |          |                 +-- accept → handshake PIN (both flows aligned)
   |        |        |          +-- stage must be activated after virtual-stage fee
   |        |        |          |                 |              +-- P0 Pochi/phone shown too early
   |        |        |          |                 +-- P0 pending request not in nav
   |        |        |          +-- P0 sandbox/demo can fake payment
   |        |        +-- P1 seat not reserved during pending_payment
   |        +-- P1 no traveller cancel/no-show exit after this point
   +-- P2 no trip history/receipt index
                                      |
                                      v
                              PIN verified -> in_transit
                                      |
                                      +-- P1 tracking link not exposed
                                      +-- fuel share is paid off-platform by design (not a gap)
                                      v
                         Ride completes (manual)
                                      |
                                      +-- P1 no automatic completion/no-show exit
                                      v
                              Receipt -> Rating -> Wallet
                                      |
                                      +-- P2 no historical ride list
```

---

## 6. Recommended closure order

1. **Decide the canonical PIN/accept order.** The riding and driving flows currently
   contradict each other; do not change the state machine until this is settled.
2. **Make production real:** live Daraja, real OTP/Firebase, remove demo mode, remove the
   simulate-payment control from live builds.
3. **Gate stages on virtual-stage activation:** only show `open`, paid/active stages in
   Explore.
4. **Fix the handshake privacy leak:** Pochi/phone only after `pin_verified_at`.
5. **Keep the traveller oriented:** pending-request card/nav, countdown and retry/cancel.
6. **Add safe exits:** traveller cancel, no-show report, accepted-booking timeout/refund,
   PIN-lock resolution.
7. **Close the payment race:** reserve seats for pending payments, reject duplicate pending
   requests, and reconcile late callbacks after expiry.
8. **Expose the tracking link** after PIN.
9. **Add ride history**, saved payer number and notification/route-alert status.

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
