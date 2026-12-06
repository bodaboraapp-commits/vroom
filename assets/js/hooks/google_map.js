// Live ride/tracking map rendered with the Google Maps JavaScript API.
//
// The API key is the one saved in the admin Integrations portal
// (`integration_settings.provider = "google_maps"`). The server exposes it as
// <meta name="google-maps-key"> and also passes it on the map element; when no
// key is configured the server falls back to its own SVG route drawing.
//
// The LiveView pushes `map:update` with `%{current: [lat, lng]}` whenever new
// trip coordinates arrive, so the vehicle marker follows the ride without a
// reload.

let mapsLoader = null;

function loadGoogleMaps(key) {
  if (window.google?.maps) return Promise.resolve();

  if (!key) return Promise.reject(new Error("google-maps-key-missing"));

  mapsLoader ??= new Promise((resolve, reject) => {
    const script = document.createElement("script");
    script.src = `https://maps.googleapis.com/maps/api/js?key=${encodeURIComponent(
      key,
    )}&loading=async&v=weekly`;
    script.async = true;
    script.defer = true;
    script.onload = () => resolve();
    script.onerror = () => reject(new Error("google-maps-unavailable"));
    document.head.appendChild(script);
  });

  return mapsLoader;
}

function parseJSON(value, fallback) {
  if (!value) return fallback;

  try {
    return JSON.parse(value);
  } catch (_error) {
    return fallback;
  }
}

const GoogleMap = {
  async mounted() {
    const key =
      this.el.dataset.key ||
      document.querySelector("meta[name='google-maps-key']")?.content;

    this.el.dataset.googleMapState = "loading";

    const route = parseJSON(this.el.dataset.route, []);
    const origin = parseJSON(this.el.dataset.origin, null);
    const destination = parseJSON(this.el.dataset.destination, null);
    const current = parseJSON(this.el.dataset.current, null);

    try {
      await loadGoogleMaps(key);

      if (!window.google?.maps) throw new Error("google-maps-unavailable");

      this.map = new window.google.maps.Map(this.el, {
        center: this.toLatLng(current || origin) || {
          lat: -1.286389,
          lng: 36.817223,
        },
        zoom: Number(this.el.dataset.zoom || 13),
        disableDefaultUI: true,
        zoomControl: true,
        clickableIcons: false,
        gestureHandling: "greedy",
      });

      const path = route
        .map(([lat, lng]) => this.toLatLng([lat, lng]))
        .filter(Boolean);

      if (path.length > 1) {
        this.routeHalo = new window.google.maps.Polyline({
          map: this.map,
          path,
          strokeColor: "#0284C7",
          strokeOpacity: 0.3,
          strokeWeight: 9,
        });

        this.routeLine = new window.google.maps.Polyline({
          map: this.map,
          path,
          strokeColor: "#3E4C5E",
          strokeOpacity: 1,
          strokeWeight: 4,
        });

        const bounds = new window.google.maps.LatLngBounds();
        path.forEach((point) => bounds.extend(point));
        this.map.fitBounds(bounds, { top: 30, right: 30, bottom: 30, left: 30 });
      }

      if (origin) this.originMarker = this.marker(origin, "#059669");
      if (destination) this.destinationMarker = this.marker(destination, "#E11D48");
      if (current) this.vehicleMarker = this.marker(current, "#0284C7", true);

      this.el.dataset.googleMapState = "ready";
    } catch (error) {
      // No key / blocked network: reveal the server-rendered SVG fallback that
      // sits inside this element.
      this.el.dataset.googleMapState = "failed";
      this.el.classList.add("bg-[#E8EEF5]");
      const fallback = this.el.querySelector("[data-google-map-fallback]");
      if (fallback) fallback.classList.remove("hidden");
    }
  },

  handleEvent(event, payload) {
    if (event !== "map:update" || !this.map) return;

    const point = this.toLatLng(payload?.current);
    if (!point) return;

    if (!this.vehicleMarker) {
      this.vehicleMarker = this.marker(payload.current, "#0284C7", true);
    } else {
      this.vehicleMarker.setPosition(point);
    }
  },

  marker(position, color, pulse = false) {
    return new window.google.maps.Marker({
      map: this.map,
      position: this.toLatLng(position),
      icon: {
        path: window.google.maps.SymbolPath.CIRCLE,
        scale: pulse ? 7 : 6,
        fillColor: color,
        fillOpacity: 1,
        strokeColor: "#ffffff",
        strokeWeight: 2.5,
      },
    });
  },

  toLatLng(position) {
    if (!Array.isArray(position) || position.length < 2) return null;
    const [lat, lng] = position;
    if (typeof lat !== "number" || typeof lng !== "number") return null;
    return { lat, lng };
  },
};

export default GoogleMap;
