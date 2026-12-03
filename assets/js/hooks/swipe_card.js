// Swipe deck hook. Supports pointer drag gestures plus explicit
// pass/match buttons. Only the top two cards are interactive; the rest of the
// deck is rendered underneath at reduced scale for depth.
const SWIPE_THRESHOLD = 96;

const SwipeCard = {
  mounted() {
    this.card = this.el;
    this.startX = null;
    this.startY = null;
    this.dragging = false;

    this.onPointerDown = (e) => {
      if (e.target.closest("[data-no-drag]")) return;
      this.startX = e.clientX;
      this.startY = e.clientY;
      this.dragging = true;
      this.card.setPointerCapture?.(e.pointerId);
      this.card.style.transition = "none";
    };

    this.onPointerMove = (e) => {
      if (!this.dragging) return;
      const dx = e.clientX - this.startX;
      const dy = e.clientY - this.startY;
      if (Math.abs(dx) < 6 && Math.abs(dy) < 6) return;
      const rotate = dx / 22;
      this.card.style.transform = `translate(${dx}px, ${dy * 0.35}px) rotate(${rotate}deg)`;
      this.card.dataset.leaning = dx > 0 ? "right" : "left";
    };

    this.onPointerUp = (e) => {
      if (!this.dragging) return;
      this.dragging = false;
      const dx = e.clientX - this.startX;
      this.card.style.transition = "transform 220ms cubic-bezier(0.2, 0.8, 0.2, 1)";
      if (Math.abs(dx) >= SWIPE_THRESHOLD) {
        this.fling(dx > 0 ? "right" : "left");
      } else {
        this.card.style.transform = "";
        delete this.card.dataset.leaning;
      }
      this.startX = null;
      this.startY = null;
    };

    this.card.addEventListener("pointerdown", this.onPointerDown);
    this.card.addEventListener("pointermove", this.onPointerMove);
    this.card.addEventListener("pointerup", this.onPointerUp);
    this.card.addEventListener("pointercancel", this.onPointerUp);

    this.onNudge = (event) => {
      const direction = event.detail?.direction;
      if (direction === "left" || direction === "right") this.fling(direction);
    };
    this.card.addEventListener("vs:nudge", this.onNudge);
  },

  fling(direction) {
    if (this.card.dataset.flying === "true") return;
    this.card.dataset.flying = "true";
    const sign = direction === "right" ? 1 : -1;
    this.card.style.transform = `translate(${sign * 140}%, ${sign * 8}%) rotate(${sign * 24}deg)`;
    this.card.style.opacity = "0";
    this.pushEvent(direction === "right" ? "match" : "pass", {});
  },

  destroyed() {
    this.card.removeEventListener("pointerdown", this.onPointerDown);
    this.card.removeEventListener("pointermove", this.onPointerMove);
    this.card.removeEventListener("pointerup", this.onPointerUp);
    this.card.removeEventListener("pointercancel", this.onPointerUp);
    this.card.removeEventListener("vs:nudge", this.onNudge);
  },
};

export default SwipeCard;
