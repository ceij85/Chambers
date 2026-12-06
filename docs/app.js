(() => {
  const STORAGE_KEY = "chambers_web_theme";
  const DEFAULT_THEME = "cobalt";

  function applyTheme(themeName) {
    const valid = ["cobalt", "emerald", "amethyst", "dark-paper", "archival-paper"];
    const next = valid.includes(themeName) ? themeName : DEFAULT_THEME;
    document.documentElement.setAttribute("data-theme", next);
    localStorage.setItem(STORAGE_KEY, next);
    document.querySelectorAll("[data-set-theme]").forEach((btn) => {
      btn.classList.toggle("active", btn.getAttribute("data-set-theme") === next);
      btn.setAttribute("aria-pressed", String(btn.getAttribute("data-set-theme") === next));
    });
  }

  document.addEventListener("DOMContentLoaded", () => {
    const saved = localStorage.getItem(STORAGE_KEY) || DEFAULT_THEME;
    applyTheme(saved);

    document.querySelectorAll("[data-set-theme]").forEach((btn) => {
      btn.addEventListener("click", () => {
        applyTheme(btn.getAttribute("data-set-theme"));
      });
    });

    const mainImage = document.getElementById("gallery-active-image");
    const mainCaption = document.getElementById("gallery-active-caption");
    const thumbs = document.querySelectorAll("[data-gallery-src]");

    thumbs.forEach((btn) => {
      btn.addEventListener("click", () => {
        if (!mainImage || !mainCaption) return;
        mainImage.src = btn.getAttribute("data-gallery-src");
        mainImage.alt = btn.getAttribute("data-gallery-title") || "Chambers preview";
        mainCaption.textContent = btn.getAttribute("data-gallery-caption") || "";
        thumbs.forEach((t) => t.classList.remove("active"));
        btn.classList.add("active");
      });
    });
  });
})();
