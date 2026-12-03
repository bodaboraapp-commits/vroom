// Streams the driver's GPS position to the LiveView while a ride is active.
// The browser throttles high-accuracy updates to keep cellular data low.
const GeoShare = {
  mounted() {
    if (!("geolocation" in navigator)) return;
    this.intervalMs = Number(this.el.dataset.intervalMs || 10000);
    this.lastPush = 0;

    this.onPosition = (position) => {
      const now = Date.now();
      if (now - this.lastPush < this.intervalMs - 500) return;
      this.lastPush = now;
      this.pushEvent("location", {
        lat: position.coords.latitude,
        lng: position.coords.longitude,
        accuracy: position.coords.accuracy,
      });
    };

    this.onError = () => {
      this.el.dataset.geoState = "denied";
    };

    this.timer = setInterval(() => {
      navigator.geolocation.getCurrentPosition(this.onPosition, this.onError, {
        enableHighAccuracy: true,
        maximumAge: 5000,
        timeout: 8000,
      });
    }, this.intervalMs);

    navigator.geolocation.getCurrentPosition(this.onPosition, this.onError, {
      enableHighAccuracy: true,
      maximumAge: 0,
      timeout: 8000,
    });
  },

  destroyed() {
    clearInterval(this.timer);
  },
};

export default GeoShare;
