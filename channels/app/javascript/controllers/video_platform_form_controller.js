import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["endpoint", "preview"];
  static values = { baseUrl: String };

  connect() {
    this.update();
  }

  update() {
    const endpoint = this.endpointTarget.value;
    const params = new URLSearchParams();
    this.element.querySelectorAll("[data-field]").forEach((label) => {
      const input = label.querySelector("input");
      if (input.value.trim()) params.set(label.dataset.field, input.value.trim());
    });
    this.previewTarget.textContent = this.hasBaseUrlValue
      ? `GET ${this.baseUrlValue}/${endpoint.split(".")[0]}?${params}\nX-Goog-Api-Key: REDACTED`
      : "Set VIDEO_PLATFORM_API_BASE_URL to preview a request.";
  }
}
