import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["panel", "message", "visual", "fill", "pollError", "queueNotice"];
  static values = { url: String };

  connect() {
    this.abortController = new AbortController();
    this.schedulePoll();
  }

  disconnect() {
    clearTimeout(this.timer);
    this.abortController.abort();
  }

  schedulePoll() {
    this.timer = setTimeout(() => this.poll(), 3000);
  }

  async poll() {
    try {
      const response = await fetch(this.urlValue, {
        headers: { Accept: "application/json" },
        signal: this.abortController.signal,
      });
      if (response.redirected) {
        window.location.assign(response.url);
        return;
      }
      if (!response.ok) throw new Error(`Import status request failed: ${response.status}`);

      const result = await response.json();
      if (!["queued", "running", "succeeded", "failed"].includes(result.status)) {
        throw new Error("Invalid import status");
      }
      if (
        ["succeeded", "failed"].includes(result.status) &&
        typeof result.result_message !== "string"
      ) {
        throw new Error("Missing import result");
      }

      this.pollErrorTarget.hidden = true;
      this.queueNoticeTarget.hidden = result.status !== "queued";
      if (result.status === "queued" || result.status === "running") {
        this.schedulePoll();
        return;
      }

      if (result.status === "succeeded") {
        this.panelTarget.style.setProperty(
          "--import-finish-from",
          getComputedStyle(this.fillTarget).transform,
        );
      } else {
        this.messageTarget.setAttribute("role", "alert");
      }
      this.messageTarget.textContent = result.result_message;
      this.panelTarget.classList.remove("is-active");
      this.panelTarget.classList.add(result.status === "succeeded" ? "is-succeeded" : "is-failed");
      if (result.status === "failed") {
        this.visualTarget.hidden = true;
      }
    } catch (error) {
      if (this.abortController.signal.aborted) return;
      console.error("Could not check channel import status", error);
      this.pollErrorTarget.hidden = false;
      this.schedulePoll();
    }
  }
}
