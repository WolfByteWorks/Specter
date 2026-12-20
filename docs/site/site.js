// Specter site: the interval calculator, section entrances and the latest download link.
(() => {
  document.documentElement.classList.add("js");

  // --- Interval calculator: the numbers Specter really uses. ---
  const INTERVALS = [1, 5, 10, 15];   // minutes, as in the app's menu
  const TONE_SECONDS = 1;              // one-second tone
  const PLAYING_SECONDS = 3;           // "playing" while the tone plays plus 2 s
  const input = document.getElementById("every");
  const note = document.getElementById("answer-note");
  const out = {
    count: document.getElementById("a-count"),
    sound: document.getElementById("a-sound"),
    play: document.getElementById("a-play"),
  };
  const DEFAULT_NOTE = note.textContent;
  const WORDS = { one: 1, a: 1, an: 1, five: 5, ten: 10, fifteen: 15 };

  function minutesFrom(text) {
    const t = text.toLowerCase();
    const num = t.match(/\d+(\.\d+)?/);
    if (num) return parseFloat(num[0]);
    for (const [w, n] of Object.entries(WORDS)) {
      if (new RegExp(`\\b${w}\\b`).test(t)) return n;
    }
    if (/\bminute\b/.test(t)) return 1;
    return null;
  }

  function closest(m) {
    return INTERVALS.reduce((best, v) => (Math.abs(v - m) < Math.abs(best - m) ? v : best));
  }

  function set(el, value) {
    if (el.textContent === value) return;
    el.textContent = value;
    el.classList.remove("bump");
    void el.offsetWidth;
    el.classList.add("bump");
  }

  function update() {
    const asked = minutesFrom(input.value);
    if (asked === null || asked <= 0) {
      note.textContent = "Type a number of minutes, like “every 10 minutes”.";
      return;
    }
    const m = closest(asked);
    note.textContent = m === asked
      ? DEFAULT_NOTE
      : `Specter offers 1, 5, 10 or 15 minutes. The closest is every ${m === 1 ? "minute" : m + " minutes"}.`;
    const perHour = 60 / m;
    set(out.count, String(perHour));
    set(out.sound, `${perHour * TONE_SECONDS} seconds of a 25 Hz hum at -50 dB`);
    set(out.play, `${perHour * PLAYING_SECONDS} seconds an hour, ${PLAYING_SECONDS} at a time`);
  }

  input.addEventListener("input", update);
  document.querySelectorAll("[data-fill]").forEach((b) =>
    b.addEventListener("click", () => {
      input.value = b.dataset.fill;
      update();
      input.focus({ preventScroll: true });
    })
  );
  update();

  // --- Entrances: each section's parts rise in turn, once. ---
  const items = document.querySelectorAll("[data-rise]");
  const groups = new Map();
  items.forEach((el) => {
    const parent = el.closest("section, .rows") || document.body;
    const i = groups.get(parent) || 0;
    el.style.setProperty("--d", `${Math.min(i, 5) * 75}ms`);
    groups.set(parent, i + 1);
  });
  if ("IntersectionObserver" in window) {
    const io = new IntersectionObserver((entries) => {
      entries.forEach((e) => {
        if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); }
      });
    }, { rootMargin: "0px 0px -8% 0px" });
    items.forEach((el) => io.observe(el));
  } else {
    items.forEach((el) => el.classList.add("in"));
  }

  // --- Download: point straight at the latest signed zip; keep the releases page if this fails. ---
  fetch("https://api.github.com/repos/WolfByteWorks/Specter/releases/latest", { headers: { Accept: "application/vnd.github+json" } })
    .then((r) => (r.ok ? r.json() : Promise.reject(r.status)))
    .then((rel) => {
      const zip = (rel.assets || []).find((a) => /^Specter_v[\d.]+\.zip$/.test(a.name));
      if (!zip || !/^https:\/\/github\.com\//.test(zip.browser_download_url)) return;
      document.querySelectorAll("[data-download]").forEach((a) => { a.href = zip.browser_download_url; });
      const v = String(rel.tag_name || "").replace(/^v/, "");
      if (/^[\d.]+$/.test(v)) document.querySelectorAll("[data-version]").forEach((s) => { s.textContent = `Version ${v}.`; });
    })
    .catch(() => {});
})();
