// Specter site: interval readout, entrances and the latest download link.
(() => {
  document.documentElement.classList.add("js");

  // Interval readout, using the app's real numbers: 1 s tone, "playing" for the tone plus 2 s,
  // at most every 5 minutes.
  const TONE_S = 1, PLAYING_S = 3;
  const el = (id) => document.getElementById(id);
  const out = { every: el("r-every"), count: el("r-count"), sound: el("r-sound"), play: el("r-play") };
  const fmt = (s) => (s >= 60 && s % 60 === 0 ? `${s / 60} min` : `${s} s`);
  function set(node, text) {
    if (node.textContent === text) return;
    node.textContent = text;
    node.classList.remove("bump"); void node.offsetWidth; node.classList.add("bump");
  }
  function show(min) {
    const perHour = 60 / min;
    out.every.textContent = min === 1 ? "1 minute" : `${min} minutes`;
    set(out.count, String(perHour));
    set(out.sound, fmt(perHour * TONE_S));
    set(out.play, fmt((60 / Math.max(min, 5)) * PLAYING_S));
  }
  const tabs = document.querySelectorAll(".tabs button");
  tabs.forEach((b) => b.addEventListener("click", () => {
    tabs.forEach((t) => t.setAttribute("aria-pressed", String(t === b)));
    show(Number(b.dataset.min));
  }));

  // Entrances: cards and panels rise in turn as they come into view.
  const items = document.querySelectorAll(".band > h2, .card, .readout, .shot, .faq details, .cta");
  items.forEach((n, i) => { n.classList.add("rise"); n.style.setProperty("--d", `${(i % 3) * 80}ms`); });
  if ("IntersectionObserver" in window) {
    const io = new IntersectionObserver((es) => es.forEach((e) => {
      if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); }
    }), { rootMargin: "0px 0px -8% 0px" });
    items.forEach((n) => io.observe(n));
  } else items.forEach((n) => n.classList.add("in"));

  // Download: link straight to the latest signed zip; the releases page stays as the fallback.
  fetch("https://api.github.com/repos/WolfByteWorks/Specter/releases/latest", { headers: { Accept: "application/vnd.github+json" } })
    .then((r) => (r.ok ? r.json() : Promise.reject(r.status)))
    .then((rel) => {
      const zip = (rel.assets || []).find((a) => /^Specter_v[\d.]+\.zip$/.test(a.name));
      if (!zip || !/^https:\/\/github\.com\//.test(zip.browser_download_url)) return;
      document.querySelectorAll("[data-download]").forEach((a) => { a.href = zip.browser_download_url; });
      const v = String(rel.tag_name || "").replace(/^v/, "");
      if (/^[\d.]+$/.test(v)) document.querySelectorAll("[data-version]").forEach((s) => { s.textContent = `v${v}`; });
    })
    .catch(() => {});
})();
