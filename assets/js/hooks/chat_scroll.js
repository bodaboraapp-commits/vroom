// Keeps the message thread pinned to the newest message when the LiveView
// stream inserts a bubble.
const ChatScroll = {
  mounted() {
    this.scrollToBottom();
    this.observer = new MutationObserver(() => this.scrollToBottom());
    this.observer.observe(this.el, { childList: true, subtree: false });
  },

  updated() {
    this.scrollToBottom();
  },

  scrollToBottom() {
    this.el.scrollTop = this.el.scrollHeight;
  },

  destroyed() {
    this.observer?.disconnect();
  },
};

export default ChatScroll;
