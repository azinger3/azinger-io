import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["dialog", "frame", "handle", "suggestions"];
  static values = { baseUrl: String };

  connect() {
    this.playerOrigin = this.hasBaseUrlValue ? new URL(this.baseUrlValue).origin : null;
    this.onMessage = (event) => {
      if (
        event.origin !== this.playerOrigin ||
        event.source !== this.frameTarget.querySelector("iframe")?.contentWindow
      )
        return;
      let data;
      try {
        data = JSON.parse(event.data);
      } catch {
        return;
      }
      if (data.event === "onStateChange" && data.info === 0) this.showSuggestions();
    };
    window.addEventListener("message", this.onMessage);
    this.onClose = () => this.frameTarget.replaceChildren();
    this.dialogTarget.addEventListener("close", this.onClose);
  }

  disconnect() {
    window.removeEventListener("message", this.onMessage);
    this.dialogTarget.removeEventListener("close", this.onClose);
  }

  open(event) {
    const { id, title, format } = event.params;
    this.frameTarget.replaceChildren();
    this.suggestionsTarget.replaceChildren();
    this.suggestionsTarget.hidden = true;
    this.handleTarget.setAttribute("aria-expanded", "false");

    if (typeof id === "string" && /^[A-Za-z0-9_-]{11}$/.test(id) && this.playerOrigin) {
      const iframe = document.createElement("iframe");
      iframe.src = `${this.baseUrlValue}/${id}?autoplay=1&rel=0&playsinline=1&enablejsapi=1&origin=${encodeURIComponent(location.origin)}`;
      iframe.title = title;
      iframe.setAttribute("sandbox", "allow-scripts allow-same-origin allow-presentation");
      iframe.setAttribute("allow", "autoplay; encrypted-media; picture-in-picture; fullscreen");
      iframe.allowFullscreen = true;
      iframe.addEventListener("load", () => {
        iframe.contentWindow.postMessage(
          JSON.stringify({ event: "listening", id: 1 }),
          this.playerOrigin,
        );
        iframe.contentWindow.postMessage(
          JSON.stringify({ event: "command", func: "addEventListener", args: ["onStateChange"] }),
          this.playerOrigin,
        );
      });
      this.frameTarget.append(iframe);
    } else {
      const message = document.createElement("p");
      message.textContent =
        id && !this.playerOrigin
          ? "Video player is not configured. Set VIDEO_PLATFORM_PLAYER_BASE_URL and try again."
          : "This is a sample video. Real videos will appear here when a video platform feed is connected.";
      this.frameTarget.append(message);
    }

    const cards = [...this.element.querySelectorAll(".video-card")].filter(
      (card) =>
        card.dataset.playerFormatParam === format && card.dataset.playerTitleParam !== title,
    );
    cards
      .sort(() => Math.random() - 0.5)
      .slice(0, 15)
      .forEach((card) => {
        this.suggestionsTarget.append(card.cloneNode(true));
      });
    if (!this.dialogTarget.open) this.dialogTarget.showModal();
  }

  close() {
    this.dialogTarget.close();
    this.frameTarget.replaceChildren();
  }

  backdrop(event) {
    if (event.target === this.dialogTarget) this.close();
  }

  toggleSuggestions() {
    if (this.suggestionsTarget.hidden) this.showSuggestions();
    else {
      this.suggestionsTarget.hidden = true;
      this.handleTarget.setAttribute("aria-expanded", "false");
    }
  }

  touchStart(event) {
    this.touchY = event.changedTouches[0].clientY;
  }

  touchEnd(event) {
    if (this.touchY - event.changedTouches[0].clientY > 30) {
      event.preventDefault();
      this.showSuggestions();
    }
  }

  showSuggestions() {
    this.suggestionsTarget.hidden = false;
    this.handleTarget.setAttribute("aria-expanded", "true");
  }
}
