# Vroom ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â Gaps, Pending Driver Items & Pending Rider Items

Consolidated backlog derived from [TRAVELER_JOURNEY_AUDIT.md](TRAVELER_JOURNEY_AUDIT.md),
[DRIVER_JOURNEY_AUDIT.md](DRIVER_JOURNEY_AUDIT.md), [ROADMAP.md](ROADMAP.md) and the current
LiveView/context code.

**Matching lifecycle:** matching is successful/ends when the **driver accepts** after the
rider paid the matchmaking fee; the handshake PIN makes matching **complete**; the ride is
**complete** when the riderÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢s GPS reaches the destination stage.

**Business model:** matchmaking only. Vroom collects the **rider matchmaking fee** and the
**driver non-refundable virtual-stage fee per trip**. Fuel share is display-only and is paid
directly through the driverÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢s Lipa na Pochi number ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â it is **not a gap** or a platform
settlement item.

**Types:** `Gap` = current loop is broken or unsafe Ãƒâ€šÃ‚Â· `Pending driver` = driver-side item not
built/finished Ãƒâ€šÃ‚Â· `Pending rider` = rider-side item not built/finished Ãƒâ€šÃ‚Â· `Shared` = affects both.

| ID | Type | Area | Item | Current state | Severity | Needed to close |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| S1 | Shared | Production providers | Real OTP, live Daraja, real KYC, remove demo mode | `VROOM_DEMO_MODE=1`; Daraja sandbox; Firebase login off; simulated verification | **P0** | Configure production providers and disable simulator/simulate-payment paths |
| S2 | Shared | Stage activation | Driver virtual-stage fee and accepted-into-stage state | Closed: create starts `pending_activation`; credit/wallet/M-Pesa activation is required before matching | Closed | Ã¢â‚¬â€ |
| S3 | Gap | Matching | Matching lifecycle | Closed: driver accept stamps `accepted_at` (matching success); PIN stamps `pin_verified_at` (matching complete); destination geofence completes the ride | Closed | ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â |
| S4 | Shared | Live tracking | Shareable live-ride link | Closed: in-transit ride screen exposes the private tracking link with Web Share/clipboard | Closed | Ã¢â‚¬â€ |
| S5 | Shared | Notifications | In-app notification centre / route-alert status | **Closed** - `/notifications` inbox persisted for match, PIN, stage, ride and alert events with read/unread | - | Keep notification coverage for new events |
| S6 | Shared | Completion | Destination-stage geofence ride completion | Closed: `update_location/3` auto-completes in-transit bookings within 200 m of the destination stage; manual **Complete ride** remains a fallback | Closed | ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â |
| D1 | Pending driver | Driver verification | Real KYC/AI review | Verification docs are collected, but approval uses simulated AI findings | **P0** | Wire Smile ID/real identity provider and webhook |
| D2 | Pending driver | Vehicle setup | Vehicle photo upload | Closed: onboarding uploads a car photo, stores it on the vehicle and serves it from `/vehicle-photo/:id`; manual make/model/colour/plate entry remains | Closed | — |
| D4 | Pending driver | Stage lifecycle | Edit/close/cancel/expire a stage | Closed: edit route, close/cancel controls, confirmation and 15-minute expiry worker | Closed | Ã¢â‚¬â€ |
| D5 | Pending driver | Post-accept safety | Driver cancel, traveller no-show, accepted timeout | Closed: driver can cancel an accepted match, mark a traveller no-show, or let the 20-minute PIN timeout release it; the traveller is refunded and seats reopen | Closed | ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â |
| D6 | Pending driver | Fee model | Driver acceptance fee | Closed: acceptance no longer charges a driver fee; stage fee is collected at activation | Closed | Ã¢â‚¬â€ |
| D7 | Pending driver | PIN safety | PIN-lock/no-show resolution | **Closed** - admin can reissue a PIN or cancel/refund; driver cancel and traveller no-show release seats and refund | - | Keep tests for reissue/refund |
| D8 | Pending driver | History | Ride/earnings history | Closed: `/driver/history` lists completed rides, receipts, COÃ¢â€šâ€š, stage-fee spend and direct fuel-share reference | Closed | Ã¢â‚¬â€ |
| R1 | Gap | Rider privacy | Pochi/driver phone before PIN | Closed: phone and Lipa na Pochi are only rendered after `pin_verified_at`; pre-PIN UI shows a locked-contact notice | Closed | â€” |
| R2 | Gap | Rider navigation | Pending request disappears | Closed: `current_booking_for/1` includes pending payment/pending driver, so `/ride` and rider shortcuts resume the waiting page | Closed | â€” |
| R3 | Pending rider | Cancellation | Rider cancel/no-show after payment | Closed: rider can cancel pending/accepted bookings with refund and seat release; no-show/timeout paths are covered by D5 | Closed | — |
| R4 | Gap | Seat reservation | Pending payment does not hold seats | Closed: pending-payment/driver/accepted bookings reserve their seat positions under the trip row lock | Closed | — |
| R5 | Gap | M-Pesa reconciliation | Late callback after payment expiry | Closed: expiry fails the checkout and late successes are reconciled to the wallet exactly once | Closed | — |
| R7 | Pending rider | History | Ride history/receipt index | Closed: `/rides` lists active/pending, completed receipts and closed rides with deep links back to each ride | Closed | Ã¢â‚¬â€ |
| R8 | Pending rider | Payment UX | Saved M-Pesa payer number | Closed: wallet saves/uses/resets a payer number for STK top-ups; ride checkout defaults to it | Closed | — |

---

## Counts

| Type | P0 | P1 | P2 | Closed/decision |
| :--- | ---: | ---: | ---: | ---: |
| Shared | 1 | 0 | 0 | 5 |
| Pending driver | 1 | 0 | 0 | 6 |
| Pending rider | 0 | 0 | 0 | 7 |
| **Total** | **2** | **0** | **0** | **18** |

---

## Updated priority list (post-ship)

Shipped: all rider P1/P2 items (R1–R8) and driver P1/P2 items (D2, D4–D8). Remaining launch blockers are production-only.

1. **Production providers (P0):** S1/D1 — live Daraja, real OTP and real KYC, remove demo mode.
2. **Post-launch enhancements:** optional AI extraction from uploaded vehicle photos; notification
   preferences and deeper route-alert management. These are not launch blockers.

Closed in this cycle: driver stage fee/activation, stage edit/close/cancel/expiry, acceptance
fee removal, rider + driver ride history/receipt indexes, live tracking link, geofence
completion, pre-PIN contact privacy, pending-request navigation continuity, rider
cancellation/refunds, seat holds, M-Pesa reconciliation, PIN-lock recovery, notification
inbox, vehicle photo upload and saved M-Pesa payer number.

**By design, not backlog:** fuel share display and direct Pochi payment; no platform fuel
settlement, acknowledgement or reconciliation.
