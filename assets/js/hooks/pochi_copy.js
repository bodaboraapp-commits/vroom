// One-tap copy for the Lipa na Pochi number with an auto-dismissing toast.
const PochiCopy = {
  mounted() {
    this.onClick = async (event) => {
      const source = event.currentTarget.dataset.copy || this.el.dataset.copy || "";
      if (!source) return;
      try {
        await navigator.clipboard.writeText(source);
      } catch (_e) {
        const textarea = document.createElement("textarea");
        textarea.value = source;
        textarea.style.position = "fixed";
        textarea.style.opacity = "0";
        document.body.appendChild(textarea);
        textarea.select();
        document.execCommand("copy");
        textarea.remove();
      }
      this.toast("Lipa na Pochi number copied!");
    };
    this.el.addEventListener("click", this.onClick);
  },

  toast(message) {
    const existing = document.getElementById("vs-toast");
    if (existing) existing.remove();
    const toast = document.createElement("div");
    toast.id = "vs-toast";
    toast.textContent = message;
    toast.className =
      "fixed top-4 inset-x-4 z-[60] mx-auto max-w-[398px] rounded-2xl bg-[#1E293B] px-4 py-3 text-center text-sm font-semibold text-white shadow-xl transition-opacity duration-300";
    document.body.appendChild(toast);
    setTimeout(() => {
      toast.style.opacity = "0";
    }, 1800);
    setTimeout(() => toast.remove(), 2400);
  },

  destroyed() {
    this.el.removeEventListener("click", this.onClick);
  },
};

export default PochiCopy;
