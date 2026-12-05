// Google Places + Directions powered stage picker. When no API key is
// configured the input keeps its datalist fallback (offline corridor stages).
const PlacesPicker = {
  async mounted() {
    this.input = this.el.querySelector("input[name='pickup_query'], input");
    this.latField = this.el.querySelector("input[name$='[lat]']");
    this.lngField = this.el.querySelector("input[name$='[lng]']");
    this.nameField = this.el.querySelector("input[name$='[name]']");
    const apiKey =
      this.el.dataset.googleMapsKey ||
      document.querySelector("meta[name='google-maps-key']")?.content;
    if (!apiKey || apiKey === "") return;

    try {
      await loadGoogleMaps(apiKey);
    } catch (_error) {
      return;
    }

    if (!window.google?.maps?.places || !this.input) return;

    const autocomplete = new window.google.maps.places.Autocomplete(this.input, {
      componentRestrictions: { country: "ke" },
      fields: ["formatted_address", "geometry", "name"],
      types: ["geocode", "establishment"],
    });

    autocomplete.addListener("place_changed", () => {
      const place = autocomplete.getPlace();
      const location = place.geometry?.location;
      if (!location) return;
      if (this.latField) this.latField.value = location.lat();
      if (this.lngField) this.lngField.value = location.lng();
      if (this.nameField && !this.nameField.value) {
        this.nameField.value = place.formatted_address || place.name || this.input.value;
      }
      this.el.dispatchEvent(new CustomEvent("vs:place-selected", { bubbles: true }));
    });
  },
};

const loadedKeys = new Set();
function loadGoogleMaps(key) {
  if (window.google?.maps?.places) return Promise.resolve();
  if (loadedKeys.has(key)) return Promise.resolve();
  loadedKeys.add(key);
  return new Promise((resolve, reject) => {
    const script = document.createElement("script");
    script.src = `https://maps.googleapis.com/maps/api/js?key=${encodeURIComponent(key)}&libraries=places&loading=async`;
    script.async = true;
    script.defer = true;
    script.onload = () => resolve();
    script.onerror = () => reject(new Error("google maps unavailable"));
    document.head.appendChild(script);
  });
}

export default PlacesPicker;
