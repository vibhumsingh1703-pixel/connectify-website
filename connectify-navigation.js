/* Shared Connectify in-app back navigation. Works with GitHub Pages subpaths. */
(() => {
  if (document.getElementById("connectifyBackButton")) return;

  const basePath = "/connectify-website/";
  const currentPath = window.location.pathname;
  if (currentPath === basePath || currentPath === basePath + "index.html") return;
  const route = (suffix) => basePath + suffix;
  const fallbacks = [
    ["/marketplace/shop/", ""],
    ["/marketplace/seller/", ""],
    ["/marketplace/orders/", ""],
    ["/admin/marketplace/", "admin/"],
    ["/admin/login/", ""],
    ["/admin/", ""],
    ["/business-community/", "business/"],
    ["/customer-community/", "business/"],
    ["/customer/", ""],
    ["/business/", ""],
    ["/community/", ""],
    ["/explore/", ""],
    ["/intro/businesses/", "intro/"],
    ["/intro/creators/", "intro/"],
    ["/intro/professionals/", "intro/"],
    ["/intro/how-it-works/", "intro/"],
    ["/intro/", ""]
  ];

  const sameSiteReferrer = (() => {
    try {
      const ref = new URL(document.referrer);
      return ref.origin === window.location.origin &&
        ref.pathname.startsWith(basePath) &&
        ref.pathname !== currentPath;
    } catch (_) {
      return false;
    }
  })();

  let fallback = route("");
  for (const [suffix, destination] of fallbacks) {
    if (currentPath.includes(suffix)) {
      fallback = route(destination);
      break;
    }
  }

  const button = document.createElement("button");
  button.id = "connectifyBackButton";
  button.type = "button";
  button.setAttribute("aria-label", "Go back to the previous Connectify page");
  button.title = "Back";
  button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M19 12H5M12 19l-7-7 7-7"/></svg>';
  button.addEventListener("click", () => {
    if (sameSiteReferrer && window.history.length > 1) {
      window.history.back();
      return;
    }
    if (fallback !== currentPath) {
      window.location.assign(fallback);
      return;
    }
    button.disabled = true;
    button.title = "You are already at the Connectify home page";
    button.setAttribute("aria-label", "You are already at the Connectify home page");
  });

  const style = document.createElement("style");
  style.textContent = `
    #connectifyBackButton {
      position: fixed; top: 12px; left: 12px; z-index: 2147483000;
      width: 42px; height: 42px; display: grid; place-items: center;
      padding: 0; border: 1px solid rgba(148,163,184,.42);
      border-radius: 13px; background: rgba(10,24,48,.94);
      color: #fff; box-shadow: 0 5px 18px rgba(0,0,0,.2);
      cursor: pointer; -webkit-tap-highlight-color: transparent;
      backdrop-filter: blur(10px);
    }
    #connectifyBackButton svg { width: 21px; height: 21px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
    #connectifyBackButton:active { transform: scale(.96); }
    #connectifyBackButton:disabled { opacity: .45; cursor: default; }
    header.top, header.topbar, header { padding-left: 64px !important; }
    body > main.wrap > .brand, body > main > .brand, body > .wrap > .brand { margin-left: 54px; }
    .side > .brand { padding-left: 48px; }
    .launch-brand { left: calc(6% + 54px) !important; }
    body > p { padding-left: 54px; }
    @media (max-width: 520px) {
      #connectifyBackButton { top: 9px; left: 9px; width: 38px; height: 38px; border-radius: 12px; }
    }
  `;
  document.head.appendChild(style);
  document.body.appendChild(button);
})();