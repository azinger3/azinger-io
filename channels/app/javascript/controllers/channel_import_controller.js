import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["pollError", "queueNotice"];
  static values = { url: String };

  connect() {
    this.abortController = new AbortController();
    this.pollDelay = 3000;
    this.schedulePoll();
  }

  disconnect() {
    clearTimeout(this.timer);
    this.abortController.abort();
  }

  schedulePoll() {
    this.timer = setTimeout(() => this.poll(), this.pollDelay);
  }

  async poll() {
    const requestController = new AbortController();
    const abortRequest = () => requestController.abort();
    this.abortController.signal.addEventListener("abort", abortRequest, { once: true });
    const timeout = setTimeout(abortRequest, 10000);

    try {
      const response = await fetch(this.urlValue, {
        headers: { Accept: "application/json" },
        cache: "no-store",
        signal: requestController.signal,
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

      this.pollDelay = 3000;
      this.pollErrorTarget.hidden = true;
      this.queueNoticeTarget.hidden = result.status !== "queued";

      if (result.status === "queued" || result.status === "running") {
        this.schedulePoll();
        return;
      }

      window.location.reload();
    } catch (error) {
      if (this.abortController.signal.aborted) return;

      console.error("Could not check channel import status", error);

      this.pollErrorTarget.hidden = false;
      this.pollDelay = Math.min(this.pollDelay * 2, 15000);

      this.schedulePoll();
    } finally {
      clearTimeout(timeout);
      this.abortController.signal.removeEventListener("abort", abortRequest);
    }
  }
}
