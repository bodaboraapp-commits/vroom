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
   Brian `+254711000111`), choose **Driver**, open `/driver` and tap **Accept** on the
   pending request.
7. **Handshake** — the traveller sees the 4-digit **Handshake PIN**, the driver
   opens the same ride from their dashboard and enters the PIN on the keypad.
   PIN verification unlocks the driver’s **Lipa na Pochi** number for the
   traveller. Try the in-ride chat; phone/Pochi numbers are masked until the PIN
   is verified.
8. **Complete & rate** — target: the rider’s GPS reaching the destination stage completes
   the ride automatically. In the current demo, the driver taps **Complete ride**; only the
   driver sees this control, though the backend also authorises the traveller. The traveller
   gets the green receipt and eco-impact card, rates the ride, and can check the
   stage-fee debit on `/wallet`.
9. **Fallbacks** — on an empty corridor use **Notify me** to create a route
   alert; test notifications/push prompts from the browser separately.

### Known seeded state

The dev database seeds at least three open stages on every corridor for today, tomorrow and the day after (including Ruiru -> Afya Centre CBD), plus one accepted ride for Wanjiku. Use
Peter for a clean “deck → book” run, or cancel the seeded ride first if you want
to book as Wanjiku.

## Automated check

```powershell
mix test test/virtual_stage_web/live/traveller_journey_test.exs
mix precommit
```

`traveller_journey_test.exs` covers OTP → role choice → explore → seat →
payment → top-up simulator → driver accept → PIN → chat → completion → rating
→ wallet, plus the notify-me fallback.
