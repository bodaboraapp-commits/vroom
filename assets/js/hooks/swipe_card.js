// Tinder-style swipe deck hook.
//
// The top card follows the finger with translation + rotation, reveals MATCH /
// PASS stamps as it leans, springs back below the threshold, and flings off the
// deck (with a light haptic tick) when swiped far or fast enough. Arrow keys
// work when the card is focused, and the Pass/Match buttons dispatch
// `vs:nudge` so they animate the card too.
const SWIPE_THRESHOLD = 92;
const VELOCITY_THRESHOLD = 0.55; // px per ms
const MAX_ROTATION = 16;

const clamp = (value, min, max) => Math.min(Math.max(value, min), max);

const SwipeCard = {
  mounted() {
    this.card = this.el;
    this.matchBadge = this.el.querySelector('[data-swipe-badge="right"]');
    this.passBadge = this.el.querySelector('[data-swipe-badge="left"]');
    this.startX = null;
    this.startY = null;
    this.startTime = 0;
    this.dragging = false;
    this.lastDx = 0;

    this.onPointerDown = (event) => {
      if (event.button && event.button !== 0) return;
      if (this.card.dataset.flying === "true") return;
      if (event.target.closest("button, a, input, select, textarea, [data-no-drag]")) return;

      this.startX = event.clientX;
      this.startY = event.clientY;
      this.startTime = performance.now();
      this.lastDx = 0;
      this.dragging = true;
      this.card.setPointerCapture?.(event.pointerId);
      this.card.style.transition = "none";
      this.card.classList.add("cursor-grabbing");
    };

    this.onPointerMove = (event) => {
      if (!this.dragging) return;

      const dx = event.clientX - this.startX;
      const dy = event.clientY - this.startY;
      if (Math.abs(dx) < 4 && Math.abs(dy) < 4) return;

      this.lastDx = dx;
      const rotation = clamp(dx / 18, -MAX_ROTATION, MAX_ROTATION);
      const scale = 1 - Math.min(Math.abs(dx) / 1400, 0.04);

      // Follow the finger strictly left/right — no upward drift.
      this.card.style.transform = `translate3d(${dx}px, 0, 0) rotate(${rotation}deg) scale(${scale})`;
      this.card.dataset.leaning = dx > 0 ? "right" : "left";

      const strength = Math.min(Math.abs(dx) / 90, 1);
      this.showBadges(dx > 0 ? "right" : "left", strength);
    };

    this.onPointerUp = (event) => {
      if (!this.dragging) return;
      this.dragging = false;
      this.card.classList.remove("cursor-grabbing");

      const elapsed = Math.max(performance.now() - this.startTime, 1);
      const dx = event.clientX != null ? event.clientX - this.startX : this.lastDx;
      const velocity = Math.abs(dx) / elapsed;

      if (Math.abs(dx) >= SWIPE_THRESHOLD || velocity >= VELOCITY_THRESHOLD) {
        this.fling(dx >= 0 ? "right" : "left");
      } else {
        this.springBack();
      }

      this.startX = null;
      this.startY = null;
    };

    this.onKeyDown = (event) => {
      if (event.key === "ArrowRight" || event.key === "Enter") {
        event.preventDefault();
        this.fling("right");
      } else if (event.key === "ArrowLeft") {
        event.preventDefault();
        this.fling("left");
      }
    };

    // Pass/Match buttons outside the card can nudge the same animation.
    this.onNudge = (event) => {
      const direction = event.detail?.direction;
      if (direction === "left" || direction === "right") this.fling(direction);
    };

    this.card.addEventListener("pointerdown", this.onPointerDown);
    this.card.addEventListener("pointermove", this.onPointerMove);
    this.card.addEventListener("pointerup", this.onPointerUp);
    this.card.addEventListener("pointercancel", this.onPointerUp);
    this.card.addEventListener("keydown", this.onKeyDown);
    this.card.addEventListener("vs:nudge", this.onNudge);
  },

  showBadges(direction, strength) {
    if (this.matchBadge) {
      this.matchBadge.style.opacity = direction === "right" ? String(strength) : "0";
      this.matchBadge.style.transform = `rotate(14deg) scale(${0.85 + strength * 0.15})`;
    }
    if (this.passBadge) {
      this.passBadge.style.opacity = direction === "left" ? String(strength) : "0";
      this.passBadge.style.transform = `rotate(-14deg) scale(${0.85 + strength * 0.15})`;
    }
  },

  hideBadges() {
    if (this.matchBadge) this.matchBadge.style.opacity = "0";
    if (this.passBadge) this.passBadge.style.opacity = "0";
  },

  springBack() {
    this.card.style.transition = "transform 380ms cubic-bezier(0.2, 0.9, 0.25, 1.1), opacity 200ms ease";
    this.card.style.transform = "";
    this.card.style.opacity = "1";
    this.hideBadges();
    delete this.card.dataset.leaning;
  },

  fling(direction) {
    if (this.card.dataset.flying === "true") return;
    this.card.dataset.flying = "true";

    if (navigator.vibrate) navigator.vibrate(12);

    const sign = direction === "right" ? 1 : -1;

    // Throw the card fully off the page stack and out of the device window.
    this.showBadges(direction, 1);
    this.card.style.transition =
      "transform 340ms cubic-bezier(0.18, 0.72, 0.28, 1), opacity 300ms ease";
    this.card.style.transform = `translate3d(${sign * 145}%, 26%, 0) rotate(${sign * 24}deg) scale(0.95)`;
    this.card.style.opacity = "0";

    // Let the throw read before the server promotes the next page or opens the
    // seat picker.
    window.setTimeout(() => {
      this.pushEvent(direction === "right" ? "match" : "pass", {});
    }, 230);

    // Failsafe: if the live update never removes this node, bring it back.
    window.setTimeout(() => {
      if (document.body.contains(this.card) && this.card.dataset.flying === "true") {
        this.springBack();
        delete this.card.dataset.flying;
      }
    }, 1600);
  },

  destroyed() {
    this.card.removeEventListener("pointerdown", this.onPointerDown);
    this.card.removeEventListener("pointermove", this.onPointerMove);
    this.card.removeEventListener("pointerup", this.onPointerUp);
    this.card.removeEventListener("pointercancel", this.onPointerUp);
    this.card.removeEventListener("keydown", this.onKeyDown);
    this.card.removeEventListener("vs:nudge", this.onNudge);
  },
};

export default SwipeCard;
