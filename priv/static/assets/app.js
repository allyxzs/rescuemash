const csrfToken = document.querySelector("meta[name='csrf-token']")?.content;
if (window.LiveView && window.Phoenix && csrfToken) {
  const liveSocket = new window.LiveView.LiveSocket("/live", window.Phoenix.Socket, {
    params: {_csrf_token: csrfToken},
    hooks: {
      MessageComposer: {
        mounted() {
          const counter = document.getElementById("char-count");
          const field = this.el.querySelector("textarea");
          const update = () => { if (counter && field) counter.textContent = String(field.value.length); };
          if (field) field.addEventListener("input", update);
          this.handleEvent("message-saved", () => { this.el.reset(); update(); });
          update();
        }
      }
    }
  });
  liveSocket.connect();
}
