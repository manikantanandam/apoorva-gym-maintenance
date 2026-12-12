// Progressive enhancement for the docs site: everything degrades to plain Markdown output.
(() => {
  const root = document.documentElement;
  const base = root.dataset.base || "";
  const path = document.body.dataset.path || "";
  const content = document.getElementById("content");
  const $ = (s, r = content) => r.querySelector(s);
  const $$ = (s, r = content) => [...r.querySelectorAll(s)];
  const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
  const store = { get: (k) => { try { return localStorage.getItem(k); } catch { return null; } }, set: (k, v) => { try { localStorage.setItem(k, v); } catch {} } };
  const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));

  // theme
  const saved = store.get("theme");
  if (saved) root.dataset.theme = saved;
  document.getElementById("theme-toggle").onclick = () => {
    const dark = root.dataset.theme === "dark" || (!root.dataset.theme && matchMedia("(prefers-color-scheme: dark)").matches);
    root.dataset.theme = dark ? "light" : "dark";
    store.set("theme", root.dataset.theme);
    location.reload(); // re-render mermaid in the new theme
  };

  // reading progress
  const bar = document.getElementById("progress");
  addEventListener("scroll", () => {
    const h = document.documentElement;
    bar.style.width = (h.scrollTop / Math.max(1, h.scrollHeight - h.clientHeight)) * 100 + "%";
  }, { passive: true });

  // count-up stats
  $$("[data-count]").forEach((n) => {
    const to = +n.dataset.count, t0 = performance.now();
    const tick = (t) => { const p = Math.min(1, (t - t0) / 900); n.textContent = Math.round(to * (1 - Math.pow(1 - p, 3))); if (p < 1) requestAnimationFrame(tick); };
    requestAnimationFrame(tick);
  });

  // reading time
  const h1 = $("h1");
  if (h1 && !$(".hero") && path !== "/") {
    const words = content.innerText.split(/\s+/).length;
    const tables = $$("table").length, diagrams = $$("pre.mermaid, code.language-mermaid").length;
    const meta = el("div", "meta", `<span>⏱ ${Math.max(1, Math.round(words / 220))} min read</span>` +
      (tables ? `<span>▦ ${tables} table${tables > 1 ? "s" : ""}</span>` : "") + (diagrams ? `<span>◇ ${diagrams} diagram${diagrams > 1 ? "s" : ""}</span>` : ""));
    h1.after(meta);
  }

  // heading anchors + TOC with scrollspy
  const heads = $$("h2, h3").filter((h) => !h.closest(".hero"));
  heads.forEach((h) => {
    if (!h.id) h.id = h.textContent.trim().toLowerCase().replace(/[^\w]+/g, "-").replace(/^-|-$/g, "");
    const a = el("a", "anchor", "#"); a.href = "#" + h.id; h.prepend(a);
  });
  const toc = document.getElementById("toc");
  if (heads.length >= 3 && path !== "/") {
    toc.innerHTML = "<h4>On this page</h4>" + heads.map((h) => `<a class="${h.tagName === "H3" ? "l3" : ""}" href="#${h.id}">${esc(h.textContent.replace(/^#/, ""))}</a>`).join("");
    const links = $$("a", toc);
    const spy = new IntersectionObserver((es) => es.forEach((e) => {
      if (e.isIntersecting) { links.forEach((l) => l.classList.toggle("on", l.getAttribute("href") === "#" + e.target.id)); }
    }), { rootMargin: "-70px 0px -70% 0px" });
    heads.forEach((h) => spy.observe(h));
  }

  // callouts from blockquotes ("> **Note:** ..." or GitHub "> [!NOTE]")
  const kinds = { note: ["note", "Note"], tip: ["tip", "Tip"], important: ["note", "Important"], warning: ["warn", "Warning"], caution: ["risk", "Caution"],
    decided: ["decision", "Decision"], decision: ["decision", "Decision"], risk: ["risk", "Risk"], todo: ["warn", "To do"], "open question": ["warn", "Open question"] };
  $$("blockquote").forEach((q) => {
    const t = q.textContent.trim();
    const m = t.match(/^\[!(\w+)\]/) || t.match(/^(note|tip|warning|caution|decided|decision|risk|todo|open question|important)\b/i);
    if (!m) return;
    const k = kinds[m[1].toLowerCase()]; if (!k) return;
    q.classList.add("callout", k[0]);
    const first = q.querySelector("p");
    if (first) first.innerHTML = first.innerHTML.replace(/^\s*(\[!\w+\]|<strong>[^<]*<\/strong>:?|\w+(\s\w+)?:)\s*/i, "");
    q.prepend(el("span", "ttl", k[1]));
  });

  // code copy buttons
  $$("pre").forEach((p) => {
    if (p.classList.contains("mermaid") || !p.querySelector("code")) return;
    const b = el("button", "copy", "Copy");
    b.onclick = () => navigator.clipboard.writeText(p.innerText.replace(/Copy$/, "").trim()).then(() => { b.textContent = "Copied ✓"; setTimeout(() => (b.textContent = "Copy"), 1200); });
    p.append(b);
  });

  // tables: wrap, pills, chips, filter, sort
  const sev = (s) => ({ low: "low", medium: "med", med: "med", high: "high", critical: "high" }[s.toLowerCase()]);
  // Document models: parse "Field | Type | Notes" tables into a registry so embedded
  // models (e.g. [SaleItem]) can be expanded inline in the JSON and tree views.
  const models = new Map();
  const modelName = (h) => { const t = h.textContent.replace(/^#/, "").trim(); const m = t.match(/\(([A-Z]\w+)/); return m ? m[1] : t.split(/\s/)[0]; };
  const headingOf = (node) => { let h = node.previousElementSibling; while (h && !/^H[1-4]$/.test(h.tagName)) h = h.previousElementSibling; return h; };
  const parseFields = (rows) => rows.flatMap((r) => {
    const keys = r.cells[0].textContent.split(",").map((k) => k.trim()).filter(Boolean);
    const types = r.cells[1].textContent.split(",").map((k) => k.trim());
    const note = r.cells[2] ? r.cells[2].textContent.trim() : "";
    return keys.map((k, i) => ({ key: k, type: (types.length === keys.length ? types[i] : r.cells[1].textContent.trim()), note: i === keys.length - 1 ? note : "" }));
  });
  const embedded = (type) => { const m = type.match(/[A-Z]\w+/g); return m && m.find((n) => models.has(n)); };

  const tables = $$("table");
  tables.forEach((t) => { // register document models before any view is built
    if (!/^field\s*type/i.test($$("th", t).map((h) => h.textContent.trim()).join(" "))) return;
    const h = headingOf(t);
    if (h) models.set(modelName(h), parseFields($$("tbody tr", t)));
  });
  tables.forEach((t) => {
    const heads = $$("th", t).map((h) => h.textContent.trim().toLowerCase());
    const wrap = el("div", "tbl-wrap"), scroll = el("div", "tbl-scroll");
    t.replaceWith(wrap); scroll.append(t); wrap.append(scroll);
    $$("td", t).forEach((td) => {
      const x = td.textContent.trim();
      if (sev(x) && /^(low|medium|med|high|critical)$/i.test(x)) td.innerHTML = `<span class="pill ${sev(x)}">${esc(x)}</span>`;
      else if (/^(decided|done|shipped|yes|✅)$/i.test(x)) td.innerHTML = `<span class="pill done">${esc(x)}</span>`;
      else if (/^(planned|later|open|tbd|no)$/i.test(x)) td.innerHTML = `<span class="pill info">${esc(x)}</span>`;
      else if (/^(N?FR|NFR|R|M)-?\d+[a-z]?$/i.test(x)) td.innerHTML = `<span class="chip">${esc(x)}</span>`;
    });
    const rows = $$("tbody tr", t);
    if (rows.length > 8 && !heads.includes("screen")) {
      const tools = el("div", "tbl-tools", `<input type="search" placeholder="Filter ${rows.length} rows…"><span class="count"></span>`);
      wrap.prepend(tools);
      const inp = $("input", tools), cnt = $(".count", tools);
      inp.oninput = () => { const q = inp.value.toLowerCase(); let n = 0; rows.forEach((r) => { const ok = r.textContent.toLowerCase().includes(q); r.hidden = !ok; n += ok; }); cnt.textContent = q ? `${n} of ${rows.length}` : ""; };
    }
    $$("th", t).forEach((th, i) => {
      if (rows.length < 4) return;
      th.classList.add("sortable"); let asc = true;
      th.onclick = () => {
        const body = $("tbody", t);
        [...rows].sort((a, b) => a.cells[i].textContent.localeCompare(b.cells[i].textContent, undefined, { numeric: true }) * (asc ? 1 : -1)).forEach((r) => body.append(r));
        asc = !asc;
      };
    });

    // risk table → likelihood × impact heatmap
    if (heads.includes("likelihood") && heads.includes("impact")) {
      const li = heads.indexOf("likelihood"), im = heads.indexOf("impact"), ri = 0;
      const lv = ["low", "medium", "high"], g = el("div", "heat");
      g.append(el("div", "ax", "Impact ↑ / Likelihood →"));
      lv.forEach((l) => g.append(el("div", "ax", l[0].toUpperCase() + l.slice(1))));
      [2, 1, 0].forEach((i) => {
        g.append(el("div", "ax", lv[i][0].toUpperCase() + lv[i].slice(1)));
        lv.forEach((_, j) => {
          const c = el("div", "cell s" + Math.min(2, Math.floor((i + j) / 1.5)));
          rows.forEach((r) => {
            if (r.cells[li].textContent.trim().toLowerCase().startsWith(lv[j]) && r.cells[im].textContent.trim().toLowerCase().startsWith(lv[i]))
              c.append(el("i", "", esc(r.cells[ri].textContent.trim())));
          });
          g.append(c);
        });
      });
      wrap.before(g);
    }

    // roadmap table → timeline
    if (heads[0] === "phase" && heads.includes("scope")) {
      const tl = el("div", "timeline");
      rows.forEach((r) => {
        const c = [...r.cells].map((x) => x.textContent.trim());
        tl.append(el("div", "tl", `<h4>${esc(c[0])}</h4><p>${esc(c[1])}</p><div class="exit">✓ ${esc(c[2] || "")}</div>`));
      });
      const d = el("details", "raw", "<summary>Show as table</summary>");
      wrap.before(tl); wrap.replaceWith(d); d.append(wrap);
    }

    // Firestore collections → tree view; document field tables → JSON view
    if (heads[0] === "path" && heads.length >= 3) buildViews(wrap, rows, "tree");
    if (heads[0] === "field" && heads.includes("type")) buildViews(wrap, rows, "fields");

    // designs index → screenshot gallery
    if (heads[0] === "#" && heads.includes("screen") && path.includes("/designs")) buildGallery(wrap, t, rows);
    // docs index → cards
    if (heads[0] === "#" && heads[1] === "doc") buildDocCards(wrap, rows);
  });

  // captioned bar with a view switch: collections tree, or Tree / JSON / Table for a document model
  function buildViews(wrap, rows, kind) {
    const isTree = kind === "tree", h = headingOf(wrap);
    const title = h ? h.textContent.replace(/^#/, "").trim() : "";
    const bar = el("div", "viewbar", `<div><span class="vb-kind ${kind}">${isTree ? "Collection list" : "Document model"}</span><b>${esc(isTree ? "All Firestore collections" : title)}</b><small>${rows.length} ${isTree ? "paths" : "fields"}</small></div>`);
    const view = el("div", "view"), sw = el("div", "seg");
    const modes = isTree ? ["🌳 Tree", "▦ Table"] : ["🌳 Tree", "{ } JSON", "▦ Table"];
    const btns = modes.map((m) => el("button", "", m));
    sw.append(...btns); bar.append(sw);
    const tools = el("div", "seg"), ex = el("button", "", "Expand all"), co = el("button", "", "Collapse all");
    ex.onclick = () => $$("details", view).forEach((d) => (d.open = true)); co.onclick = () => $$("details", view).forEach((d) => (d.open = false));
    tools.append(ex, co); bar.append(tools);
    wrap.before(bar, view);
    const fields = isTree ? null : parseFields(rows);
    const show = (i) => {
      const m = modes[i];
      btns.forEach((x, j) => x.classList.toggle("on", j === i));
      wrap.hidden = !m.includes("Table"); view.hidden = !wrap.hidden; tools.hidden = !m.includes("Tree");
      view.replaceChildren(m.includes("Tree") ? (isTree ? treeView(rows) : fieldTree(fields, 0)) : m.includes("JSON") ? jsonView(fields) : el("span"));
    };
    btns.forEach((x, i) => (x.onclick = () => show(i)));
    show(isTree ? 0 : 1); // models open as JSON, collections as a tree
  }

  function jsonView(fields) {
    const pre = el("pre", "json");
    const body = (fs, ind) => fs.map((f) => {
      const sub = embedded(f.type), pad = "  ".repeat(ind);
      const note = f.note ? ` <span class="jc">// ${esc(f.note)}</span>` : "";
      if (sub) {
        const arr = /^\[|\[\]/.test(f.type), inner = body(models.get(sub), ind + (arr ? 2 : 1));
        const o = arr ? "[ {" : "{", c = arr ? "} ]" : "}", ip = "  ".repeat(ind + (arr ? 1 : 0));
        return `${pad}<span class="jk">"${esc(f.key)}"</span>: ${o} <span class="jt">${esc(f.type)}</span>${note}\n${inner}\n${ip}${c},`;
      }
      return `${pad}<span class="jk">"${esc(f.key)}"</span>: <span class="jt">${esc(f.type)}</span>,${note}`;
    }).join("\n");
    pre.innerHTML = "{\n" + body(fields, 1) + "\n}";
    return pre;
  }

  function fieldTree(fields, depth) {
    const box = el("div", depth ? "tkids" : "tree");
    fields.forEach((f) => {
      const sub = embedded(f.type);
      const label = `<span class="tn doc"><code>${esc(f.key)}</code></span><span class="tid">${esc(f.type)}</span>`;
      if (!sub || depth > 3) { box.append(el("div", "tleaf", label + (f.note ? `<span class="tnote">${esc(f.note)}</span>` : ""))); return; }
      const d = el("details", "tnode", `<summary>${label}${f.note ? `<span class="tnote">${esc(f.note)}</span>` : ""}</summary>`);
      d.open = depth < 1; d.append(fieldTree(models.get(sub), depth + 1)); box.append(d);
    });
    return box;
  }

  function treeView(rows) {
    const rootNode = { kids: new Map() };
    rows.forEach((r) => {
      const unused = !!r.cells[0].querySelector("del");
      const segs = r.cells[0].textContent.trim().split("/");
      let n = rootNode;
      segs.forEach((s, i) => {
        if (!n.kids.has(s)) n.kids.set(s, { name: s, coll: i % 2 === 0, kids: new Map() });
        n = n.kids.get(s);
      });
      n.id = r.cells[1].innerHTML; n.desc = r.cells[2].innerHTML; n.unused = unused; n.path = segs.join("/");
    });
    const render = (n, depth) => {
      const label = `<span class="tn ${n.coll ? "coll" : "doc"}">${n.coll ? "📁" : "📄"} <code>${esc(n.name)}</code></span>` +
        (n.id ? `<span class="tid">${n.id}</span>` : "");
      const info = n.desc ? `<div class="tdesc">${n.desc}</div>` : "";
      if (!n.kids.size) { const d = el("div", "tleaf" + (n.unused ? " unused" : ""), label + info); return d; }
      const d = el("details", "tnode" + (n.unused ? " unused" : ""), `<summary>${label}</summary>${info}`);
      d.open = depth < 2;
      const kids = el("div", "tkids");
      n.kids.forEach((k) => kids.append(render(k, depth + 1)));
      d.append(kids);
      return d;
    };
    const box = el("div", "tree");
    rootNode.kids.forEach((k) => box.append(render(k, 0)));
    return box;
  }

  function buildDocCards(wrap, rows) {
    const icons = ["🧭", "📋", "🏗️", "🎨", "🚩", "📈", "🚀", "🔐", "🗺️", "🏢", "🎯", "🗄️"];
    const cards = el("div", "cards");
    rows.forEach((r, i) => {
      const a = $("a", r.cells[1]); if (!a) return;
      const c = el("a", "card", `<span class="num">${esc(r.cells[0].textContent.trim())}</span><div class="ico">${icons[i] || "📄"}</div><strong>${esc(a.textContent)}</strong><span>${esc(r.cells[2].textContent)}</span>`);
      c.href = a.href;
      cards.append(c);
    });
    const d = el("details", "raw", "<summary>Show as table</summary>");
    wrap.before(cards); wrap.replaceWith(d); d.append(wrap);
  }

  function buildGallery(wrap, t, rows) {
    const shots = rows.map((r) => {
      const a = $("a", r.cells[1]);
      return a ? { n: r.cells[0].textContent.trim(), name: a.textContent, src: a.href, theme: r.cells[2].textContent.trim(), note: r.cells[3].textContent.trim(), group: a.textContent.split("-")[0] } : null;
    }).filter(Boolean);
    const themes = [...new Set(shots.map((s) => s.theme))], groups = [...new Set(shots.map((s) => s.group))];
    const tools = el("div", "gal-tools", `<input type="search" placeholder="Search ${shots.length} screens…"><span class="count"></span>`);
    const chips = el("div", "gal-tools");
    let tf = "", gf = "";
    const mk = (label, on) => { const b = el("button", "fchip", esc(label)); b.onclick = () => on(b); return b; };
    const reset = (box, fn) => (b) => { const was = b.classList.contains("on"); $$(".fchip", box).forEach((x) => x.classList.remove("on")); if (!was) b.classList.add("on"); fn(was ? "" : b.textContent); apply(); };
    const tbox = el("div", "gal-tools", "<span class='count'>Theme</span>"), gbox = el("div", "gal-tools", "<span class='count'>Area</span>");
    themes.forEach((x) => tbox.append(mk(x, reset(tbox, (v) => (tf = v)))));
    groups.forEach((x) => gbox.append(mk(x, reset(gbox, (v) => (gf = v)))));
    const grid = el("div", "gallery");
    shots.forEach((s) => {
      const c = el("div", "shot", `<img loading="lazy" src="${s.src}" alt="${esc(s.name)}"><div><em>${esc(s.n)} · ${esc(s.theme)}</em><b>${esc(s.name)}</b><small>${esc(s.note)}</small></div>`);
      c.onclick = () => openLightbox(s.src, `${s.n} · ${s.name} — ${s.note}`);
      s.node = c; grid.append(c);
    });
    const q = $("input", tools), cnt = $(".count", tools);
    function apply() {
      const t = q.value.toLowerCase(); let n = 0;
      shots.forEach((s) => { const ok = (!tf || s.theme === tf) && (!gf || s.group === gf) && (s.name + s.note + s.theme).toLowerCase().includes(t); s.node.hidden = !ok; n += ok; });
      cnt.textContent = `${n} of ${shots.length}`;
    }
    q.oninput = apply; apply();
    const d = el("details", "raw", "<summary>Show as table</summary>");
    wrap.before(tools, tbox, gbox, grid); wrap.replaceWith(d); d.append(wrap);
  }

  // lightbox
  const lb = document.getElementById("lightbox");
  function openLightbox(src, cap) { $("img", lb).src = src; $(".lb-cap", lb).textContent = cap || ""; lb.hidden = false; }
  lb.onclick = () => (lb.hidden = true);
  $$("img").forEach((i) => { if (!i.closest(".shot")) i.onclick = () => openLightbox(i.src, i.alt); });

  // search palette (⌘K or /)
  const pal = document.getElementById("palette"), inp = document.getElementById("palette-input"), res = document.getElementById("palette-results");
  let index = null, sel = 0, hits = [];
  const load = () => index ? Promise.resolve(index) : fetch(base + "/search.json").then((r) => r.json()).then((j) => (index = j)).catch(() => (index = []));
  const open = () => { pal.hidden = false; inp.value = ""; inp.focus(); load().then(render); };
  const close = () => (pal.hidden = true);
  function render() {
    const q = inp.value.trim().toLowerCase(), terms = q.split(/\s+/).filter(Boolean);
    hits = (index || []).map((p) => {
      const title = p.title.toLowerCase(), text = p.text.toLowerCase(); let s = 0;
      for (const t of terms) { if (title.includes(t)) s += 10; const i = text.indexOf(t); if (i >= 0) s += 3 + Math.min(3, (text.split(t).length - 1) / 4); else if (!title.includes(t)) return null; }
      return { p, s: terms.length ? s : p.path.includes("decisions") ? 0 : 1 };
    }).filter(Boolean).sort((a, b) => b.s - a.s).slice(0, 12);
    sel = 0;
    res.innerHTML = hits.map(({ p }, i) => {
      let snip = p.text.slice(0, 110);
      const at = terms.length ? p.text.toLowerCase().indexOf(terms[0]) : -1;
      if (at >= 0) snip = (at > 40 ? "…" : "") + p.text.slice(Math.max(0, at - 40), at + 90);
      let h = esc(snip); terms.forEach((t) => (h = h.replace(new RegExp("(" + t.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + ")", "gi"), "<mark>$1</mark>")));
      const area = p.path.includes("decisions") ? "Decision" : p.path.includes("designs") ? "Designs" : "Doc";
      return `<li data-i="${i}" class="${i ? "" : "on"}"><b>${esc(p.title)} <kbd>${area}</kbd></b><small>${h}</small></li>`;
    }).join("") || "<li><small>No matches</small></li>";
  }
  const go = (i) => hits[i] && (location.href = hits[i].p.url);
  inp.oninput = render;
  res.onclick = (e) => { const li = e.target.closest("li[data-i]"); if (li) go(+li.dataset.i); };
  pal.onclick = (e) => { if (e.target === pal) close(); };
  document.getElementById("search-open").onclick = open;
  addEventListener("keydown", (e) => {
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") { e.preventDefault(); pal.hidden ? open() : close(); }
    else if (e.key === "/" && pal.hidden && !/input|textarea/i.test(document.activeElement.tagName)) { e.preventDefault(); open(); }
    else if (e.key === "Escape") { close(); lb.hidden = true; }
    else if (!pal.hidden && (e.key === "ArrowDown" || e.key === "ArrowUp")) {
      e.preventDefault(); sel = (sel + (e.key === "ArrowDown" ? 1 : -1) + hits.length) % hits.length;
      $$("li", res).forEach((l, i) => l.classList.toggle("on", i === sel)); $$("li", res)[sel]?.scrollIntoView({ block: "nearest" });
    } else if (!pal.hidden && e.key === "Enter") go(sel);
  });

  // prev / next between numbered docs
  const m = path.match(/\/docs\/(\d\d)-/);
  if (m) load().then((idx) => {
    const docs = idx.filter((p) => /\/docs\/\d\d-/.test(p.url)).sort((a, b) => a.url.localeCompare(b.url));
    const i = docs.findIndex((p) => path.includes(p.url.split("/docs/")[1].replace(/\.html$/, "")));
    const pg = document.getElementById("pager");
    if (docs[i - 1]) pg.append(Object.assign(el("a", "prev", `<small>← Previous</small>${esc(docs[i - 1].title)}`), { href: docs[i - 1].url }));
    if (docs[i + 1]) pg.append(Object.assign(el("a", "next", `<small>Next →</small>${esc(docs[i + 1].title)}`), { href: docs[i + 1].url }));
  });
})();
