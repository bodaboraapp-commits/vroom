# Vroom â€” Gaps, Pending Driver Items & Pending Rider Items

Consolidated backlog derived from [TRAVELER_JOURNEY_AUDIT.md](TRAVELER_JOURNEY_AUDIT.md),
[DRIVER_JOURNEY_AUDIT.md](DRIVER_JOURNEY_AUDIT.md), [ROADMAP.md](ROADMAP.md) and the current
LiveView/context code.

**Matching lifecycle:** matching is successful/ends when the **driver accepts** after the
rider paid the matchmaking fee; the handshake PIN makes matching **complete**; the ride is
**complete** when the riderâ€™s GPS reaches the destination stage.

**Business model:** matchmaking only. Vroom collects the **rider matchmaking fee** and the
**driver non-refundable virtual-stage fee per trip**. Fuel share is display-only and is paid
directly through the driverâ€™s Lipa na Pochi number â€” it is **not a gap** or a platform
settlement item.

**Types:** `Gap` = current loop is broken or unsafe Â· `Pending driver` = driver-side item not
built/finished Â· `Pending rider` = rider-side item not built/finished Â· `Shared` = affects both.

| ID | Type | Area | Item | Current state | Severity | Needed to close |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| S1 | Shared | Production providers | Real OTP, live Daraja, real KYC, remove demo mode | `VROOM_DEMO_MODE=1`; Daraja sandbox; Firebase login off; simulated verification | **P0** | Configure production providers and disable simulator/simulate-payment paths |
| S2 | Shared | Stage activation | Driver virtual-stage fee and accepted-into-stage state | Closed: create starts `pending_activation`; credit/wallet/M-Pesa activation is required before matching | Closed | — |
| S3 | Gap | Matching | Matching lifecycle | Closed: driver accept stamps `accepted_at` (matching success); PIN stamps `pin_verified_at` (matching complete); destination geofence completes the ride | Closed | â€” |
| S4 | Shared | Live tracking | Shareable live-ride link | Closed: in-transit ride screen exposes the private tracking link with Web Share/clipboard | Closed | — |
| S5 | Shared | Notifications | In-app notification centre / route-alert status | Push/SMS exists; no in-app inbox or alert status | **P2** | Add notification/route-alert status surface |
| S6 | Shared | Completion | Destination-stage geofence ride completion | Closed: `update_location/3` auto-completes in-transit bookings within 200 m of the destination stage; manual **Complete ride** remains a fallback | Closed | â€” |
| D1 | Pending driver | Driver verification | Real KYC/AI review | Verification docs are collected, but approval uses simulated AI findings | **P0** | Wire Smile ID/real identity provider and webhook |
| D2 | Pending driver | Vehicle setup | Vehicle photo upload + AI extraction | Vehicle form still uses **Car photo URL**; AI extraction endpoint not wired to onboarding | **P1** | Upload/compress photo and auto-fill make/model/colour/plate |
| D4 | Pending driver | Stage lifecycle | Edit/close/cancel/expire a stage | Closed: edit route, close/cancel controls, confirmation and 15-minute expiry worker | Closed | — |
| D5 | Pending driver | Post-accept safety | Driver cancel, traveller no-show, accepted timeout | Closed: driver can cancel an accepted match, mark a traveller no-show, or let the 20-minute PIN timeout release it; the traveller is refunded and seats reopen | Closed | â€” |
| D6 | Pending driver | Fee model | Driver acceptance fee | Closed: acceptance no longer charges a driver fee; stage fee is collected at activation | Closed | — |
| D7 | Pending driver | PIN safety | PIN-lock/no-show resolution | 5 failed PINs queue a dossier but booking stays `accepted` | **P1** | Admin resolution/refund/re-PIN path |
| D8 | Pending driver | History | Ride/earnings history | Closed: `/driver/history` lists completed rides, receipts, CO₂, stage-fee spend and direct fuel-share reference | Closed | — |
| R1 | Gap | Rider privacy | Pochi/driver phone before PIN | Revealed immediately after `accepted`, before PIN verification | **P0** | Gate contact/Pochi on `pin_verified_at`; keep chat guard |
| R2 | Gap | Rider navigation | Pending request disappears | `active_ride_for` only returns `accepted`/`in_transit`; no pending card | **P0** | Add pending-request card/nav with countdown, retry and cancel |
| R3 | Pending rider | Cancellation | Rider cancel/no-show after payment | No rider cancel control; only driver decline or timeout | **P1** | Add cancel rules, refunds and accepted-booking timeout |
| R4 | Gap | Seat reservation | Pending payment does not hold seats | Availability ignores `pending_payment`; duplicate requests/charges possible | **P1** | Reserve seats or reject duplicate pending requests atomically |
| R5 | Gap | M-Pesa reconciliation | Late callback after payment expiry | Expiry cancels booking but does not fail checkout; late callback can charge a cancelled booking | **P1** | Fail checkout on expiry; refund/reconcile late success |
| R7 | Pending rider | History | Ride history/receipt index | Closed: `/rides` lists active/pending, completed receipts and closed rides with deep links back to each ride | Closed | — |
| R8 | Pending rider | Payment UX | Saved M-Pesa payer number | Checkout defaults to account phone; no saved payer preference | **P2** | Persist payer number with an explicit reset |

---

## Counts

| Type | P0 | P1 | P2 | Closed/decision |
| :--- | ---: | ---: | ---: | ---: |
| Shared | 2 | 1 | 1 | 2 |
| Pending driver | 2 | 3 | 1 | 1 |
| Pending rider | 2 | 3 | 2 | â€” |
| **Total** | **6** | **7** | **4** | **3** |

---

## Updated priority list (post-ship)

Shipped: S2, S3, S4, S6, D4, D6, D8, R7. User roadmap order remains **1 → 3 → 2**.

1. **Production providers (P0):** S1/D1 — live Daraja, real OTP and real KYC.
2. **Trust/safety/recovery (P0/P1):** R1/R2/R3/R4/R5/D2/D5/D7 — Pochi gate, pending-request
   continuity, cancellation/no-show, seat holds, M-Pesa reconciliation, vehicle upload and
   PIN-lock resolution.
3. **Remaining polish (P2):** S5/R8 — notification centre and saved payer number.

Closed in this cycle: driver stage fee/activation, stage edit/close/cancel/expiry, acceptance
fee removal, rider + driver ride history/receipt indexes, live tracking link, and geofence
completion.

**By design, not backlog:** fuel share display and direct Pochi payment; no platform fuel
settlement, acknowledgement or reconciliation.
