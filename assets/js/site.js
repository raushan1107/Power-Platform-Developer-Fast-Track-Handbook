/* Handbook runtime: nav, theme, progress, TOC, copy buttons, tabs. No dependencies. */
(function () {
  const NAV = [
    { group: "Start here", items: [
      ["index.html", "", "Home, mindset & learning path"],
      ["case-study.html", "", "Case study: Contoso Utilities"],
      ["setup.html", "", "Set up your practice environment"],
    ]},
    { group: "Part I · Learn", items: [
      ["modules/01-design-principles.html", "01", "Design principles"],
      ["modules/02-solution-architecture.html", "02", "Solution architecture & components"],
      ["modules/03-power-apps-best-practices.html", "03", "Power Apps best practices"],
      ["modules/04-automate-dataverse-best-practices.html", "04", "Power Automate & Dataverse"],
      ["modules/05-extensibility.html", "05", "Extensibility: connectors, PCF, Azure"],
      ["modules/06-scale-performance.html", "06", "Scale, performance & monitoring"],
      ["modules/07-alm-devops.html", "07", "ALM & DevOps"],
      ["modules/08-security-governance.html", "08", "Security, governance & quality"],
    ]},
    { group: "Part II · Walkthroughs", items: [
      ["demos/demo-01-requirements-to-design.html", "D1", "Requirement → design"],
      ["demos/demo-02-dataverse-model-environments.html", "D2", "Dataverse model & environments"],
      ["demos/demo-03-canvas-components-powerfx.html", "D3", "Components, Power Fx & model-driven"],
      ["demos/demo-04-modular-flows-error-handling.html", "D4", "Modular flows & error handling"],
      ["demos/demo-05-dataverse-plugin.html", "D5", "Server-side logic: plug-in"],
      ["demos/demo-06-custom-connector-azure-function.html", "D6", "Custom connector + Azure Function"],
      ["demos/demo-07-pcf-control.html", "D7", "PCF code component"],
      ["demos/demo-08-service-bus-integration.html", "D8", "Azure Service Bus integration"],
      ["demos/demo-09-delegation-limits.html", "D9", "Delegation & limits"],
      ["demos/demo-10-alm-pipelines.html", "D10", "Solutions, env vars & pipelines"],
      ["demos/demo-11-github-actions.html", "D11", "Source control & GitHub Actions"],
      ["demos/demo-12-security-dlp-checker.html", "D12", "Security, DLP & Solution Checker"],
    ]},
    { group: "Part III · Keep", items: [
      ["assets.html", "", "Ready-made code & prompts"],
      ["cheat-sheet.html", "", "Architect's cheat sheet"],
      ["glossary.html", "", "Glossary"],
      ["references.html", "", "References & next steps"],
    ]},
  ];

  // Work out the site root from this script's src (assets/js/site.js)
  const me = document.currentScript || document.querySelector('script[src*="assets/js/site.js"]');
  const root = me.getAttribute("src").replace(/assets\/js\/site\.js.*$/, "");
  const here = location.pathname.replace(/\\/g, "/");
  const isCurrent = (href) => here.endsWith("/" + href) || (href === "index.html" && /\/$/.test(here));

  // ---------- theme ----------
  const saved = localStorage.getItem("pp-hb-theme");
  if (saved) document.documentElement.setAttribute("data-theme", saved);

  document.addEventListener("DOMContentLoaded", () => {
    // ---------- top bar ----------
    const top = document.createElement("header");
    top.className = "topbar";
    top.innerHTML =
      '<button class="menu-btn" aria-label="Open navigation">☰</button>' +
      '<a class="brand" href="' + root + 'index.html"><span class="logo">PP</span>' +
      '<span>Power Platform Solution Architecture &amp; Development</span></a>' +
      '<span class="spacer"></span>' +
      '<button data-theme-toggle aria-label="Toggle dark mode">◐ Theme</button>' +
      '<button onclick="window.print()" aria-label="Print this page">⎙ Print</button>';
    document.body.prepend(top);
    const bar = document.createElement("div");
    bar.className = "progress";
    document.body.prepend(bar);

    top.querySelector("[data-theme-toggle]").addEventListener("click", () => {
      const cur = document.documentElement.getAttribute("data-theme") === "dark" ? "light" : "dark";
      document.documentElement.setAttribute("data-theme", cur);
      localStorage.setItem("pp-hb-theme", cur);
    });
    top.querySelector(".menu-btn").addEventListener("click", () => document.body.classList.toggle("nav-open"));

    // ---------- sidebar ----------
    const side = document.querySelector(".sidebar");
    if (side) {
      let html = "";
      let flat = [];
      NAV.forEach((g) => {
        html += "<h4>" + g.group + "</h4>";
        g.items.forEach(([href, n, label]) => {
          flat.push([href, n, label]);
          html += '<a href="' + root + href + '"' + (isCurrent(href) ? ' class="active"' : "") + ">" +
            (n ? '<span class="n">' + n + "</span>" : "") + label + "</a>";
        });
      });
      side.innerHTML = html;

      // ---------- pager (auto) ----------
      const pager = document.querySelector(".pager[data-auto]");
      if (pager) {
        const i = flat.findIndex(([h]) => isCurrent(h));
        let p = "";
        if (i > 0) p += '<a class="prev" href="' + root + flat[i - 1][0] + '"><small>← Previous</small>' + flat[i - 1][2] + "</a>";
        if (i >= 0 && i < flat.length - 1) p += '<a class="next" href="' + root + flat[i + 1][0] + '"><small>Next →</small>' + flat[i + 1][2] + "</a>";
        pager.innerHTML = p;
      }
    }

    // ---------- copy buttons + code heads ----------
    document.querySelectorAll(".code").forEach((block) => {
      const pre = block.querySelector("pre");
      if (!pre) return;
      let head = block.querySelector(".code-head");
      if (!head) {
        head = document.createElement("div");
        head.className = "code-head";
        head.innerHTML = "<span>" + (block.dataset.title || block.dataset.lang || "code") + "</span>";
        block.prepend(head);
      }
      const btn = document.createElement("button");
      btn.className = "copy-btn";
      btn.textContent = "Copy";
      btn.addEventListener("click", async () => {
        try { await navigator.clipboard.writeText(pre.innerText); }
        catch (e) {
          const r = document.createRange(); r.selectNodeContents(pre);
          const s = getSelection(); s.removeAllRanges(); s.addRange(r); document.execCommand("copy"); s.removeAllRanges();
        }
        btn.textContent = "Copied"; btn.classList.add("ok");
        setTimeout(() => { btn.textContent = "Copy"; btn.classList.remove("ok"); }, 1400);
      });
      head.appendChild(btn);
    });

    // ---------- tabs ----------
    document.querySelectorAll(".tabs").forEach((t) => {
      const panels = [...t.querySelectorAll(":scope > .tab-panel")];
      const list = document.createElement("div");
      list.className = "tab-list";
      panels.forEach((p, i) => {
        const b = document.createElement("button");
        b.textContent = p.dataset.tab || "Tab " + (i + 1);
        b.addEventListener("click", () => {
          panels.forEach((x) => x.classList.remove("on"));
          list.querySelectorAll("button").forEach((x) => x.classList.remove("on"));
          p.classList.add("on"); b.classList.add("on");
        });
        list.appendChild(b);
        if (i === 0) { p.classList.add("on"); b.classList.add("on"); }
      });
      t.prepend(list);
    });

    // ---------- right TOC ----------
    const toc = document.querySelector(".toc");
    const heads = [...document.querySelectorAll("main h2[id]")];
    if (toc && heads.length) {
      toc.innerHTML = "<h5>On this page</h5>" + heads.map((h) => { const n = h.querySelector(".num"); const t = [...h.childNodes].filter((c) => !(c.classList && c.classList.contains("num"))).map((c) => c.textContent).join("").trim(); return '<a href="#' + h.id + '">' + (n ? n.textContent.trim() + "  " : "") + t + "</a>"; }).join("");
      const links = [...toc.querySelectorAll("a")];
      const io = new IntersectionObserver((es) => {
        es.forEach((e) => {
          if (e.isIntersecting) {
            links.forEach((l) => l.classList.toggle("active", l.getAttribute("href") === "#" + e.target.id));
          }
        });
      }, { rootMargin: "-20% 0px -70% 0px" });
      heads.forEach((h) => io.observe(h));
    }

    // ---------- reading progress ----------
    const onScroll = () => {
      const h = document.documentElement;
      const max = h.scrollHeight - h.clientHeight;
      bar.style.width = (max > 0 ? (h.scrollTop / max) * 100 : 0) + "%";
    };
    document.addEventListener("scroll", onScroll, { passive: true });
    onScroll();
  });
})();
