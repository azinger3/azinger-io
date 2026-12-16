import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["instructions"];

  connect() {
    const agent = navigator.userAgent;
    const standalone = matchMedia("(display-mode: standalone)").matches || navigator.standalone;
    let instructions;
    if (
      /iPad|iPhone|iPod/.test(agent) ||
      (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1)
    ) {
      instructions = [
        "In Safari, tap Share, then Add to Home Screen.",
        "In Settings, turn on Accessibility → Guided Access and set a passcode.",
        "Open Channels from your home screen, then triple-click the side or Home button to start Guided Access.",
      ];
    } else if (/Android|Silk/.test(agent)) {
      instructions = [
        "Open your browser menu and choose Add to Home screen or Install app.",
        "In device Settings, enable App pinning (sometimes called Screen pinning) and require a PIN to unpin.",
        "Open Channels, open recent apps, then choose Pin from the app's menu.",
      ];
    } else {
      return;
    }
    if (standalone) instructions.shift();
    const list = document.createElement("ol");
    instructions.forEach((instruction) => {
      const item = document.createElement("li");
      item.textContent = instruction;
      list.append(item);
    });
    this.instructionsTarget.replaceChildren(list);
  }
}
