// Lightweight Render keep-awake pinger.
//
// No dependencies: uses Node's built-in fetch. Pings /health with HEAD so the
// response body is empty and the request stays tiny. Override the URL or
// interval with environment variables, or pass an interval in milliseconds:
//
//   node scripts/keep-render-awake.js
//   node scripts/keep-render-awake.js 600000
//   RENDER_URL=https://vroom-app-5ozw.onrender.com/health node scripts/keep-render-awake.js
//
// Stop it with Ctrl+C. Add --once to send a single probe.

const DEFAULT_URL = "https://vroom-app-5ozw.onrender.com/health";
const DEFAULT_INTERVAL_MS = 15_000;
const once = process.argv.includes("--once");
const intervalArg = process.argv.find((arg) => /^\d+$/.test(arg));
const intervalMs = Number(intervalArg || process.env.WAKE_INTERVAL_MS || DEFAULT_INTERVAL_MS);
const url = process.env.RENDER_URL || DEFAULT_URL;
const verbose = process.env.VERBOSE === "1";

let inFlight = false;

async function ping() {
  if (inFlight) return;
  inFlight = true;

  try {
    const response = await fetch(url, {
      method: "HEAD",
      cache: "no-store",
      headers: { "user-agent": "vroom-keepalive/1.0" },
      signal: AbortSignal.timeout(10_000),
    });

    if (verbose) console.log(new Date().toISOString(), response.status, url);
  } catch (error) {
    if (verbose) console.log(new Date().toISOString(), "error", error.message);
  } finally {
    inFlight = false;
  }
}

if (once) {
  ping().then(() => process.exit(0));
} else {
  console.log(`Keeping ${url} awake every ${intervalMs}ms. Press Ctrl+C to stop.`);
  ping();
  const timer = setInterval(ping, intervalMs);
  process.on("SIGINT", () => {
    clearInterval(timer);
    process.exit(0);
  });
}
