# Vroom — Aligned Requirements (source of truth)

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
| Fuel settlement | **Never processed, collected, held, escrowed or reconciled by Vroom.** No platform “fuel paid” ledger/acknowledgement is required. |

**Forbidden regressions:** do not reintroduce a driver acceptance fee, do not move driver fee
collection back to `accept_booking/2`, and do not add platform fuel settlement.

---

## 2. Lifecycle definitions

| State | Rule |
| :--- | :--- |
| **Stage pending** | Driver has published but the non-refundable virtual-stage fee has not been settled. The stage must not be matchable. |
| **Stage active** | Virtual-stage fee settled; the stage is accepted into the matching pool. |
| **Matching successful / ends** | Rider is matched, the rider has paid the matchmaking fee, and the driver accepts the request. |
| **Matching complete** | Driver verifies the 4-digit handshake PIN (`accepted → in_transit`). |
| **Ride complete** | Rider’s device geolocation reaches the destination stage; completion is idempotent. The manual “Complete ride” action is a fallback only. |

---

## 3. Canonical riding flow

```text
Login → Profile → Rider view → Explore/search → Match
→ Pick seats → Pay rider matchmaking fee → Wait for driver
→ Driver accepts (matching successful / ends)
→ Handshake PIN (matching complete) → Lipa na Pochi
→ GPS reaches destination stage (ride complete)
→ Receipt → Rating → Wallet
```

## 4. Canonical driving flow

```text
Login → Profile → Rider/Driver view → Driver setup
→ Vehicle + Lipa na Pochi → Driver verification → Admin approval
→ Publish virtual stage (+ fuel share per seat)
→ Pay non-refundable virtual-stage fee → Accepted into the virtual stage
→ Receive match request → Accept (free for driver)
→ Handshake PIN (matching complete) → In transit
→ GPS reaches destination stage (ride complete)
→ Receipt / rating → Wallet
```

---

## 5. Navigation and UX (approved)

### 5.1 Driver bottom navigation (approved; shipped in the current iteration)

Exactly four tabs, with these singular labels, in this order:

**Request · Stage · Trips · Account**

| Tab | Route | Contents |
| :--- | :--- | :--- |
| **Request** | `/driver/requests` | Pending match-request queue: accept or decline incoming requests. |
| **Stage** | `/driver` | Driver dashboard: offer a virtual stage and manage, activate, edit, close or expire published stages. |
| **Trips** | `/driver/history` | Active-trip resume plus completed trips, receipts and history. |
| **Account** | `/settings` | Account hub: wallet, stage-fee history, vehicle/KYC/Pochi details, preferences and the rider/driver role switch. |

**Active states:**

- `/driver`, `/driver/create` and the stage edit/activation routes highlight **Stage**.
- `/driver/history` highlights **Trips**.
- `/settings` and `/wallet` highlight **Account** when the signed-in view is the driver view.
- `/driver/requests` highlights **Request**.

**Landing logic:** a driver with a pending match request lands on **Request**; otherwise the
driver lands on **Stage** (`/driver`). Readiness gates still run first: incomplete profile or
driver setup routes to `/onboarding?role=driver` and unverified KYC routes to
`/driver/verify`, so a driver who cannot accept a request is never dropped on the Request tab.

**Badges:** **Request** shows the pending-request count; **Trips** shows the active-trip count
(`accepted`/`in_transit`); **Account** shows a setup-needed marker (count 1) while driver setup
or verification is incomplete. Badges render as count pills on the driver bottom nav and are
passed on all driver screens, including `/settings` and `/wallet`. The header notification bell
opens `/notifications`; badges mirror notification state and never replace the bell.

On desktop (`>= 1024px`) the driver rail uses the same names: **Request**, **Stage** and
**Trips**, with the bell, wallet, settings and verify actions in the Account section. There is no
separate Offer shortcut; stage creation is reached from the Stage tab. The rail highlights the
item for the current screen (Stage for the dashboard and the create/edit/activate routes, Trips
for history, Request for the queue, and the Account-group items for wallet/settings/verify).

Implementation status in the current iteration: **shipped** — the four tabs, routes, active
states, request queue, count badges, the Requests-first landing rule and the desktop rail's
page-title→section mapping for every driver screen are implemented. Remaining non-blocking
polish (tracked as D10 in `GAPS_AND_PENDING.md`): the shared `/rides/:id` ride screen does not
yet highlight **Trips** for a driver.

### 5.2 Rider bottom navigation (PROPOSED — not shipped)

Rider navigation is **unchanged in this iteration**; the shipped rider bottom nav is
`Home · Explore · Ride · History · Wallet`.

The open rider proposal is `Stages · Rides · Account`:

| Proposed tab | Replaces | Would contain |
| :--- | :--- | :--- |
| **Stages** | Explore | Corridor search/swipe deck, seat map and route alerts. |
| **Rides** | Ride + History | Current/active ride resume merged with completed rides and receipts. |
| **Account** | Wallet + Settings | Wallet, M-Pesa payer preference, alerts/notifications, settings and role switch. |

The rider proposal also adds the header notification bell as the notifications entry point.

**Status: PROPOSED and pending product approval. It is NOT shipped; do not implement, test or
document the rider navigation as shipped without approval.**

---

## 6. Roadmap priority (locked)

1. **Real production providers:** live Daraja, real OTP, real KYC.
2. **Driver virtual-stage fee + activation:** pending → active stage state; remove the driver
   acceptance fee and its accept top-up sheet.
3. **Trust/safety/recovery:** Pochi gate before PIN, pending-request continuity, cancellation,
   refunds, seat holds, late-callback reconciliation.
4. **Completion/tracking/history:** destination-stage geofence completion, tracking link,
   history and receipts.
5. **Remaining polish:** notifications, saved payer number.

---

## 7. Current implementation deltas (must be closed)

| Problem | Required direction |
| :--- | :--- |
| ~~Acceptance charges `Billing.charge_driver/3`~~ | **Closed** - accepting a match is free and has no top-up sheet. |
| ~~Stages publish `open`/matchable with no fee~~ | **Closed** - stages start `pending_activation`; only paid/active stages match. |
| Ride completes only via driver **Complete ride** button | Closed: destination geofence (200 m) auto-completes the ride; manual **Complete ride** remains a fallback. |
| Pochi/phone revealed before PIN | Gate on `pin_verified_at`. |
| Fuel settlement listed as a gap | Remove it from backlog; fuel is display + direct Pochi only. |

Detailed gap IDs and remaining work: `GAPS_AND_PENDING.md`.

---

## 8. Agent change protocol

1. Read this file before changing any flow.
2. Reference it in the COORDINATION status entry / PR / commit message.
3. Update the journey audits and `GAPS_AND_PENDING.md` in the same change when a flow rule
   changes.
4. Update tests for the new behaviour; do not keep tests for the superseded fee/flow model.
5. Never implement the forbidden regressions in section 1.
