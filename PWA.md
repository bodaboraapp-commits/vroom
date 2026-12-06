# Vroom PWA: one full-feature web app, optimized for real commuter conditions

This document is the reference for PWA behavior. It is intentionally normative:
any change to the manifest, service worker, application shell, network handling
or device adaptations must update this file in the same pull request.

## 1. Product rule

The PWA is **not** a cut-down mobile-only product. It wraps the same Phoenix /
LiveView web app and exposes the **full feature set**: sign-in, role choice,
explore, seat selection, stage-fee payment, booking, handshake PIN, Pochi reveal,
chat, live GPS, driver verification, wallet, settings, admin and support surfaces.

What changes on a constrained connection or a low-spec phone is only the amount
of **decorative and network cost**, never access to a feature. There is one code
path for all clients; the environment adapter merely adds presentation hints.

## 2. What is lightweight

| Item | Policy |
| :--- | :--- |
| HTML shell | Server-rendered and streamed; no client framework shell bundle |
| `app.js` | Single ESM entry; Firebase and Google Maps loaded only on first use |
| CSS | One Tailwind v4 bundle; icons are inline SVG components |
| Fonts | Self-hosted Lufga; only the regular weight is preloaded, other weights load on demand with `font-display: swap` |
| PWA install assets | 192/512/maskable icons, Apple touch icon and favicon; no screenshot payload in the precache |
| Service-worker precache | Small public shell only: `/offline.html`, manifest and icons; authenticated pages are never precached |
| Auth/media payloads | Never precached; KYC and driver photos are excluded from CacheStorage |

## 3. Network adaptation

`assets/js/pwa_environment.js` runs before the app is used and writes these
attributes on `<html>`:

| Attribute | Values | Meaning |
| :--- | :--- | :--- |
| `data-network` | `fast`, `slow` | `saveData` or `effectiveType` of `slow-2g`/`2g`/`3g` |
| `data-save-data` | `true`, `false` | Explicit Save-Data preference |
| `data-device` | `standard`, `low-end` | `deviceMemory <= 2GB` or `hardwareConcurrency <= 4` |
| `data-motion` | `full`, `reduced` | Respects `prefers-reduced-motion` |

The adapter also:

* shows a non-blocking connection banner when offline and a short data-saver
  notice on slow connections;
* marks below-the-fold images `loading="lazy"` and `decoding="async"`;
* exposes `window.vroomPwa` for diagnostics and future hooks;
* dispatches `vroom:environment` when connectivity/device hints change.

CSS uses these attributes to remove paint cost only:

* low-end: no ping/spin/pulse animations, no backdrop blur, smaller shadows;
* slow/save-data: `[data-pwa-heavy]` decorative blocks are hidden, blur removed;
* reduced motion: animation and transition durations collapse globally.

**Do not** hide a form, route, button, payment method, map or permission prompt
behind these attributes. Mark decorative-only media with `data-pwa-heavy` when
it is safe to omit.

## 4. Service worker policy

Current cache version: `virtual-stage-v8` in `priv/static/sw.js`.

* **Precache:** public shell only. It must stay under roughly 150 KB of icons
  and HTML. Do not precache app data, booking HTML, driver photos or KYC files,
  and do not precache `/` because it can be personalized.
* **Navigation:** network first. Only public paths (`/login`, `/terms`,
  `/privacy`, `/preview`) may be cached; `/` and authenticated rides, wallet,
  settings and admin pages are never written to CacheStorage. Failed
  navigation resolves to `/offline.html`.
* **Static:** digested assets are cache-first (immutable). Unversioned
  `app.js`/`app.css` prefer the network so deployments are picked up promptly,
  with the cached copy as offline fallback. Fonts and images are cache-first
  with a background refresh and a 1.2 MB per-response cap.
* **Never intercepted/cached:** `/live`, `/phoenix`, `/auth`, `/admin`,
  `/verifications`, `/driver-photo`, `/api`, non-GET requests, range requests
  and any response with `Set-Cookie` or `Cache-Control: no-store`.
* **Updates:** new worker installs with `skipWaiting()` and claims clients; old
  caches are removed on activation. Bump `CACHE_VERSION` whenever the strategy
  or precache list changes.

PII and session data must never be placed in CacheStorage or `localStorage`.
Offline pages must never render cached booking, PIN, Pochi or GPS data.

## 5. Install and launch

`priv/static/manifest.json` defines:

* `id: "/"`, `scope: "/"`, `start_url: "/"`;
* `display: "standalone"` with `standalone`, `minimal-ui`, `browser` overrides;
* `launch_handler.client_mode: "navigate-existing"` so shortcuts reuse the open
  app instead of creating duplicate windows;
* `handle_links: "preferred"` for in-scope links;
* portrait orientation, light background and the Vroom blue theme;
* app shortcuts for find, drive and wallet.

Installability requires HTTPS in production; `localhost` is allowed for testing.

## 6. Low-bandwidth and low-spec acceptance

Test with Chrome DevTools or a real budget Android phone:

| Scenario | Expected |
| :--- | :--- |
| Offline navigation | Branded `/offline.html`; no stale PII; Retry returns to app |
| Slow 3G / Save-Data | Data-saver banner; no decorative animations; booking/PIN/chat still work |
| 2 GB RAM / 4 cores | No ping/spin/pulse or heavy blur; all screens and forms still usable |
| Reduced motion | Animations/transitions effectively off; layout intact |
| Online again | Banner clears and LiveView reconnects without losing form state |
| Install | Standalone launch at `/`; shortcuts open the correct route |
| Update | New `CACHE_VERSION` activates and clears the previous cache |

Manual QA must include one budget Android browser, one installed Android PWA,
one iOS Safari tab and installed A2HS, and desktop Chrome with 3G + CPU
throttling. Lighthouse PWA/performance checks are advisory, not a substitute
for the functional checks above.

## 7. Change checklist

Before merging any PWA-related change:

- [ ] The PWA still exposes every route and action in the web app.
- [ ] No PII, auth tokens, booking payloads or GPS entered CacheStorage.
- [ ] New decorative heavy media is marked `data-pwa-heavy`.
- [ ] New assets fit the weight budget or are lazy-loaded.
- [ ] `CACHE_VERSION` bumped when the service worker changes.
- [ ] `mix precommit` passes and `/`, `/offline.html`, `/manifest.json` and
      `/sw.js` return 200.
- [ ] This document and the PWA section of `PROJECT_SPEC-v2.md` are updated.
