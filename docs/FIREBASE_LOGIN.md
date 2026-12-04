# Firebase rider login

Vroom uses **Firebase Authentication phone sign-in** for the production rider
login. Development and demo environments keep the existing console OTP so local
testing never needs external credentials.

## Firebase console setup

1. Open the Firebase project (`komiuta`) → Authentication → Sign-in method.
2. Enable **Phone**.
3. Add every production hostname (and `localhost` for local verification) under
   Authentication → Settings → Authorized domains.
4. If the project requires reCAPTCHA for phone auth, configure it in Firebase
   Authentication settings. The admin UI also accepts an optional reCAPTCHA site
   key for projects that need an explicit one.

## Admin configuration

Sign in at `/admin/login`, open **Integration**, then the **Firebase rider login**
card. Enter:

| Field | Example |
| :--- | :--- |
| Project ID | `komiuta` |
| Web API key | `AIza...` |
| Auth domain | `komiuta.firebaseapp.com` |
| App ID | `1:99186909972:web:...` |
| Messaging sender ID | `99186909972` |
| Storage bucket | `komiuta.firebasestorage.app` |
| Measurement ID | `G-...` |
| reCAPTCHA site key | optional |

Enable **Firebase login** and save. These are public Web SDK values (not secrets).
The keys are served to the browser only on the login page when Firebase login is
active.

### Service account secret

The optional service-account JSON is encrypted with the application
`secret_key_base` before being stored. For production, prefer an environment
secret instead:

```powershell
$env:FIREBASE_SERVICE_ACCOUNT_JSON = Get-Content .\firebase-service-account.json -Raw
```

The Phoenix server verifies Firebase ID tokens against Google's rotating public
keys, applying the same checks as the Firebase Admin SDK (RS256 signature,
issuer, audience, expiry, subject and phone provider). The service-account
credential is reserved for privileged Firebase admin operations.

## Login flow

1. A rider opens `/login`; in production the page renders the Firebase phone flow.
2. The browser sends the SMS via Firebase and verifies the code.
3. Firebase returns an ID token.
4. Phoenix verifies the token, extracts the verified E.164 phone number, finds or
   creates the rider, and hands off to the signed session controller.
5. The rider lands straight in the rider view (`/explore`), or onboarding if their
   profile is incomplete.

## Testing without production

For local UI/QA testing, force the Firebase form on a non-production server:

```powershell
$env:VROOM_FIREBASE_LOGIN = "1"
$env:PORT = "4001"
mix phx.server
```

You still need a Firebase test phone number or a real number with Phone auth
enabled. Without the override, development keeps the console OTP.

## Rollback

In `/admin/integrations`, uncheck **Enable Firebase login**. Production then falls
back to the configured SMS OTP path until re-enabled.
