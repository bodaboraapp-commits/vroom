# Vroom tester guide — traveller journey

Run the local QA instance in demo mode so no SMS, M-Pesa, KYC or map
credentials are required:

```powershell
$env:MIX_ENV="dev"          # or the prebuilt production instance
$env:VROOM_DEMO_MODE="1"
$env:PORT="9111"
mix phx.server
```

Open <http://localhost:9111/>. Demo mode keeps the SMS console, the simulated
M-Pesa/STK, simulated KYC and offline routing, and reveals the
**Developer demo access** card on the landing page.

## Demo accounts

| Role | Phone | Notes |
| :--- | :--- | :--- |
| Admin | `+254700000001` | opens `/admin` |
| Driver — Brian Mwangi | `+254711000111` | Ruiru + Karen trips |
| Driver — Achieng Otieno | `+254711000222` | women-only ride |
| Traveller — Wanjiku Kamau | `+254722000222` | has one accepted ride seeded |
| Traveller — Peter Kariuki | `+254733000333` | clean traveller for a fresh booking |

The OTP is shown on the login screen in demo mode (and printed in the server
log). Codes expire after 5 minutes.

## Scripted traveller journey

1. **Sign in** — open `/login`, enter a traveller phone number, tap **Send me a
   code**, copy the 6-digit dev code shown on screen, enter it.
2. **Pick the rider view** — on `/choose-role` choose **Rider**. You land on
   `/explore` with the swipe deck.
3. **Search & filters** — try date tabs, passenger count, women-only, vibe chips
   and the **Ask AI** field (e.g. “women-only ride from Ruiru to CBD tomorrow
   7:30”). The AI hint under the field confirms the parsed filters.
4. **Match & seat** — swipe/tap **Match**, choose an open seat (or **Any seat**),
   then **Confirm seat**. With enough wallet credit/promo credits the matchmaking fee
   is charged instantly and you are taken to `/rides/:id`.
5. **Empty wallet path** — use Peter and start with a cleaned wallet, or pick a
   second seat: the **Top up to join this stage** sheet appears. Tap
   **Send M-Pesa STK push** → **Simulate M-Pesa confirmation** → **Confirm seat**
   again.
6. **Driver accepts** — in an incognito window sign in as any driver (e.g.
   Brian `+254711000111`) and choose **Driver**. A driver with a pending request
   lands on the **Request** tab (`/driver/requests`); otherwise open it from the
   bottom nav. The pending request shows a 15-minute response countdown; an
   unanswered request expires and refunds the traveller. Tap **Accept** (free for
   the driver, and matching is successful at this point): the driver lands on
   `/rides/:id` to verify the handshake PIN.
7. **Handshake** — the traveller sees the 4-digit **Handshake PIN**, the driver
   opens the same ride from their dashboard or the Trips tab and enters the PIN
   on the keypad. PIN verification unlocks the driver’s **Lipa na Pochi** number
   for the traveller. Try the in-ride chat; phone/Pochi numbers are masked until
   the PIN is verified.
8. **Complete & rate** — the ride completes automatically when the rider’s shared
   GPS reaches the destination stage (200 m geofence, idempotent). If GPS is
   denied or in a dead zone, the driver’s **Complete ride** button is the manual
   fallback. The traveller then gets the green receipt and eco-impact card, rates
   the ride, and can check the stage-fee debit on `/wallet`.
9. **Fallbacks** — on an empty corridor use **Notify me** to create a route
   alert; test notifications/push prompts from the browser separately.

### Known seeded state

The dev database seeds at least three open stages on every corridor for today, tomorrow and the day after (including Ruiru -> Afya Centre CBD), plus one accepted ride for Wanjiku. Use
Peter for a clean “deck → book” run, or cancel the seeded ride first if you want
to book as Wanjiku.

## Driver navigation smoke test

Sign in as a driver (e.g. Brian `+254711000111`) and choose **Driver**.

1. **Four tabs** — the bottom nav has exactly `Request`, `Stage`, `Trips`,
   `Account` (singular labels, in that order) and no rider tabs. Request, Trips
   and Account carry small count badges (pending requests, active trips,
   setup needed).
2. **Request** — `/driver/requests` is the match-request queue: incoming pending
   requests (oldest first) with traveller, seat count and corridor, a live
   seconds-left countdown from the 15-minute response window, and
   **Accept**/**Decline**. Accepting is free, moves the booking to `accepted`,
   generates the handshake PIN and opens `/rides/:id`; declining refunds the
   traveller and drops the request. The page also lists **Active trips**
   (`meetup pending` for accepted, `on the road` for in transit) linking to the
   ride, reloads live over PubSub when a request is created, accepted, declined
   or cancelled, and with an empty queue shows the empty state plus
   **Offer a stage** → `/driver/create`.
3. **Stage** — `/driver` (dashboard) and `/driver/create` highlight Stage on the
   bottom nav; stage edit and activation (`/driver/trips/:id/edit`,
   `/driver/trips/:id/activate`) stay in the Stage section. Stages can be
   offered, activated, edited and closed/cancelled/expired; the dashboard also
   surfaces current match requests and active rides.
4. **Trips** — `/driver/history` highlights Trips and lists active trips for
   resume (accepted = meetup pending, in transit = on the road) plus completed
   rides, receipts, CO₂, stage-fee spend and the direct fuel-share reference.
5. **Account** — `/settings` and `/wallet` highlight Account for a driver;
   `/settings` hosts wallet, stage-fee history, vehicle/KYC/Pochi, preferences
   and the rider/driver role switch.
6. **Desktop rail** (`>= 1024px`) — Drive shows **Request**, **Stage** and
   **Trips** (the separate Offer shortcut was removed; create a stage from the
   Stage tab); the Account group holds Notifications, Wallet, Settings and
   Verify identity. `/driver/requests` highlights Request, `/driver` plus the
   stage create/edit/activate routes highlight Stage, `/driver/history`
   highlights Trips, and `/wallet` + `/settings` highlight their Account-group
   items. The shared `/rides/:id` ride screen does not highlight Trips yet
   (`GAPS_AND_PENDING.md` D10).
7. **Bell** — the header bell opens the `/notifications` inbox.
8. **Landing & badges (shipped)** — a driver with a pending request lands on
   Request (`/driver/requests`); otherwise on Stage (`/driver`). Readiness gates
   (`/onboarding?role=driver`, `/driver/verify`) still run first. Request, Trips
   and Account carry count badges on every driver screen, including `/settings`
   and `/wallet`. Remaining non-blocking polish: the shared `/rides/:id` ride
   screen does not highlight Trips yet (D10).

Rider navigation is unchanged in this iteration: `Home · Explore · Ride ·
History · Wallet`. The `Stages · Rides · Account` rider nav is **proposed only,
not shipped** — do not test it as an acceptance requirement.

## Automated check

```powershell
mix test test/virtual_stage_web/live/traveller_journey_test.exs
mix test test/virtual_stage_web/live/driver_requests_test.exs
mix test test/virtual_stage_web/live/driver_live_test.exs test/virtual_stage_web/live/driver_history_test.exs
mix precommit
```

`traveller_journey_test.exs` covers OTP → role choice → explore → seat →
payment → top-up simulator → driver accept → PIN → chat → completion → rating
→ wallet, plus the notify-me fallback.

`driver_requests_test.exs` pins the approved navigation contract: the exact
four driver tabs and routes, the mobile active states (`/driver/requests` →
Request, `/driver` + `/driver/create` → Stage, `/driver/history` → Trips,
`/wallet` + `/settings` → Account), accept redirecting to `/rides/:id`, decline
refunding the traveller, the empty-queue **Offer a stage** link, and the
unchanged rider bottom nav. `driver_live_test.exs` and
`driver_history_test.exs` cover the Stage dashboard and Trips history.
