import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["token"];

  connect() {
    if (window.location.hash.length > 1) {
      this.tokenTarget.value = window.location.hash.slice(1);
      history.replaceState(null, "", window.location.pathname + window.location.search);
    }
  }
}
