// Subscribes the browser to Web Push (VAPID) and stores the subscription on
// the user record so Oban can deliver match alerts even when the tab is closed.
const PushSubscribe = {
  async mounted() {
    this.onClick = async () => {
      const publicKey = this.el.dataset.vapidPublicKey;
      if (!publicKey) {
        this.pushEvent("push_unavailable", {});
        return;
      }
      try {
        const permission = await Notification.requestPermission();
        if (permission !== "granted") {
          this.pushEvent("push_denied", {});
          return;
        }
        const registration = await navigator.serviceWorker.ready;
        const subscription = await registration.pushManager.subscribe({
          userVisibleOnly: true,
          applicationServerKey: urlBase64ToUint8Array(publicKey),
        });
        const payload = subscription.toJSON();
        this.pushEvent("push_subscribed", {
          endpoint: payload.endpoint,
          keys: payload.keys || {},
        });
      } catch (error) {
        this.pushEvent("push_failed", { reason: String(error) });
      }
    };
    this.el.addEventListener("click", this.onClick);
  },

  destroyed() {
    this.el.removeEventListener("click", this.onClick);
  },
};

function urlBase64ToUint8Array(base64String) {
  const padding = "=".repeat((4 - (base64String.length % 4)) % 4);
  const base64 = (base64String + padding).replace(/-/g, "+").replace(/_/g, "/");
  const rawData = window.atob(base64);
  const outputArray = new Uint8Array(rawData.length);
  for (let i = 0; i < rawData.length; ++i) outputArray[i] = rawData.charCodeAt(i);
  return outputArray;
}

export default PushSubscribe;
