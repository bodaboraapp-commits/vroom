# Vroom — Gaps, Pending Driver Items & Pending Rider Items

Consolidated backlog derived from [TRAVELER_JOURNEY_AUDIT.md](TRAVELER_JOURNEY_AUDIT.md),
[DRIVER_JOURNEY_AUDIT.md](DRIVER_JOURNEY_AUDIT.md), [ROADMAP.md](ROADMAP.md) and the current
LiveView/context code.

**Matching lifecycle:** matching is successful/ends when the **driver accepts** after the
rider paid the matchmaking fee; the handshake PIN makes matching **complete**; the ride is
**complete** when the rider’s GPS reaches the destination stage.

**Business model:** matchmaking only. Vroom collects the **rider matchmaking fee** and the
**driver non-refundable virtual-stage fee per trip**. Fuel share is display-only and is paid
directly through the driver’s Lipa na Pochi number — it is **not a gap** or a platform
settlement item.

**Types:** `Gap` = current loop is broken or unsafe · `Pending driver` = driver-side item not
built/finished · `Pending rider` = rider-side item not built/finished · `Shared` = affects both.

| ID | Type | Area | Item | Current state | Severity | Needed to close |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| S1 | Shared | Production providers | Real OTP, live Daraja, real KYC, remove demo mode | `VROOM_DEMO_MODE=1`; Daraja sandbox; Firebase login off; simulated verification | **P0** | Configure production providers and disable simulator/simulate-payment paths |
| S2 | Shared | Stage activation | Driver virtual-stage fee and accepted-into-stage state | Closed: create starts `pending_activation`; credit/wallet/M-Pesa activation is required before matching | Closed | — |
| S3 | Gap | Matching | Matching lifecycle | Closed: driver accept stamps `accepted_at` (matching success); PIN stamps `pin_verified_at` (matching complete); destination geofence completes the ride | Closed | — |
| S4 | Shared | Live tracking | Shareable live-ride link | Closed: in-transit ride screen exposes the private tracking link with Web Share/clipboard | Closed | — |
| S5 | Shared | Notifications | In-app notification centre / route-alert status | **Closed** - `/notifications` inbox persisted for match, PIN, stage, ride and alert events with read/unread | - | Keep notification coverage for new events |
| S6 | Shared | Completion | Destination-stage geofence ride completion | Closed: `update_location/3` auto-completes in-transit bookings within 200 m of the destination stage; manual **Complete ride** remains a fallback | Closed | — |
| D1 | Pending driver | Driver verification | Real KYC/AI review | Verification docs are collected, but approval uses simulated AI findings | **P0** | Wire Smile ID/real identity provider and webhook |
| D2 | Pending driver | Vehicle setup | Vehicle photo upload | Closed: onboarding uploads a car photo, stores it on the vehicle and serves it from `/vehicle-photo/:id`; manual make/model/colour/plate entry remains | Closed | — |
| D4 | Pending driver | Stage lifecycle | Edit/close/cancel/expire a stage | Closed: edit route, close/cancel controls, confirmation and 15-minute expiry worker | Closed | — |
| D5 | Pending driver | Post-accept safety | Driver cancel, traveller no-show, accepted timeout | Closed: driver can cancel an accepted match, mark a traveller no-show, or let the 20-minute PIN timeout release it; the traveller is refunded and seats reopen | Closed | — |
| D6 | Pending driver | Fee model | Driver acceptance fee | Closed: acceptance no longer charges a driver fee; stage fee is collected at activation | Closed | — |
| D7 | Pending driver | PIN safety | PIN-lock/no-show resolution | **Closed** - admin can reissue a PIN or cancel/refund; driver cancel and traveller no-show release seats and refund | - | Keep tests for reissue/refund |
| D8 | Pending driver | History | Ride/earnings history | Closed: `/driver/history` lists completed rides, receipts, CO₂, stage-fee spend and direct fuel-share reference | Closed | — |
| D9 | Pending driver | Navigation | Driver bottom navigation | **Shipped in the current iteration**: four tabs Request · Stage · Trips · Account; `/driver/requests` queue with accept/decline, 15-minute countdown/expiry, active-trip list and PubSub refresh; Request/Trips/Account count badges on all driver screens (including `/settings` and `/wallet`); Requests-first landing (`/driver/requests` when a request is pending, otherwise `/driver`); Stage/Trips/Account routes and bottom-nav active states; desktop driver rail labels and page-title→section active mapping match every driver screen | Closed | — |
| D10 | Pending driver | Navigation polish | Shared ride-screen Trips highlight | **Remaining non-blocking polish**: the shared `/rides/:id` ride screen still uses `active={:ride}`, so it does not highlight **Trips** for a driver (that screen is a WIP file owned by another workstream; do not modify it). Everything else in the approved driver-nav contract — tabs, routes, queue, count badges, Requests-first landing and the desktop title→section mappings — is shipped | P2 | Highlight Trips on the shared ride screen for the driver view (preferred: pass the active section explicitly instead of deriving it) |
| R1 | Gap | Rider privacy | Pochi/driver phone before PIN | Closed: phone and Lipa na Pochi are only rendered after `pin_verified_at`; pre-PIN UI shows a locked-contact notice | Closed | — |
| R2 | Gap | Rider navigation | Pending request disappears | Closed: `current_booking_for/1` includes pending payment/pending driver, so `/ride` and rider shortcuts resume the waiting page | Closed | — |
| R3 | Pending rider | Cancellation | Rider cancel/no-show after payment | Closed: rider can cancel pending/accepted bookings with refund and seat release; no-show/timeout paths are covered by D5 | Closed | — |
| R4 | Gap | Seat reservation | Pending payment does not hold seats | Closed: pending-payment/driver/accepted bookings reserve their seat positions under the trip row lock | Closed | — |
| R5 | Gap | M-Pesa reconciliation | Late callback after payment expiry | Closed: expiry fails the checkout and late successes are reconciled to the wallet exactly once | Closed | — |
| R7 | Pending rider | History | Ride history/receipt index | Closed: `/rides` lists active/pending, completed receipts and closed rides with deep links back to each ride | Closed | — |
| R8 | Pending rider | Payment UX | Saved M-Pesa payer number | Closed: wallet saves/uses/resets a payer number for STK top-ups; ride checkout defaults to it | Closed | — |
| R9 | Pending rider | Navigation | Rider bottom-navigation redesign (`Stages · Rides · Account`) | **PROPOSED, not shipped**: rider navigation is unchanged at Home · Explore · Ride · History · Wallet; the proposal awaits product approval | Pending approval | Product approval first, then implement the tab, badge and landing rules |

---

## Counts

| Type | P0 | P1 | P2 | Closed/decision |
| :--- | ---: | ---: | ---: | ---: |
| Shared | 1 | 0 | 0 | 5 |
| Pending driver | 1 | 0 | 1 | 7 |
| Pending rider | 0 | 0 | 0 | 7 |
| **Total** | **2** | **0** | **1** | **19** |

R9 (rider navigation proposal) is pending product approval and is not counted in the P0/P1/P2
columns. D10 is the only remaining driver-nav item (the ride-screen **Trips** highlight); landing,
badges and the desktop title→section mappings are shipped.

---

## Updated priority list (post-ship)

Shipped: all rider P1/P2 items (R1–R8), driver P1/P2 items (D2, D4–D8) and the approved driver
bottom navigation **Request · Stage · Trips · Account** (D9), including the Requests-first
landing rule and the Request/Trips/Account count badges. Remaining launch blockers are
production-only.

1. **Production providers (P0):** S1/D1 — live Daraja, real OTP and real KYC, remove demo mode.
2. **Driver nav polish (P2, non-blocking):** D10 — highlight **Trips** on the shared
   `/rides/:id` ride screen for the driver view.
3. **Rider navigation proposal (pending approval):** `Stages · Rides · Account` is **PROPOSED
   and NOT shipped**; rider navigation is unchanged in this iteration. Do not start it until
   product approval.
4. **Post-launch enhancements (optional):** AI extraction from uploaded vehicle photos; deeper
   notification/route-alert controls beyond the shipped channel preferences. Not launch blockers.

Closed in this cycle: driver stage fee/activation, stage edit/close/cancel/expiry, acceptance
fee removal, rider + driver ride history/receipt indexes, live tracking link, geofence
completion, pre-PIN contact privacy, pending-request navigation continuity, rider
cancellation/refunds, seat holds, M-Pesa reconciliation, PIN-lock recovery, notification
inbox, per-channel notification preferences, route-alert edit/pause/resume/cancel/delete,
vehicle photo upload, saved M-Pesa payer number and the driver bottom navigation
(Request · Stage · Trips · Account) with its `/driver/requests` queue, 15-minute response
countdown and count badges.

**By design, not backlog:** fuel share display and direct Pochi payment; no platform fuel
settlement, acknowledgement or reconciliation.
