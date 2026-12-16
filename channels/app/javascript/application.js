// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails";
import "controllers";

if ("serviceWorker" in navigator && location.pathname.startsWith("/channels")) {
  window.addEventListener("load", () => {
    navigator.serviceWorker
      .register("/channels/service-worker.js", { scope: "/channels" })
      .catch((error) => console.error("Service worker registration failed:", error));
  });
}
