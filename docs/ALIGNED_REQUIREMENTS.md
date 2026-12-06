# Vroom â€” Aligned Requirements (source of truth)

**Status:** LOCKED product requirements. All agents must reference this file before editing
journeys, pricing, matching, trips, bookings, completion or fuel/Pochi behaviour.

**Precedence when documents disagree:**

1. `docs/ALIGNED_REQUIREMENTS.md` (this file)
2. `TRAVELER_JOURNEY_AUDIT.md` and `DRIVER_JOURNEY_AUDIT.md`
3. `GAPS_AND_PENDING.md`
4. `docs/ROADMAP.md` and `PROJECT_SPEC-v2.md` for architecture/implementation detail

Code and tests must match this file. If code diverges, record the delta in the journey audits
and `GAPS_AND_PENDING.md`; never silently implement the old model.

---

## 1. Business model

Vroom is a **matchmaking platform** for riders and drivers.

| Fee / money flow | Rule |
| :--- | :--- |
| **Rider matchmaking fee** | Platform-collected per booking/seat. Payable by free credit, wallet or M-Pesa. |
| **Driver virtual-stage fee** | Platform-collected, **non-refundable listing fee per trip**, paid when the driver publishes/activates the stage. |
| **Driver acceptance fee** | **None. Accepting a match is free for the driver.** |
| **Fuel share per seat** | Set by the driver **per stage at publish**. Display-only in the app. Paid directly to the driver through the displayed **Lipa na Pochi** number. |
| Fuel settlement | **Never processed, collected, held, escrowed or reconciled by Vroom.** No platform â€œfuel paidâ€ ledger/acknowledgement is required. |

**Forbidden regressions:** do not reintroduce a driver acceptance fee, do not move driver fee
collection back to `accept_booking/2`, and do not add platform fuel settlement.

---

## 2. Lifecycle definitions

| State | Rule |
| :--- | :--- |
| **Stage pending** | Driver has published but the non-refundable virtual-stage fee has not been settled. The stage must not be matchable. |
| **Stage active** | Virtual-stage fee settled; the stage is accepted into the matching pool. |
| **Matching successful / ends** | Rider is matched, the rider has paid the matchmaking fee, and the driver accepts the request. |
| **Matching complete** | Driver verifies the 4-digit handshake PIN (`accepted â†’ in_transit`). |
| **Ride complete** | Riderâ€™s device geolocation reaches the destination stage; completion is idempotent. The manual â€œComplete rideâ€ action is a fallback only. |

---

## 3. Canonical riding flow

```text
Login â†’ Profile â†’ Rider view â†’ Explore/search â†’ Match
â†’ Pick seats â†’ Pay rider matchmaking fee â†’ Wait for driver
â†’ Driver accepts (matching successful / ends)
â†’ Handshake PIN (matching complete) â†’ Lipa na Pochi
â†’ GPS reaches destination stage (ride complete)
â†’ Receipt â†’ Rating â†’ Wallet
```

## 4. Canonical driving flow

```text
Login â†’ Profile â†’ Rider/Driver view â†’ Driver setup
â†’ Vehicle + Lipa na Pochi â†’ Driver verification â†’ Admin approval
â†’ Publish virtual stage (+ fuel share per seat)
â†’ Pay non-refundable virtual-stage fee â†’ Accepted into the virtual stage
â†’ Receive match request â†’ Accept (free for driver)
â†’ Handshake PIN (matching complete) â†’ In transit
â†’ GPS reaches destination stage (ride complete)
â†’ Receipt / rating â†’ Wallet
```

---

## 5. Roadmap priority (locked)

1. **Real production providers:** live Daraja, real OTP, real KYC.
2. **Driver virtual-stage fee + activation:** pending â†’ active stage state; remove the driver
   acceptance fee and its accept top-up sheet.
3. **Trust/safety/recovery:** Pochi gate before PIN, pending-request continuity, cancellation,
   refunds, seat holds, late-callback reconciliation.
4. **Completion/tracking/history:** destination-stage geofence completion, tracking link,
   history and receipts.
5. **Remaining polish:** notifications, saved payer number.

---

## 6. Current implementation deltas (must be closed)

| Problem | Required direction |
| :--- | :--- |
| ~~Acceptance charges `Billing.charge_driver/3`~~ | **Closed** - accepting a match is free and has no top-up sheet. |
| ~~Stages publish `open`/matchable with no fee~~ | **Closed** - stages start `pending_activation`; only paid/active stages match. |
| Ride completes only via driver **Complete ride** button | Closed: destination geofence (200 m) auto-completes the ride; manual **Complete ride** remains a fallback. |
| Pochi/phone revealed before PIN | Gate on `pin_verified_at`. |
| Fuel settlement listed as a gap | Remove it from backlog; fuel is display + direct Pochi only. |

Detailed gap IDs and remaining work: `GAPS_AND_PENDING.md`.

---

## 7. Agent change protocol

1. Read this file before changing any flow.
2. Reference it in the COORDINATION status entry / PR / commit message.
3. Update the journey audits and `GAPS_AND_PENDING.md` in the same change when a flow rule
   changes.
4. Update tests for the new behaviour; do not keep tests for the superseded fee/flow model.
5. Never implement the forbidden regressions in section 1.
