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
| S2 | Shared | Stage activation | Driver virtual-stage fee and “accepted into the stage” state | Not implemented; `/driver/create` opens a free stage immediately | **P0** | Add non-refundable stage fee, activation payment, `pending → active` state, gate matching |
| S3 | Gap | Matching | Matching lifecycle | Closed: driver accept stamps `accepted_at` (matching success); PIN stamps `pin_verified_at` (matching complete); destination geofence completes the ride | Closed | — |
| S4 | Shared | Live tracking | Shareable live-ride link | `live_share_token` and `/track/:token` exist, but no UI link | **P1** | Expose a tracking link after PIN, with expiry/revoke |
| S5 | Shared | Notifications | In-app notification centre / route-alert status | Push/SMS exists; no in-app inbox or alert status | **P2** | Add notification/route-alert status surface |
| S6 | Shared | Completion | Destination-stage geofence ride completion | Closed: `update_location/3` auto-completes in-transit bookings within 200 m of the destination stage; manual **Complete ride** remains a fallback | Closed | — |
| D1 | Pending driver | Driver verification | Real KYC/AI review | Verification docs are collected, but approval uses simulated AI findings | **P0** | Wire Smile ID/real identity provider and webhook |
| D2 | Pending driver | Vehicle setup | Vehicle photo upload + AI extraction | Vehicle form still uses **Car photo URL**; AI extraction endpoint not wired to onboarding | **P1** | Upload/compress photo and auto-fill make/model/colour/plate |
| D4 | Pending driver | Stage lifecycle | Edit/close/cancel/expire a stage | Dashboard only lists stages; no lifecycle controls | **P1** | Add trip status transitions, expiry worker and edit/cancel UI |
| D5 | Pending driver | Post-accept safety | Driver cancel, traveller no-show, accepted timeout | Closed: driver can cancel an accepted match, mark a traveller no-show, or let the 20-minute PIN timeout release it; the traveller is refunded and seats reopen | Closed | — |
| D6 | Pending driver | Fee model | Current driver acceptance fee conflicts with target model | `Billing.charge_driver/3` charges on accept; target says driver pays non-refundable virtual-stage fee instead | **P0** | Remove acceptance fee and its top-up sheet; collect stage fee at publish/activation |
| D7 | Pending driver | PIN safety | PIN-lock/no-show resolution | 5 failed PINs queue a dossier but booking stays `accepted` | **P1** | Admin resolution/refund/re-PIN path |
| D8 | Pending driver | History | Ride/earnings history | Only a completed-ride count; no past rides, fee history or receipts | **P2** | Add driver history backed by completed rides and wallet ledger |
| R1 | Gap | Rider privacy | Pochi/driver phone before PIN | Revealed immediately after `accepted`, before PIN verification | **P0** | Gate contact/Pochi on `pin_verified_at`; keep chat guard |
| R2 | Gap | Rider navigation | Pending request disappears | `active_ride_for` only returns `accepted`/`in_transit`; no pending card | **P0** | Add pending-request card/nav with countdown, retry and cancel |
| R3 | Pending rider | Cancellation | Rider cancel/no-show after payment | No rider cancel control; only driver decline or timeout | **P1** | Add cancel rules, refunds and accepted-booking timeout |
| R4 | Gap | Seat reservation | Pending payment does not hold seats | Availability ignores `pending_payment`; duplicate requests/charges possible | **P1** | Reserve seats or reject duplicate pending requests atomically |
| R5 | Gap | M-Pesa reconciliation | Late callback after payment expiry | Expiry cancels booking but does not fail checkout; late callback can charge a cancelled booking | **P1** | Fail checkout on expiry; refund/reconcile late success |
| R7 | Pending rider | History | Ride history/receipt index | `list_bookings_for_traveler/1` exists but is unused | **P2** | Add “My rides” with receipts and re-rating |
| R8 | Pending rider | Payment UX | Saved M-Pesa payer number | Checkout defaults to account phone; no saved payer preference | **P2** | Persist payer number with an explicit reset |

---

## Counts

| Type | P0 | P1 | P2 | Closed/decision |
| :--- | ---: | ---: | ---: | ---: |
| Shared | 2 | 1 | 1 | 2 |
| Pending driver | 2 | 3 | 1 | 1 |
| Pending rider | 2 | 3 | 2 | — |
| **Total** | **6** | **7** | **4** | **3** |

---

## Suggested order

User-selected roadmap order: **1 → 3 → 2**.

1. **Production providers:** S1/D1 — live Daraja, real OTP and real KYC.
2. **Driver stage-fee activation:** S2/D6 — non-refundable virtual-stage fee, activation gate,
   remove the driver acceptance fee.
3. **Trust/safety/recovery:** R1/R2/D2/D4/D7/R3/R4/R5 — Pochi gate, pending requests,
   vehicle upload, stage lifecycle, cancellation/refunds, seat holds and payment reconciliation.
4. **Completion/tracking/history:** S3/S6/S4/D8/R7 — geofence completion, tracking link,
   history and receipts.
5. **Remaining P2:** S5/R8 — notifications, saved payer number.

**By design, not backlog:** fuel share display and direct Pochi payment; no platform fuel
settlement, acknowledgement or reconciliation.
