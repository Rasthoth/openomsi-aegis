/* AEGIS dispatch page: canvas radar, live data over sse, lists and charts */
(function () {
  "use strict";

  const G_ACCEL = 9.80665;

  // ---- language, the game menu decides (lang.js is made by tools/build_lang.py) ----
  const LANG = window.AEGIS_LANG || { names: {}, texts: {} };
  const LANG_CODES = Object.keys(LANG.names);
  let langIdx = -1;

  function T(key, vals) {
    const row = LANG.texts[key];
    const text = (row && row[LANG_CODES[langIdx]]) || key;
    return vals ? text.replace(/\{(\w+)\}/g, (m, k) => (k in vals ? String(vals[k]) : m)) : text;
  }
  const people = (n) => (n === 1 ? T("1 passenger") : T("{n} passengers", { n }));
  const big = (text) => text.toLocaleUpperCase(document.documentElement.lang);

  // true if it changed
  function setLang(code) {
    const i = LANG_CODES.indexOf(code);
    if (i < 0 || i === langIdx) return false;
    langIdx = i;
    document.documentElement.lang = code;
    document.title = "AEGIS Leitstelle — " + T("Fleet control centre");
    document.querySelectorAll("[data-t]").forEach((el) => { el.textContent = T(el.dataset.t); });
    document.querySelectorAll("[data-t-title]").forEach((el) => { el.title = T(el.dataset.tTitle); });
    document.querySelectorAll("[data-t-ph]").forEach((el) => { el.placeholder = T(el.dataset.tPh); });
    document.querySelectorAll("[data-t-aria]").forEach((el) => { el.setAttribute("aria-label", T(el.dataset.tAria)); });
    return true;
  }

  // ---- state ----
  const state = {
    connected: false,
    udpPps: 0,
    meta: {},
    ego: null,
    traffic: [],
    fleet: [],
    stopsLive: [],
    stopsLiveById: new Map(),
    liveLight: null,
    congestion: [],
    alerts: [],
    breadcrumbs: [],
    history: [],
    dwellLog: [],
    events: [],
    audio: null,
    mapVersion: -1,
    mapLoading: false,
    mapData: null,
    // bounding boxes, so we only draw what is visible
    roadBboxes: [],
    railBboxes: [],
    stopStaticById: new Map(),
  };

  // camera, x = east, y = north
  const cam = {
    x: 0,
    y: 0,
    zoom: 1.6, // pixels per meter
    minZoom: 0.03,
    maxZoom: 18.0,
    follow: "ego", // "ego" | null | {type:"fleet", id:...}
    hasInit: false,
  };

  const layers = {
    roads: true,
    congestion: true,
    traffic: true,
    fleet: true,
    stops: true,
    trail: true,
    lights: true,
  };

  let selected = null; // {type: "ego"|"fleet"|"traffic"|"stop"|"light"|"event", id, data}
  let lastDomRenderTs = 0;
  let lastFleetFilterKey = "";

  // page elements
  const canvas = document.getElementById("radar-canvas");
  const ctx = canvas.getContext("2d");
  const gCanvas = document.getElementById("gmeter-canvas");
  const gCtx = gCanvas.getContext("2d");
  const hCanvas = document.getElementById("history-canvas");
  const hCtx = hCanvas.getContext("2d");

  const elConnPill = document.getElementById("conn-pill");
  const elConnText = document.getElementById("conn-text");
  const elMapName = document.getElementById("map-name");
  const elMapStats = document.getElementById("map-stats");
  const elTopDuty = document.getElementById("top-duty");
  const elSimClock = document.getElementById("sim-clock");
  const elAlertsList = document.getElementById("alerts-list");
  const elAlertCount = document.getElementById("alert-count");
  const elFleetCount = document.getElementById("fleet-count");
  const elFleetList = document.getElementById("fleet-list");
  const elLineFilter = document.getElementById("fleet-line-filter");
  const elFleetSort = document.getElementById("fleet-sort");
  const elFleetSearch = document.getElementById("fleet-search");
  const elBtnFollow = document.getElementById("btn-follow");
  const elScaleBar = document.getElementById("scale-bar");
  const elScaleLabel = document.getElementById("scale-label");
  const elCursorCoords = document.getElementById("cursor-coords");
  const elMapTlPill = document.getElementById("map-tl-pill");
  const elTlLamp = document.getElementById("tl-lamp");
  const elTlText = document.getElementById("tl-text");
  const elInsp = document.getElementById("inspector");
  const elInspTag = document.getElementById("insp-tag");
  const elInspTitle = document.getElementById("insp-title");
  const elInspBody = document.getElementById("insp-body");
  const elInspFollow = document.getElementById("insp-follow");
  const elInspRemove = document.getElementById("insp-remove");
  const isHere = ["localhost", "127.0.0.1"].includes(location.hostname);   // other devices may only look
  let removing = null;                                                      // {id, ts, fail} the vehicle we want off the road

  // ---- helpers ----
  // escape text for html
  function escHtml(s) {
    return String(s == null ? "" : s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  // delay as +m:ss
  function fmtDelay(sec) {
    if (sec == null || !Number.isFinite(sec)) return "--";
    const sign = sec < 0 ? "-" : "+";
    const a = Math.round(Math.abs(sec));
    const m = Math.floor(a / 60);
    const s = a % 60;
    return `${sign}${m}:${s < 10 ? "0" : ""}${s}`;
  }

  // css class for a delay
  function delayClass(sec, done) {
    if (done) return "d-idle";
    if (sec == null) return "d-idle";
    if (sec >= 300) return "d-crit";
    if (sec >= 180) return "d-warn";
    return "d-ok";
  }

  // color for a delay
  function delayColor(sec, done) {
    if (done) return "#6b778a";
    if (sec == null) return "#7c8ea6";
    if (sec >= 300) return "#d44d4d";
    if (sec >= 180) return "#d49a38";
    return "#3ca374";
  }

  // color of a traffic light
  function aspectColor(asp) {
    if (asp === "red") return "#d44d4d";
    if (asp === "red_yellow" || asp === "yellow" || asp === "green_yellow") return "#d49a38";
    if (asp === "green") return "#3ca374";
    return "#6b778a";
  }

  // text of a traffic light
  function aspectLabel(asp) {
    const m = {
      red: T("RED"),
      red_yellow: T("RED/YELLOW"),
      yellow: T("YELLOW"),
      green_yellow: T("YELLOW"),
      green: T("GREEN"),
      dark: big(T("Off")),
    };
    return m[asp] || String(asp || "--").toUpperCase();
  }

  // world -> screen
  function worldToScreen(wx, wy) {
    const w = canvas.clientWidth;
    const h = canvas.clientHeight;
    return [
      w * 0.5 + (wx - cam.x) * cam.zoom,
      h * 0.5 - (wy - cam.y) * cam.zoom,
    ];
  }

  // screen -> world
  function screenToWorld(sx, sy) {
    const w = canvas.clientWidth;
    const h = canvas.clientHeight;
    return [
      cam.x + (sx - w * 0.5) / cam.zoom,
      cam.y - (sy - h * 0.5) / cam.zoom,
    ];
  }

  // what the camera follows
  function setFollow(mode) {
    cam.follow = mode;
    elBtnFollow.classList.toggle("active", mode === "ego");
  }

  // zoom out to show the map or the fleet
  function fitMapOrFleet() {
    setFollow(null);
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    const expand = (x, y) => {
      if (x == null || y == null) return;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    };

    if (state.mapData && state.mapData.bounds) {
      const b = state.mapData.bounds;
      minX = b.min_x; minY = b.min_y; maxX = b.max_x; maxY = b.max_y;
    } else {
      if (state.ego) expand(state.ego.x, state.ego.y);
      for (const f of state.fleet) expand(f.x, f.y);
      for (const t of state.traffic) expand(t.x, t.y);
      for (const s of state.stopsLive) expand(s.x, s.y);
    }

    if (!Number.isFinite(minX)) return;
    const dx = Math.max(120, maxX - minX);
    const dy = Math.max(120, maxY - minY);
    cam.x = (minX + maxX) * 0.5;
    cam.y = (minY + maxY) * 0.5;
    const cw = Math.max(200, canvas.clientWidth - 80);
    const ch = Math.max(200, canvas.clientHeight - 80);
    cam.zoom = Math.max(cam.minZoom, Math.min(cam.maxZoom, Math.min(cw / dx, ch / dy)));
  }

  // ---- map loading ----
  async function fetchMapVector() {
    try {
      const res = await fetch("/api/map", { cache: "no-store" });
      if (!res.ok) throw new Error(res.status);
      const data = await res.json();
      state.mapData = data;
      state.mapVersion = data.version != null ? data.version : state.mapVersion;

      // boxes for fast skipping
      const roads = data.roads || [];
      const rb = new Float64Array(roads.length * 4);
      for (let i = 0; i < roads.length; i++) {
        const pts = roads[i].p;
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        for (let j = 0; j < pts.length; j++) {
          const px = pts[j][0], py = pts[j][1];
          if (px < x0) x0 = px;
          if (px > x1) x1 = px;
          if (py < y0) y0 = py;
          if (py > y1) y1 = py;
        }
        const o = i * 4;
        rb[o] = x0; rb[o + 1] = y0; rb[o + 2] = x1; rb[o + 3] = y1;
      }
      state.roadBboxes = rb;

      const rails = data.rails || [];
      const rlb = new Float64Array(rails.length * 4);
      for (let i = 0; i < rails.length; i++) {
        const pts = rails[i];
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        for (let j = 0; j < pts.length; j++) {
          const px = pts[j][0], py = pts[j][1];
          if (px < x0) x0 = px;
          if (px > x1) x1 = px;
          if (py < y0) y0 = py;
          if (py > y1) y1 = py;
        }
        const o = i * 4;
        rlb[o] = x0; rlb[o + 1] = y0; rlb[o + 2] = x1; rlb[o + 3] = y1;
      }
      state.railBboxes = rlb;

      state.stopStaticById.clear();
      for (const s of (data.stops || [])) {
        state.stopStaticById.set(s.id, s);
      }

      if (!cam.hasInit && data.bounds && !state.ego) {
        fitMapOrFleet();
        cam.hasInit = true;
      }
      updateMapHeader();
    } catch (_err) {
      setTimeout(() => { state.mapVersion = -1; }, 2000); // the next state loads it again
    }
  }

  function updateMapHeader() {
    const md = state.mapData;
    const mname = (md && md.map_friendly) || (state.meta && (state.meta.map_friendly || state.meta.map_name)) || T("Waiting for the map...");
    elMapName.textContent = state.mapLoading ? T("{name} (scanning...)", { name: mname }) : mname;
    if (md && md.stats && md.status === "ready") {
      const s = md.stats;
      elMapStats.textContent = T("{roads} roads · {stops} stops · {lights} lights", s);
    } else if (md && md.status === "radar_only") {
      elMapStats.textContent = T("Radar mode (no road data)");
    } else {
      elMapStats.textContent = "--";
    }
  }

  // ---- live connection, reconnects by itself ----
  // put new data into the state
  function applySnapshot(d) {
    if (setLang(d.lang)) {
      lastFleetFilterKey = lastAudioFeedKey = null;
      if (state.audio) renderAudioPanel();
    }
    state.connected = !!d.connected;
    state.udpPps = d.udp_pps || 0;
    if (d.meta) state.meta = d.meta;
    // stops of our trip: id -> place in the trip
    const own = (state.meta && state.meta.trip_stops) || [];
    if (own.join() !== state.tripKey) {
      state.tripKey = own.join();
      state.tripStops = new Map(own.map((id, i) => [id, i]));
    }
    if (d.ego !== undefined) state.ego = d.ego;
    if (d.traffic !== undefined) state.traffic = d.traffic;
    if (d.fleet !== undefined) state.fleet = d.fleet;
    if (d.live_light !== undefined) state.liveLight = d.live_light;
    if (d.congestion !== undefined) state.congestion = d.congestion;
    if (d.alerts !== undefined) state.alerts = d.alerts;
    if (d.server_ts !== undefined) state.serverTs = d.server_ts;
    checkRemoved(d.removed);

    if (d.stops !== undefined) {
      state.stopsLive = d.stops;
      state.stopsLiveById.clear();
      for (const s of d.stops) state.stopsLiveById.set(s.id, s);
    }
    if (d.breadcrumbs !== undefined) state.breadcrumbs = d.breadcrumbs;
    if (d.history !== undefined) state.history = d.history;
    if (d.dwell_log !== undefined) state.dwellLog = d.dwell_log;
    if (d.events !== undefined) state.events = d.events;
    if (d.audio !== undefined) {
      state.audio = d.audio;
      renderAudioPanel();
    }

    state.mapLoading = !!d.map_loading;
    if (d.map_version != null && d.map_version !== state.mapVersion) {
      state.mapVersion = d.map_version;
      fetchMapVector();
    }

    if (!cam.hasInit && state.ego && state.ego.x != null) {
      cam.x = state.ego.x;
      cam.y = state.ego.y;
      cam.zoom = 1.6;
      cam.hasInit = true;
    }

    const now = performance.now();
    if (now - lastDomRenderTs >= 180) {
      lastDomRenderTs = now;
      updateDomPanels();
    }
  }

  function connectSSE() {
    const es = new EventSource("/api/stream");
    es.addEventListener("state", (ev) => {
      try {
        applySnapshot(JSON.parse(ev.data));
      } catch (_e) {}
    });
    es.addEventListener("map_ready", () => {
      fetchMapVector();
    });
    es.onopen = () => {
      state.mapVersion = -1; // could be a new server with another map
    };
    es.onerror = () => {
      state.connected = false;
      updateConnBadge();
    };
  }

  // ---- lists and texts, about 5 times per second ----
  function updateConnBadge() {
    if (state.connected) {
      elConnPill.className = "pill pill-live";
      elConnText.textContent = T("LIVE · {n}/s", { n: state.udpPps });
    } else {
      elConnPill.className = "pill pill-off";
      elConnText.textContent = T("WAITING");
    }
  }

  // refresh the panels
  function updateDomPanels() {
    updateConnBadge();
    updateMapHeader();

    const ego = state.ego;
    const meta = state.meta || {};
    elSimClock.textContent = (ego && ego.clock) ? ego.clock : "--:--:--";

    // trip
    const line = (ego && ego.line) || meta.line;
    const term = (ego && ego.terminus) || meta.terminus;
    if (line) {
      elTopDuty.textContent = `${T("Line {x}", { x: line })}${term ? " → " + term : ""}`;
    } else {
      elTopDuty.textContent = T("Free drive");
    }

    // traffic light ahead
    const ll = state.liveLight;
    if (ll && ll.aspect && layers.lights) {
      elMapTlPill.classList.remove("hidden");
      elTlLamp.style.background = aspectColor(ll.aspect);
      const chgTxt = ll.chg != null ? ` · ${ll.chg.toFixed(0)}s` : "";
      const distTxt = ll.dist != null ? ` · ${Math.round(ll.dist)}m` : "";
      elTlText.textContent = T("LIGHT: {x}", { x: aspectLabel(ll.aspect) }) + chgTxt + distTxt;
    } else {
      elMapTlPill.classList.add("hidden");
    }

    // alerts
    elAlertCount.textContent = String(state.alerts.length);
    if (state.alerts.length === 0) {
      elAlertsList.innerHTML = `<div class="empty-msg">${T("No bunching or critical delay")}</div>`;
    } else {
      let html = "";
      for (let i = 0; i < state.alerts.length; i++) {
        const a = state.alerts[i];
        const tag = a.kind === "bunching" ? T("BUNCHING") : (a.kind === "crowd" ? T("CROWDED") : T("DELAY"));
        html += `<div class="alert-item ${a.sev === "crit" ? "crit" : ""}" data-ax="${a.x ?? ""}" data-ay="${a.y ?? ""}" data-bid="${a.bus_id ?? ""}" data-sid="${a.stop_id ?? ""}">
          <span class="alert-badge">${tag}</span>
          <span>${escHtml(a.msg)}</span>
        </div>`;
      }
      elAlertsList.innerHTML = html;
    }

    // line filter
    const linesSet = new Set();
    for (const b of state.fleet) {
      if (b.ln != null && b.ln !== "") linesSet.add(String(b.ln));
    }
    const sortedLines = Array.from(linesSet).sort((a, b) => a.localeCompare(b, undefined, { numeric: true }));
    const fKey = sortedLines.join("|");
    if (fKey !== lastFleetFilterKey) {
      lastFleetFilterKey = fKey;
      const curVal = elLineFilter.value;
      let opts = `<option value="">${T("All lines")}</option>`;
      for (const ln of sortedLines) {
        opts += `<option value="${escHtml(ln)}">${escHtml(T("Line {x}", { x: ln }))}</option>`;
      }
      elLineFilter.innerHTML = opts;
      elLineFilter.value = sortedLines.includes(curVal) ? curVal : "";
    }

    renderFleetList();
    renderEgoCard();
    renderEventsAndDwell();
    renderInspector();
  }

  // fleet list
  function renderFleetList() {
    const lineFilter = elLineFilter.value;
    const sortBy = elFleetSort.value;
    const q = (elFleetSearch.value || "").trim().toLowerCase();

    let rows = state.fleet.filter((b) => {
      if (lineFilter && String(b.ln || "") !== lineFilter) return false;
      if (q) {
        const hay = `${b.ln || ""} ${b.num || ""} ${b.term || ""} ${b.id}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });

    if (sortBy === "delay") {
      rows.sort((a, b) => (b.del ?? -9999) - (a.del ?? -9999));
    } else if (sortBy === "line") {
      rows.sort((a, b) => String(a.ln || "").localeCompare(String(b.ln || ""), undefined, { numeric: true }));
    } else if (sortBy === "speed") {
      rows.sort((a, b) => (b.v ?? 0) - (a.v ?? 0));
    }

    elFleetCount.textContent = `${rows.length}/${state.fleet.length}`;
    if (rows.length === 0) {
      elFleetList.innerHTML = `<div class="empty-msg">${T("No fleet buses to show")}</div>`;
      return;
    }

    let html = "";
    for (const b of rows) {
      const isSel = selected && selected.type === "fleet" && selected.id === b.id;
      const dc = delayClass(b.del, b.done);
      const subParts = [];
      if (b.num) subParts.push(`#${b.num}`);
      if (b.tr) subParts.push(T("Tour {x}", { x: b.tr }));
      if (b.at) subParts.push(big(T("At the stop")));
      if (b.done) subParts.push(T("DONE"));
      html += `<div class="fleet-row ${isSel ? "selected" : ""}" data-fid="${b.id}">
        <div class="line-tag">${escHtml(b.ln || "--")}</div>
        <div class="fleet-mid">
          <div class="fleet-term">${escHtml(b.term || "--")}</div>
          <div class="fleet-sub mono">${escHtml(subParts.join(" · ") || "ID " + b.id)}</div>
        </div>
        <div class="fleet-right">
          <span class="delay-chip ${dc}">${fmtDelay(b.del)}</span>
          <span class="fleet-spd mono">${(b.v != null ? b.v.toFixed(0) : "0")} km/h</span>
        </div>
      </div>`;
    }
    elFleetList.innerHTML = html;
  }

  // our bus
  function renderEgoCard() {
    const ego = state.ego;
    const meta = state.meta || {};
    document.getElementById("ego-bus-name").textContent = (meta.bus_name || T("YOUR BUS")).toUpperCase();
    document.getElementById("ego-bus-num").textContent = meta.bus_num ? `#${meta.bus_num}` : (meta.trailers ? T("JOINT {x}", { x: meta.trailers }) : "SOLO");

    if (!ego) return;

    document.getElementById("ego-speed").textContent = (ego.spd != null ? Math.abs(ego.spd).toFixed(1) : "0.0");

    const elLim = document.getElementById("ego-spdlim");
    if (ego.spd_lim != null && ego.spd_lim > 0) {
      elLim.classList.remove("hidden");
      elLim.textContent = String(ego.spd_lim);
    } else {
      elLim.classList.add("hidden");
    }

    const elDel = document.getElementById("ego-delay");
    elDel.textContent = fmtDelay(ego.delay);
    elDel.className = "delay-pill mono " + delayClass(ego.delay, false);

    document.getElementById("ego-asr").classList.toggle("hidden", !ego.asr);
    document.getElementById("ego-doors").classList.toggle("hidden", !ego.doors);

    const thrPct = Math.round(Math.max(0, Math.min(1, ego.thr || 0)) * 100);
    const brkPct = Math.round(Math.max(0, Math.min(1, ego.brk || 0)) * 100);
    document.getElementById("bar-thr").style.width = `${thrPct}%`;
    document.getElementById("val-thr").textContent = `${thrPct}%`;
    document.getElementById("bar-brk").style.width = `${brkPct}%`;
    document.getElementById("val-brk").textContent = `${brkPct}%`;

    // bend angle
    const elArtic = document.getElementById("m-artic");
    if (ego.artic && ego.artic.length > 0) {
      elArtic.textContent = ego.artic.map((a) => `${a > 0 ? "+" : ""}${a.toFixed(1)}°`).join(" / ");
    } else if (meta.trailers > 0) {
      elArtic.textContent = `${(ego.artic_max || 0).toFixed(1)}°`;
    } else {
      elArtic.textContent = "Solo";
    }

    // weight
    document.getElementById("m-mass").textContent = ego.mass != null ? `${(ego.mass / 1000).toFixed(2)} t` : "--";
    // steering
    document.getElementById("m-steer").textContent = ego.steer != null ? `${ego.steer > 0 ? "+" : ""}${ego.steer.toFixed(1)}°` : "0.0°";
    // passengers and damage
    const paxStr = ego.pax != null ? people(ego.pax) : "--";
    const dmgStr = ego.crashes > 0 ? ` · ${ego.crashes} (${(ego.impact_kj || 0).toFixed(0)}kJ)` : ` · ${T("0 crashes")}`;
    document.getElementById("m-pax").textContent = paxStr + dmgStr;

    // next stop
    document.getElementById("m-next-stop").textContent = ego.next_stop || T("No active trip");
    document.getElementById("m-next-dist").textContent = ego.next_dist != null ? `${Math.round(ego.next_dist)} m` : "--";

    drawGMeter(ego.ax || 0, ego.ay || 0);
    drawHistoryChart();
  }

  // g-force meter
  function drawGMeter(ax, ay) {
    const w = gCanvas.width;
    const h = gCanvas.height;
    const cx = w * 0.5;
    const cy = h * 0.5;
    const maxR = w * 0.43;
    const maxG = 0.65;

    gCtx.clearRect(0, 0, w, h);

    // rings at 0.25 g and 0.5 g
    gCtx.strokeStyle = "#242e3d";
    gCtx.lineWidth = 1;
    for (const g of [0.25, 0.50]) {
      const r = (g / maxG) * maxR;
      gCtx.beginPath();
      gCtx.arc(cx, cy, r, 0, Math.PI * 2);
      gCtx.stroke();
    }
    gCtx.strokeStyle = "#2d394b";
    gCtx.beginPath();
    gCtx.arc(cx, cy, maxR, 0, Math.PI * 2);
    gCtx.stroke();

    // cross lines
    gCtx.strokeStyle = "#212a38";
    gCtx.beginPath();
    gCtx.moveTo(cx - maxR, cy); gCtx.lineTo(cx + maxR, cy);
    gCtx.moveTo(cx, cy - maxR); gCtx.lineTo(cx, cy + maxR);
    gCtx.stroke();

    // dot: right = +x, braking goes down
    const gx = ax / G_ACCEL;
    const gy = ay / G_ACCEL;
    const mag = Math.hypot(gx, gy);
    const scale = Math.min(1.0, mag / maxG);
    const ang = Math.atan2(-gy, gx);
    const px = cx + Math.cos(ang) * scale * maxR;
    const py = cy + Math.sin(ang) * scale * maxR;

    const col = mag >= 0.42 ? "#d44d4d" : (mag >= 0.28 ? "#d49a38" : "#4d93d6");
    gCtx.strokeStyle = col;
    gCtx.lineWidth = 1.6;
    gCtx.beginPath();
    gCtx.moveTo(cx, cy);
    gCtx.lineTo(px, py);
    gCtx.stroke();

    gCtx.fillStyle = col;
    gCtx.beginPath();
    gCtx.arc(px, py, 4.2, 0, Math.PI * 2);
    gCtx.fill();

    document.getElementById("gmeter-readout").textContent = `${mag.toFixed(2)}G · ${ay.toFixed(1)}m/s²`;
  }

  // speed and delay chart
  function drawHistoryChart() {
    const w = hCanvas.width;
    const h = hCanvas.height;
    hCtx.clearRect(0, 0, w, h);

    // grid
    hCtx.strokeStyle = "#212936";
    hCtx.lineWidth = 1;
    for (let i = 1; i <= 3; i++) {
      const y = (h * i) / 4;
      hCtx.beginPath();
      hCtx.moveTo(0, y);
      hCtx.lineTo(w, y);
      hCtx.stroke();
    }

    const hist = state.history;
    if (!hist || hist.length < 2) return;
    const n = hist.length;

    // speed, 0..90 km/h
    hCtx.strokeStyle = "#4d93d6";
    hCtx.lineWidth = 1.5;
    hCtx.beginPath();
    for (let i = 0; i < n; i++) {
      const x = (i / (n - 1)) * w;
      const spd = Math.max(0, Math.min(90, Math.abs(hist[i].spd || 0)));
      const y = h - 4 - (spd / 90) * (h - 8);
      if (i === 0) hCtx.moveTo(x, y); else hCtx.lineTo(x, y);
    }
    hCtx.stroke();

    // delay, -120..+360 s
    let hasDel = false;
    hCtx.strokeStyle = "#d49a38";
    hCtx.lineWidth = 1.3;
    hCtx.beginPath();
    for (let i = 0; i < n; i++) {
      const dv = hist[i].del;
      if (dv == null) continue;
      const x = (i / (n - 1)) * w;
      const cl = Math.max(-120, Math.min(360, dv));
      const y = h - 4 - ((cl + 120) / 480) * (h - 8);
      if (!hasDel) { hCtx.moveTo(x, y); hasDel = true; } else { hCtx.lineTo(x, y); }
    }
    if (hasDel) hCtx.stroke();
  }

  // event list and stop times
  function renderEventsAndDwell() {
    document.getElementById("ev-count").textContent = String(state.events.length);
    const elEv = document.getElementById("events-list");
    if (state.events.length === 0) {
      elEv.innerHTML = `<div class="empty-msg">${T("No events yet")}</div>`;
    } else {
      let html = "";
      for (const e of state.events) {
        const hasPos = e.x != null && e.y != null;
        const radioTag = e.radio ? '<span class="ev-radio-badge">' + T("RADIO") + '</span>' : "";
        html += `<div class="ev-item ${e.sev || "info"} ${hasPos ? "clickable" : ""}" data-ex="${e.x ?? ""}" data-ey="${e.y ?? ""}">
          <span class="ev-time mono">${escHtml(e.clock || "--")}</span>
          <span class="ev-msg">${radioTag}${escHtml(e.msg)}</span>
        </div>`;
      }
      elEv.innerHTML = html;
    }

    // stop times
    const tbody = document.getElementById("dwell-tbody");
    const dw = state.dwellLog;
    if (dw.length === 0) {
      document.getElementById("dw-avg").textContent = "--";
      tbody.innerHTML = `<tr><td colspan="4" class="empty-msg">${T("Waiting for a departure...")}</td></tr>`;
    } else {
      let sum = 0, cnt = 0;
      let html = "";
      for (const r of dw) {
        if (r.dwell != null) { sum += r.dwell; cnt++; }
        const dc = delayClass(r.del, false);
        html += `<tr>
          <td>${escHtml(r.clock)}</td>
          <td title="${escHtml(r.stop)}">${escHtml(r.stop)}</td>
          <td>${r.dwell != null ? r.dwell.toFixed(1) + "s" : "--"}</td>
          <td><span class="delay-chip ${dc}">${fmtDelay(r.del)}</span></td>
        </tr>`;
      }
      document.getElementById("dw-avg").textContent = cnt > 0 ? `Ø${(sum / cnt).toFixed(0)}s` : `${dw.length}`;
      tbody.innerHTML = html;
    }
  }

  // popup with details
  function renderInspector() {
    if (!selected) {
      elInsp.classList.add("hidden");
      return;
    }
    let rows = [];
    let tag = "";
    let title = "";
    let canFollow = false;

    if (selected.type === "ego" && state.ego) {
      const e = state.ego;
      tag = T("YOUR BUS");
      title = (state.meta && state.meta.bus_name) || "--";
      canFollow = true;
      rows = [
        [T("Line / destination"), `${e.line || T("Free drive")}${e.terminus ? " · " + e.terminus : ""}`],
        [T("Speed"), `${(e.spd || 0).toFixed(1)} km/h`],
        [T("Delay"), fmtDelay(e.delay)],
        [T("Weight / passengers"), `${e.mass ? (e.mass / 1000).toFixed(2) + " t" : "--"} / ${e.pax ?? "--"}`],
        [T("Joint"), e.artic ? e.artic.map((a) => a.toFixed(1) + "°").join(" / ") : "Solo"],
        [T("Coordinates"), `${e.x?.toFixed(1)}, ${e.y?.toFixed(1)}`],
      ];
    } else if (selected.type === "fleet") {
      const b = state.fleet.find((x) => x.id === selected.id);
      if (!b) { selected = null; elInsp.classList.add("hidden"); return; }
      tag = T("FLEET · LINE {x}", { x: b.ln || "?" });
      title = T("Bus #{x}", { x: b.num || b.id });
      canFollow = true;
      rows = [
        [T("Target"), b.term || "--"],
        [T("Tour / trip"), `${b.tr ?? "--"} / ${b.tp ?? "--"}`],
        [T("Delay"), fmtDelay(b.del)],
        [T("Speed / heading"), `${(b.v || 0).toFixed(1)} km/h · ${(b.h || 0).toFixed(0)}°`],
        [T("State"), b.done ? T("DONE") : (b.at ? T("At the stop") : T("Driving"))],
        [T("Coordinates"), `${b.x.toFixed(1)}, ${b.y.toFixed(1)}`],
      ];
    } else if (selected.type === "traffic") {
      const v = state.traffic.find((x) => x.id === selected.id);
      if (!v) { selected = null; elInsp.classList.add("hidden"); return; }
      tag = `AI · ${String(v.k || T("VEHICLE")).toUpperCase()}`;
      title = v.ln ? `${T("AI line {x}", { x: v.ln })} (#${v.id})` : T("AI vehicle #{x}", { x: v.id });
      rows = [
        [T("Speed / heading"), `${(v.v || 0).toFixed(1)} km/h · ${(v.h || 0).toFixed(0)}°`],
        [T("Brake / indicator"), `${v.b ? T("BRAKING") : T("No")} · ${v.i || T("Off")}`],
        [T("State"), v.g ? T("Standing for a long time") : (v.wf || T("Driving"))],
        [T("Size"), v.w && v.l ? `${v.w.toFixed(2)}m × ${v.l.toFixed(2)}m` : "--"],
        [T("Coordinates"), `${v.x.toFixed(1)}, ${v.y.toFixed(1)}`],
      ];
    } else if (selected.type === "stop") {
      const stLive = state.stopsLiveById.get(selected.id);
      const stStat = state.stopStaticById.get(selected.id);
      const s = stLive || stStat || selected.data;
      if (!s) { selected = null; elInsp.classList.add("hidden"); return; }
      tag = big(T("Stop"));
      title = s.n || T("Stop #{x}", { x: s.id });
      rows = [
        [T("Stop ID"), `#${s.id}`],
        [T("Waiting passengers"), stLive ? people(stLive.w) : T("Out of range")],
        [T("Lines"), (stStat && stStat.lines && stStat.lines.length) ? stStat.lines.join(", ") : "--"],
        [T("Coordinates"), `${s.x.toFixed(1)}, ${s.y.toFixed(1)}`],
      ];
    } else if (selected.type === "light") {
      const lt = selected.data;
      tag = T("TRAFFIC LIGHT");
      title = lt.id ? T("Junction with lights #{x}", { x: lt.id }) : T("Active traffic light");
      const isLive = state.liveLight && (state.liveLight.id === lt.id || lt.isLiveOnly);
      rows = [
        [T("Live state"), isLive ? aspectLabel(state.liveLight.aspect) : T("Static junction (out of range)")],
        [T("Time left"), isLive && state.liveLight.chg != null ? `${state.liveLight.chg.toFixed(1)} s` : "--"],
        [T("Distance"), isLive && state.liveLight.dist != null ? `${Math.round(state.liveLight.dist)} m` : "--"],
        [T("Number of poles"), lt.poles ? `${lt.poles}` : "1"],
        [T("Coordinates"), `${lt.x.toFixed(1)}, ${lt.y.toFixed(1)}`],
      ];
    }

    elInsp.classList.remove("hidden");
    elInspTag.textContent = tag;
    elInspTitle.textContent = title;
    elInspFollow.classList.toggle("hidden", !canFollow);
    const isCar = selected.type === "traffic" || selected.type === "fleet";
    const mine = removing && isCar && removing.id === selected.id ? removing : null;
    elInspRemove.classList.toggle("hidden", !isCar || !isHere);
    elInspRemove.disabled = !!mine && !mine.fail;
    elInspBody.innerHTML = rows.map(([k, v]) => `<span class="insp-k">${escHtml(k)}</span><span class="insp-v">${escHtml(v)}</span>`).join("")
      + (mine ? `<span class="insp-note">${escHtml(mine.fail || T("Removing..."))}</span>` : "");
  }

  // take the selected vehicle off the road. the game answers a second later
  async function removeSelected() {
    if (!isHere || !selected || (selected.type !== "traffic" && selected.type !== "fleet")) return;
    if (removing && !removing.fail) return;
    const mine = removing = { id: selected.id, ts: state.serverTs || 0, fail: null };
    renderInspector();
    try {
      const res = await fetch("/api/traffic/remove", {
        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ id: mine.id }),
      });
      if (!(await res.json()).ok) mine.fail = T("Could not be removed");
    } catch (_e) {
      mine.fail = T("Could not be removed");
    }
    setTimeout(() => {
      if (removing === mine && !mine.fail) { mine.fail = T("No answer from the game"); renderInspector(); }
    }, 5000);
    renderInspector();
  }

  function checkRemoved(list) {
    if (!removing || removing.fail) return;
    const r = (list || []).find((x) => x.id === removing.id && x.ts >= removing.ts);
    if (!r) return;
    if (r.ok) {
      if (selected && selected.id === removing.id) {
        selected = null;
        if (cam.follow && typeof cam.follow === "object") setFollow(null);
      }
      removing = null;
    } else {
      removing.fail = T("Could not be removed");
    }
    renderInspector();
  }

  // ---- canvas drawing, 60 fps ----
  // fit the canvas to the window
  function resizeCanvas() {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = canvas.clientWidth;
    const h = canvas.clientHeight;
    if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
      canvas.width = Math.round(w * dpr);
      canvas.height = Math.round(h * dpr);
    }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }

  // scale bar
  function updateScaleBar() {
    const targetPx = 70;
    const rawM = targetPx / cam.zoom;
    const steps = [5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000];
    let nice = steps[steps.length - 1];
    for (const s of steps) {
      if (s >= rawM) { nice = s; break; }
    }
    const px = Math.max(24, Math.min(130, nice * cam.zoom));
    elScaleBar.style.width = `${Math.round(px)}px`;
    elScaleLabel.textContent = nice >= 1000 ? `${(nice / 1000).toFixed(nice % 1000 ? 1 : 0)} km` : `${nice} m`;
  }

  // draw one frame
  function renderFrame() {
    resizeCanvas();
    const w = canvas.clientWidth;
    const h = canvas.clientHeight;

    // smooth camera
    if (cam.follow === "ego" && state.ego && state.ego.x != null) {
      cam.x += (state.ego.x - cam.x) * 0.22;
      cam.y += (state.ego.y - cam.y) * 0.22;
    } else if (cam.follow && typeof cam.follow === "object" && cam.follow.type === "fleet") {
      const fb = state.fleet.find((b) => b.id === cam.follow.id);
      if (fb) {
        cam.x += (fb.x - cam.x) * 0.20;
        cam.y += (fb.y - cam.y) * 0.20;
      }
    }

    // visible world area
    const halfW = (w * 0.5) / cam.zoom + 30;
    const halfH = (h * 0.5) / cam.zoom + 30;
    const vMinX = cam.x - halfW;
    const vMaxX = cam.x + halfW;
    const vMinY = cam.y - halfH;
    const vMaxY = cam.y + halfH;

    // background
    ctx.fillStyle = "#0c0f14";
    ctx.fillRect(0, 0, w, h);

    // line numbers of the buses are the most important texts, they get their place first
    taken.length = 0;
    busTags.clear();
    if (layers.fleet) reserveBusTags(vMinX, vMaxX, vMinY, vMaxY);

    // 1. grid
    drawGrid(w, h, vMinX, vMaxX, vMinY, vMaxY);

    // 2. roads and rails
    if (layers.roads && state.mapData) {
      drawVectorRoads(vMinX, vMaxX, vMinY, vMaxY);
    }

    // 3. traffic
    if (layers.congestion && state.congestion.length > 0) {
      drawCongestion(vMinX, vMaxX, vMinY, vMaxY);
    }

    // 4. stops
    if (layers.stops) {
      drawStops(vMinX, vMaxX, vMinY, vMaxY);
    }

    // 5. traffic lights
    if (layers.lights) {
      drawTrafficLights(vMinX, vMaxX, vMinY, vMaxY);
    }

    // 6. trail and events
    if (layers.trail) {
      drawTrailAndEvents(vMinX, vMaxX, vMinY, vMaxY);
    }

    // 7. ai traffic close to us
    if (layers.traffic && state.traffic.length > 0) {
      drawAiTraffic(vMinX, vMaxX, vMinY, vMaxY);
    }

    // 8. fleet and bunching
    if (layers.fleet && state.fleet.length > 0) {
      drawFleet(vMinX, vMaxX, vMinY, vMaxY);
    }

    // 9. our bus, always on top
    if (state.ego && state.ego.x != null) {
      drawEgoBus(state.ego);
    }

    updateScaleBar();
    requestAnimationFrame(renderFrame);
  }

  function drawGrid(w, h, vMinX, vMaxX, vMinY, vMaxY) {
    let step = 50;
    if (cam.zoom < 0.08) step = 2000;
    else if (cam.zoom < 0.20) step = 1000;
    else if (cam.zoom < 0.45) step = 500;
    else if (cam.zoom < 1.1) step = 200;
    else if (cam.zoom < 2.5) step = 100;

    ctx.strokeStyle = "#141922";
    ctx.lineWidth = 1;
    ctx.beginPath();
    const sx0 = Math.floor(vMinX / step) * step;
    for (let x = sx0; x <= vMaxX; x += step) {
      const [px] = worldToScreen(x, 0);
      ctx.moveTo(px, 0);
      ctx.lineTo(px, h);
    }
    const sy0 = Math.floor(vMinY / step) * step;
    for (let y = sy0; y <= vMaxY; y += step) {
      const [, py] = worldToScreen(0, y);
      ctx.moveTo(0, py);
      ctx.lineTo(w, py);
    }
    ctx.stroke();
  }

  function drawVectorRoads(vMinX, vMaxX, vMinY, vMaxY) {
    const roads = state.mapData.roads || [];
    const rb = state.roadBboxes;
    const z = cam.zoom;
    const cw = canvas.clientWidth * 0.5;
    const ch = canvas.clientHeight * 0.5;

    ctx.lineCap = "round";
    ctx.lineJoin = "round";

    // roads
    ctx.strokeStyle = "#263142";
    ctx.lineWidth = Math.max(1.2, Math.min(14, 7.2 * z));
    ctx.beginPath();
    for (let i = 0; i < roads.length; i++) {
      if (roads[i].i === 1) continue;
      const o = i * 4;
      if (rb[o + 2] < vMinX || rb[o] > vMaxX || rb[o + 3] < vMinY || rb[o + 1] > vMaxY) continue;
      const pts = roads[i].p;
      ctx.moveTo(cw + (pts[0][0] - cam.x) * z, ch - (pts[0][1] - cam.y) * z);
      for (let j = 1; j < pts.length; j++) {
        ctx.lineTo(cw + (pts[j][0] - cam.x) * z, ch - (pts[j][1] - cam.y) * z);
      }
    }
    ctx.stroke();

    // center lines when zoomed in
    if (z >= 1.2) {
      ctx.strokeStyle = "#314056";
      ctx.lineWidth = 1;
      ctx.stroke();
    }

    // invisible paths, weaker
    if (z >= 0.25) {
      ctx.strokeStyle = "#1c2431";
      ctx.lineWidth = Math.max(1.0, Math.min(6, 3.6 * z));
      ctx.beginPath();
      for (let i = 0; i < roads.length; i++) {
        if (roads[i].i !== 1) continue;
        const o = i * 4;
        if (rb[o + 2] < vMinX || rb[o] > vMaxX || rb[o + 3] < vMinY || rb[o + 1] > vMaxY) continue;
        const pts = roads[i].p;
        ctx.moveTo(cw + (pts[0][0] - cam.x) * z, ch - (pts[0][1] - cam.y) * z);
        for (let j = 1; j < pts.length; j++) {
          ctx.lineTo(cw + (pts[j][0] - cam.x) * z, ch - (pts[j][1] - cam.y) * z);
        }
      }
      ctx.stroke();
    }

    // rails
    const rails = state.mapData.rails || [];
    const rlb = state.railBboxes;
    if (rails.length > 0) {
      ctx.save();
      ctx.strokeStyle = "#4c5a6e";
      ctx.lineWidth = Math.max(1.0, Math.min(3.5, 2.0 * z));
      ctx.setLineDash([5, 4]);
      ctx.beginPath();
      for (let i = 0; i < rails.length; i++) {
        const o = i * 4;
        if (rlb[o + 2] < vMinX || rlb[o] > vMaxX || rlb[o + 3] < vMinY || rlb[o + 1] > vMaxY) continue;
        const pts = rails[i];
        ctx.moveTo(cw + (pts[0][0] - cam.x) * z, ch - (pts[0][1] - cam.y) * z);
        for (let j = 1; j < pts.length; j++) {
          ctx.lineTo(cw + (pts[j][0] - cam.x) * z, ch - (pts[j][1] - cam.y) * z);
        }
      }
      ctx.stroke();
      ctx.restore();
    }
  }

  function drawCongestion(vMinX, vMaxX, vMinY, vMaxY) {
    const z = cam.zoom;
    const r = Math.max(7, Math.min(32, 22 * z));
    for (const c of state.congestion) {
      if (c.x < vMinX || c.x > vMaxX || c.y < vMinY || c.y > vMaxY) continue;
      const [sx, sy] = worldToScreen(c.x, c.y);
      ctx.fillStyle = c.l === 2 ? "rgba(212, 77, 77, 0.24)"
        : (c.l === 1 ? "rgba(212, 154, 56, 0.20)" : "rgba(60, 163, 116, 0.14)");
      ctx.beginPath();
      ctx.arc(sx, sy, r, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = c.l === 2 ? "rgba(212, 77, 77, 0.55)"
        : (c.l === 1 ? "rgba(212, 154, 56, 0.45)" : "rgba(60, 163, 116, 0.32)");
      ctx.lineWidth = 1;
      ctx.stroke();
    }
  }

  function drawStops(vMinX, vMaxX, vMinY, vMaxY) {
    const z = cam.zoom;
    stopLabels.length = 0;
    // often several stops lie at one place, those of our trip come last so nothing covers them
    const ours = [];
    const put = (x, y, n, w, id) => {
      if (state.tripStops && state.tripStops.has(id)) ours.push([x, y, n, w, id, z]);
      else drawSingleStop(x, y, n, w, id, z);
    };

    // stops from the map
    const staticStops = (state.mapData && state.mapData.stops) || [];
    for (const s of staticStops) {
      const live = state.stopsLiveById.get(s.id);
      if (live) continue; // drawn below, the game knows its place best
      if (s.x < vMinX || s.x > vMaxX || s.y < vMinY || s.y > vMaxY) continue;
      put(s.x, s.y, s.n, 0, s.id);
    }

    // live stops, also those of a chrono event the map files do not show
    for (const s of state.stopsLive) {
      if (s.x < vMinX || s.x > vMaxX || s.y < vMinY || s.y > vMaxY) continue;
      put(s.x, s.y, s.n, s.w, s.id);
    }
    for (const o of ours) drawSingleStop(...o);
    drawStopLabels();
  }

  // names that would lie on top of each other are left out, busy stops first
  const stopLabels = [];
  function drawStopLabels() {
    stopLabels.sort((a, b) => b.rank - a.rank);
    for (const l of stopLabels) {
      if (l.n > 0) {
        ctx.font = "700 10px Consolas, monospace";
        if (!takePlace(l.x, l.y - 9, ctx.measureText(`${l.n}`).width, 11)) continue;
        ctx.fillStyle = l.n >= 12 ? "#f08c8c" : "#e8be74";
        ctx.fillText(`${l.n}`, l.x, l.y);
      }
      if (!l.name) continue;
      const x = l.x + (l.n > 0 ? 14 : 1);
      ctx.font = "500 10px 'Segoe UI', sans-serif";
      if (!takePlace(x, l.y - 9, ctx.measureText(l.name).width, 11)) continue;
      ctx.fillStyle = "#95a5bc";
      ctx.fillText(l.name, x, l.y);
    }
  }

  // places on the screen that already have a text in this frame. false = no room
  const taken = [];
  function takePlace(x, y, w, h) {
    if (taken.some((u) => x < u.r && u.x < x + w && y < u.b && u.y < y + h)) return false;
    taken.push({ x, y, r: x + w, b: y + h });
    return true;
  }

  function drawSingleStop(wx, wy, name, waiting, id, z) {
    const [sx, sy] = worldToScreen(wx, wy);

    // ring when people are waiting
    if (waiting > 0) {
      const ringR = Math.min(28, 7 + Math.sqrt(waiting) * 3.4);
      const isHeavy = waiting >= 12;
      ctx.fillStyle = isHeavy ? "rgba(212, 77, 77, 0.22)" : "rgba(212, 154, 56, 0.18)";
      ctx.strokeStyle = isHeavy ? "#d44d4d" : "#d49a38";
      ctx.lineWidth = 1.2;
      ctx.beginPath();
      ctx.arc(sx, sy, ringR, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    }

    // stop square
    const isSel = selected && selected.type === "stop" && selected.id === id;
    const sz = (isSel ? 5.5 : (z >= 0.8 ? 4 : 2.8)) + (state.tripStops && state.tripStops.has(id) ? 1 : 0);
    // green: on our trip, dark green: already behind us
    const at = state.tripStops && state.tripStops.get(id);
    const next = state.ego && state.tripStops ? state.tripStops.get(state.ego.next_id) : undefined;
    const ours = at === undefined ? null : next !== undefined && at < next ? "#2f7a50" : "#4fe08a";
    ctx.fillStyle = ours || (waiting > 0 ? "#d49a38" : "#5e7491");
    ctx.strokeStyle = isSel ? "#ffffff" : "#0c0f14";
    ctx.lineWidth = isSel ? 1.8 : 1;
    ctx.beginPath();
    ctx.rect(sx - sz, sy - sz, sz * 2, sz * 2);
    ctx.fill();
    ctx.stroke();

    // waiting people and name
    const named = name && (z >= 1.15 || isSel || (waiting >= 6 && z >= 0.55));
    const n = waiting > 0 && z >= 0.35 ? waiting : 0;
    if (named || n) stopLabels.push({ name: named ? name : "", n, x: sx + sz + 4, y: sy + 3, rank: isSel ? 1e6 : waiting });
  }

  function drawTrafficLights(vMinX, vMaxX, vMinY, vMaxY) {
    const z = cam.zoom;
    const ll = state.liveLight;
    const staticLights = (state.mapData && state.mapData.lights) || [];

    for (const lt of staticLights) {
      if (lt.x < vMinX || lt.x > vMaxX || lt.y < vMinY || lt.y > vMaxY) continue;
      if (z < 0.25 || (ll && ll.x === lt.x && ll.y === lt.y)) continue;
      drawSignalIcon(lt.x, lt.y, null, null, false);
    }

    // the active light stands on our own lane
    if (ll && ll.x != null && ll.y != null) {
      drawSignalIcon(ll.x, ll.y, ll.aspect, ll.chg, true);
    }
  }

  // one traffic light
  function drawSignalIcon(wx, wy, aspect, chg, isLive) {
    const [sx, sy] = worldToScreen(wx, wy);
    if (!isLive) {
      // housing with 3 dots
      ctx.fillStyle = "#1b222e";
      ctx.strokeStyle = "#48566b";
      ctx.lineWidth = 1;
      ctx.fillRect(sx - 3.5, sy - 7, 7, 14);
      ctx.strokeRect(sx - 3.5, sy - 7, 7, 14);
      ctx.fillStyle = "#5a687d";
      ctx.fillRect(sx - 1.2, sy - 5, 2.4, 2.2);
      ctx.fillRect(sx - 1.2, sy - 1.1, 2.4, 2.2);
      ctx.fillRect(sx - 1.2, sy + 2.8, 2.4, 2.2);
      return;
    }

    const col = aspectColor(aspect);
    ctx.fillStyle = "#12161d";
    ctx.strokeStyle = col;
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    ctx.arc(sx, sy, 8.5, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();

    ctx.fillStyle = col;
    ctx.beginPath();
    ctx.arc(sx, sy, 4.5, 0, Math.PI * 2);
    ctx.fill();

    if (chg != null) {
      const txt = `${Math.ceil(chg)}s`;
      ctx.font = "700 10px Consolas, monospace";
      const tw = ctx.measureText(txt).width;
      // on the side away from our bus, else it covers the text
      const bx = state.ego && state.ego.x > wx ? sx - 18 - tw : sx + 10;
      ctx.fillStyle = "rgba(18,22,29,0.92)";
      ctx.fillRect(bx, sy - 8, tw + 8, 15);
      ctx.strokeStyle = col;
      ctx.lineWidth = 1;
      ctx.strokeRect(bx, sy - 8, tw + 8, 15);
      ctx.fillStyle = "#eef4fb";
      ctx.fillText(txt, bx + 4, sy + 3);
    }
  }

  function drawTrailAndEvents(vMinX, vMaxX, vMinY, vMaxY) {
    // our trail
    const bc = state.breadcrumbs;
    if (bc.length >= 2) {
      ctx.strokeStyle = "rgba(77, 147, 214, 0.55)";
      ctx.lineWidth = 2.2;
      ctx.beginPath();
      for (let i = 0; i < bc.length; i++) {
        const [sx, sy] = worldToScreen(bc[i][0], bc[i][1]);
        if (i === 0) ctx.moveTo(sx, sy); else ctx.lineTo(sx, sy);
      }
      ctx.stroke();
    }

    // events
    for (const ev of state.events) {
      if (ev.x == null || ev.y == null) continue;
      if (ev.x < vMinX || ev.x > vMaxX || ev.y < vMinY || ev.y > vMaxY) continue;
      if (ev.kind === "map_loaded") continue;
      const [sx, sy] = worldToScreen(ev.x, ev.y);
      const col = ev.sev === "crit" ? "#d44d4d" : (ev.sev === "warn" ? "#d49a38" : "#3ca374");
      ctx.fillStyle = col;
      ctx.strokeStyle = "#0c0f14";
      ctx.lineWidth = 1.2;
      ctx.beginPath();
      if (ev.kind === "crash" || ev.kind === "crash_stat" || ev.kind === "red_light") {
        ctx.moveTo(sx, sy - 6);
        ctx.lineTo(sx + 6, sy);
        ctx.lineTo(sx, sy + 6);
        ctx.lineTo(sx - 6, sy);
        ctx.closePath();
      } else {
        ctx.arc(sx, sy, 4, 0, Math.PI * 2);
      }
      ctx.fill();
      ctx.stroke();
    }
  }

  function drawAiTraffic(vMinX, vMaxX, vMinY, vMaxY) {
    const z = cam.zoom;
    const blinkOn = (Math.floor(performance.now() / 420) % 2) === 0;
    const inFleet = new Set(state.fleet.map((b) => b.id));
    for (const v of state.traffic) {
      if (v.x < vMinX || v.x > vMaxX || v.y < vMinY || v.y > vMaxY) continue;
      // fleet layer draws these buses already
      if (layers.fleet && v.k === "timetable_bus" && inFleet.has(v.id)) continue;

      const [sx, sy] = worldToScreen(v.x, v.y);
      const isSel = selected && selected.type === "traffic" && selected.id === v.id;
      const lenPx = Math.max(7, (v.l || 4.5) * z);
      const widPx = Math.max(4, (v.w || 2.0) * z);

      ctx.save();
      ctx.translate(sx, sy);
      ctx.rotate(((v.h || 0) * Math.PI) / 180);

      // body
      ctx.fillStyle = v.k === "truck" ? "#5f6e84"
        : (v.k === "bus" || v.k === "tram" ? "#55718f"
          : (v.k === "bicycle" ? "#7e8b9c" : "#6c7a8e"));
      ctx.strokeStyle = isSel ? "#ffffff" : "#18202c";
      ctx.lineWidth = isSel ? 1.8 : 1;
      ctx.fillRect(-widPx * 0.5, -lenPx * 0.5, widPx, lenPx);
      ctx.strokeRect(-widPx * 0.5, -lenPx * 0.5, widPx, lenPx);

      // front window
      ctx.fillStyle = "#9db0c8";
      ctx.fillRect(-widPx * 0.36, -lenPx * 0.42, widPx * 0.72, Math.max(1.5, lenPx * 0.14));

      // brake lights
      if (v.b === 1) {
        ctx.fillStyle = "#e04848";
        ctx.fillRect(-widPx * 0.48, lenPx * 0.36, widPx * 0.96, Math.max(2.2, lenPx * 0.16));
      }

      // indicator
      if (v.i && blinkOn) {
        ctx.fillStyle = "#e3a63b";
        const bx = v.i === "left" ? -widPx * 0.52 : widPx * 0.52;
        ctx.beginPath();
        ctx.arc(bx, -lenPx * 0.35, 2.2, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.restore();
    }
  }

  const busTags = new Set();
  const busTag = (b) => (b.ln ? String(b.ln) : `#${b.id}`);
  function reserveBusTags(vMinX, vMaxX, vMinY, vMaxY) {
    ctx.font = "700 10px Consolas, monospace";
    const picked = selected && selected.type === "fleet" ? selected.id : null;
    const list = picked === null ? state.fleet : [...state.fleet].sort((a, b) => (b.id === picked) - (a.id === picked));
    for (const b of list) {
      if (b.x < vMinX || b.x > vMaxX || b.y < vMinY || b.y > vMaxY) continue;
      const [sx, sy] = worldToScreen(b.x, b.y);
      if (takePlace(sx + 9, sy - 12, ctx.measureText(busTag(b)).width + 8, 14)) busTags.add(b.id);
    }
  }

  function drawFleet(vMinX, vMaxX, vMinY, vMaxY) {
    const z = cam.zoom;

    // lines between bunched buses
    for (const a of state.alerts) {
      if (a.kind !== "bunching" || a.x == null) continue;
      const [sx, sy] = worldToScreen(a.x, a.y);
      ctx.save();
      ctx.strokeStyle = "rgba(212, 77, 77, 0.75)";
      ctx.setLineDash([4, 3]);
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.arc(sx, sy, 18, 0, Math.PI * 2);
      ctx.stroke();
      ctx.restore();
    }

    for (const b of state.fleet) {
      if (b.x < vMinX || b.x > vMaxX || b.y < vMinY || b.y > vMaxY) continue;
      const [sx, sy] = worldToScreen(b.x, b.y);
      const col = delayColor(b.del, b.done);
      const isSel = selected && selected.type === "fleet" && selected.id === b.id;

      ctx.save();
      ctx.translate(sx, sy);
      ctx.rotate(((b.h || 0) * Math.PI) / 180);

      const lenPx = Math.max(13, Math.min(30, 12.0 * z));
      const widPx = Math.max(6.5, Math.min(12, 2.6 * z));

      ctx.fillStyle = col;
      ctx.strokeStyle = isSel ? "#ffffff" : "#0c0f14";
      ctx.lineWidth = isSel ? 2.2 : 1.3;
      ctx.fillRect(-widPx * 0.5, -lenPx * 0.5, widPx, lenPx);
      ctx.strokeRect(-widPx * 0.5, -lenPx * 0.5, widPx, lenPx);

      // arrow at the front
      ctx.fillStyle = "#eef4fb";
      ctx.beginPath();
      ctx.moveTo(0, -lenPx * 0.45);
      ctx.lineTo(-widPx * 0.32, -lenPx * 0.20);
      ctx.lineTo(widPx * 0.32, -lenPx * 0.20);
      ctx.closePath();
      ctx.fill();
      ctx.restore();
    }

    // line numbers, after all buses so that none hides them
    for (const b of state.fleet) {
      if (!busTags.has(b.id)) continue;
      const [sx, sy] = worldToScreen(b.x, b.y);
      const col = delayColor(b.del, b.done);
      const lbl = busTag(b);
      ctx.font = "700 10px Consolas, monospace";
      const tw = ctx.measureText(lbl).width;
      const bx = sx + 9;
      const by = sy - 12;
      ctx.fillStyle = "rgba(18, 22, 29, 0.92)";
      ctx.fillRect(bx, by, tw + 8, 14);
      ctx.strokeStyle = col;
      ctx.lineWidth = 1;
      ctx.strokeRect(bx, by, tw + 8, 14);
      ctx.fillStyle = "#e6eef8";
      ctx.fillText(lbl, bx + 4, by + 10.5);
    }
  }

  function drawEgoBus(ego) {
    const z = cam.zoom;
    const [sx, sy] = worldToScreen(ego.x, ego.y);
    const hRad = ((ego.hdg || 0) * Math.PI) / 180;
    const isSel = selected && selected.type === "ego";

    const lenPx = Math.max(16, Math.min(44, 12.0 * z));
    const widPx = Math.max(8, Math.min(16, 2.65 * z));

    // ring around our bus
    ctx.strokeStyle = "rgba(77, 147, 214, 0.32)";
    ctx.lineWidth = 1.2;
    ctx.beginPath();
    ctx.arc(sx, sy, Math.max(18, lenPx * 0.85), 0, Math.PI * 2);
    ctx.stroke();

    ctx.save();
    ctx.translate(sx, sy);
    ctx.rotate(hRad);

    // direction cone
    ctx.fillStyle = "rgba(77, 147, 214, 0.14)";
    ctx.beginPath();
    ctx.moveTo(0, -lenPx * 0.5);
    ctx.lineTo(-widPx * 1.4, -lenPx * 1.8);
    ctx.lineTo(widPx * 1.4, -lenPx * 1.8);
    ctx.closePath();
    ctx.fill();

    // rear parts of an articulated bus
    if (ego.artic && ego.artic.length > 0) {
      ctx.save();
      ctx.translate(0, lenPx * 0.5);
      for (let i = 0; i < ego.artic.length; i++) {
        const aRad = (-(ego.artic[i] || 0) * Math.PI) / 180;
        ctx.rotate(aRad);
        const tLen = lenPx * 0.56;
        ctx.fillStyle = "#366ea6";
        ctx.strokeStyle = "#0c0f14";
        ctx.lineWidth = 1.2;
        ctx.fillRect(-widPx * 0.48, 2, widPx * 0.96, tLen);
        ctx.strokeRect(-widPx * 0.48, 2, widPx * 0.96, tLen);
        ctx.translate(0, tLen + 2);
      }
      ctx.restore();
    }

    // front part
    ctx.fillStyle = "#4d93d6";
    ctx.strokeStyle = isSel ? "#ffffff" : "#d8ebff";
    ctx.lineWidth = isSel ? 2.2 : 1.4;
    ctx.fillRect(-widPx * 0.5, -lenPx * 0.5, widPx, lenPx);
    ctx.strokeRect(-widPx * 0.5, -lenPx * 0.5, widPx, lenPx);

    // direction triangle
    ctx.fillStyle = "#ffffff";
    ctx.beginPath();
    ctx.moveTo(0, -lenPx * 0.44);
    ctx.lineTo(-widPx * 0.30, -lenPx * 0.14);
    ctx.lineTo(widPx * 0.30, -lenPx * 0.14);
    ctx.closePath();
    ctx.fill();

    // brake lights
    if ((ego.brk || 0) > 0.08) {
      ctx.fillStyle = "#e04848";
      ctx.fillRect(-widPx * 0.48, lenPx * 0.40, widPx * 0.96, Math.max(2.5, lenPx * 0.12));
    }

    ctx.restore();
  }

  // ---- mouse, touch and buttons ----
  let dragging = false;
  let dragMoved = false;
  let dragStartX = 0, dragStartY = 0;
  let camStartX = 0, camStartY = 0;
  let pinchDist0 = 0, pinchZoom0 = 1;

  canvas.addEventListener("mousedown", (e) => {
    if (e.button !== 0) return;
    dragging = true;
    dragMoved = false;
    dragStartX = e.clientX;
    dragStartY = e.clientY;
    camStartX = cam.x;
    camStartY = cam.y;
    canvas.classList.add("dragging");
  });

  window.addEventListener("mousemove", (e) => {
    const rect = canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left;
    const sy = e.clientY - rect.top;
    if (sx >= 0 && sy >= 0 && sx <= rect.width && sy <= rect.height) {
      const [wx, wy] = screenToWorld(sx, sy);
      elCursorCoords.textContent = `X: ${wx.toFixed(0)}  Y: ${wy.toFixed(0)}`;
    }
    if (!dragging) return;
    const dx = e.clientX - dragStartX;
    const dy = e.clientY - dragStartY;
    if (Math.hypot(dx, dy) > 4) {
      dragMoved = true;
      setFollow(null);
    }
    cam.x = camStartX - dx / cam.zoom;
    cam.y = camStartY + dy / cam.zoom;
  });

  window.addEventListener("mouseup", (e) => {
    if (!dragging) return;
    dragging = false;
    canvas.classList.remove("dragging");
    if (!dragMoved) {
      const rect = canvas.getBoundingClientRect();
      handleMapClick(e.clientX - rect.left, e.clientY - rect.top);
    }
  });

  canvas.addEventListener("wheel", (e) => {
    e.preventDefault();
    const rect = canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left;
    const sy = e.clientY - rect.top;
    const [wxBefore, wyBefore] = screenToWorld(sx, sy);
    const factor = e.deltaY < 0 ? 1.22 : 1 / 1.22;
    cam.zoom = Math.max(cam.minZoom, Math.min(cam.maxZoom, cam.zoom * factor));
    if (!cam.follow) {
      const [wxAfter, wyAfter] = screenToWorld(sx, sy);
      cam.x += wxBefore - wxAfter;
      cam.y += wyBefore - wyAfter;
    }
  }, { passive: false });

  // move and pinch zoom on phones
  canvas.addEventListener("touchstart", (e) => {
    if (e.touches.length === 1) {
      dragging = true;
      dragMoved = false;
      dragStartX = e.touches[0].clientX;
      dragStartY = e.touches[0].clientY;
      camStartX = cam.x;
      camStartY = cam.y;
    } else if (e.touches.length === 2) {
      dragging = false;
      pinchDist0 = Math.hypot(
        e.touches[0].clientX - e.touches[1].clientX,
        e.touches[0].clientY - e.touches[1].clientY
      );
      pinchZoom0 = cam.zoom;
    }
  }, { passive: true });

  canvas.addEventListener("touchmove", (e) => {
    if (e.touches.length === 1 && dragging) {
      const dx = e.touches[0].clientX - dragStartX;
      const dy = e.touches[0].clientY - dragStartY;
      if (Math.hypot(dx, dy) > 5) {
        dragMoved = true;
        setFollow(null);
      }
      cam.x = camStartX - dx / cam.zoom;
      cam.y = camStartY + dy / cam.zoom;
    } else if (e.touches.length === 2 && pinchDist0 > 10) {
      const d = Math.hypot(
        e.touches[0].clientX - e.touches[1].clientX,
        e.touches[0].clientY - e.touches[1].clientY
      );
      cam.zoom = Math.max(cam.minZoom, Math.min(cam.maxZoom, pinchZoom0 * (d / pinchDist0)));
    }
  }, { passive: true });

  canvas.addEventListener("touchend", (e) => {
    if (dragging && !dragMoved && e.changedTouches.length === 1) {
      const rect = canvas.getBoundingClientRect();
      handleMapClick(e.changedTouches[0].clientX - rect.left, e.changedTouches[0].clientY - rect.top);
    }
    dragging = false;
  });

  // what did we click on
  function handleMapClick(sx, sy) {
    let best = null;
    let bestPx = 22;

    const testHit = (wx, wy, obj) => {
      if (wx == null || wy == null) return;
      const [px, py] = worldToScreen(wx, wy);
      const d = Math.hypot(px - sx, py - sy);
      if (d < bestPx) {
        bestPx = d;
        best = obj;
      }
    };

    if (state.ego && state.ego.x != null) {
      testHit(state.ego.x, state.ego.y, { type: "ego", id: "ego" });
    }
    if (layers.fleet) {
      for (const b of state.fleet) testHit(b.x, b.y, { type: "fleet", id: b.id });
    }
    if (layers.traffic) {
      for (const v of state.traffic) testHit(v.x, v.y, { type: "traffic", id: v.id });
    }
    if (layers.stops) {
      for (const s of state.stopsLive) testHit(s.x, s.y, { type: "stop", id: s.id, data: s });
      for (const s of ((state.mapData && state.mapData.stops) || [])) {
        testHit(s.x, s.y, { type: "stop", id: s.id, data: s });
      }
    }
    if (layers.lights) {
      if (state.liveLight) {
        testHit(state.liveLight.x, state.liveLight.y, { type: "light", id: state.liveLight.id, data: { ...state.liveLight, isLiveOnly: true } });
      }
      for (const lt of ((state.mapData && state.mapData.lights) || [])) {
        testHit(lt.x, lt.y, { type: "light", id: lt.id, data: lt });
      }
    }

    selected = best;
    renderInspector();
    renderFleetList();
  }

  // buttons
  document.getElementById("layer-bar").addEventListener("click", (e) => {
    const btn = e.target.closest(".layer-btn");
    if (!btn) return;
    const key = btn.dataset.layer;
    layers[key] = !layers[key];
    btn.classList.toggle("active", layers[key]);
  });

  elBtnFollow.addEventListener("click", () => {
    setFollow(cam.follow === "ego" ? null : "ego");
  });

  document.getElementById("btn-fit").addEventListener("click", fitMapOrFleet);
  document.getElementById("btn-zoom-in").addEventListener("click", () => {
    cam.zoom = Math.min(cam.maxZoom, cam.zoom * 1.35);
  });
  document.getElementById("btn-zoom-out").addEventListener("click", () => {
    cam.zoom = Math.max(cam.minZoom, cam.zoom / 1.35);
  });

  document.getElementById("insp-close").addEventListener("click", () => {
    selected = null;
    if (cam.follow && typeof cam.follow === "object") setFollow(null);
    renderInspector();
  });

  elInspRemove.addEventListener("click", removeSelected);
  document.addEventListener("keydown", (e) => {
    if (e.key === "Delete" && !/^(INPUT|SELECT|TEXTAREA)$/.test((e.target && e.target.tagName) || "")) removeSelected();
  });

  elInspFollow.addEventListener("click", () => {
    if (!selected) return;
    if (selected.type === "ego") setFollow("ego");
    else if (selected.type === "fleet") setFollow({ type: "fleet", id: selected.id });
  });

  // left panel clicks
  elFleetList.addEventListener("click", (e) => {
    const row = e.target.closest(".fleet-row");
    if (!row) return;
    const fid = Number(row.dataset.fid);
    const b = state.fleet.find((x) => x.id === fid);
    if (!b) return;
    selected = { type: "fleet", id: b.id };
    setFollow({ type: "fleet", id: b.id });
    cam.x = b.x;
    cam.y = b.y;
    if (cam.zoom < 1.0) cam.zoom = 1.4;
    renderInspector();
    renderFleetList();
  });

  elAlertsList.addEventListener("click", (e) => {
    const item = e.target.closest(".alert-item");
    if (!item) return;
    const ax = parseFloat(item.dataset.ax);
    const ay = parseFloat(item.dataset.ay);
    if (Number.isFinite(ax) && Number.isFinite(ay)) {
      setFollow(null);
      cam.x = ax;
      cam.y = ay;
      if (cam.zoom < 1.2) cam.zoom = 1.6;
    }
    if (item.dataset.bid) {
      selected = { type: "fleet", id: Number(item.dataset.bid) };
      renderInspector();
    } else if (item.dataset.sid) {
      selected = { type: "stop", id: Number(item.dataset.sid) };
      renderInspector();
    }
  });

  elLineFilter.addEventListener("change", renderFleetList);
  elFleetSort.addEventListener("change", renderFleetList);
  elFleetSearch.addEventListener("input", renderFleetList);

  // right panel tabs
  document.querySelectorAll(".tab-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
      document.querySelectorAll(".tab-btn").forEach((b) => b.classList.remove("active"));
      document.querySelectorAll(".tab-pane").forEach((p) => p.classList.remove("active"));
      btn.classList.add("active");
      document.getElementById(`tab-${btn.dataset.tab}`).classList.add("active");
    });
  });

  document.getElementById("events-list").addEventListener("click", (e) => {
    const item = e.target.closest(".ev-item.clickable");
    if (!item) return;
    const ex = parseFloat(item.dataset.ex);
    const ey = parseFloat(item.dataset.ey);
    if (Number.isFinite(ex) && Number.isFinite(ey)) {
      setFollow(null);
      cam.x = ex;
      cam.y = ey;
      if (cam.zoom < 1.4) cam.zoom = 2.0;
    }
  });

  // menu on phones
  document.getElementById("btn-toggle-panels").addEventListener("click", () => {
    document.querySelector(".workspace").classList.toggle("show-panels");
  });

  // ---- radio and sound panel ----
  const elAudioBlock = document.getElementById("audio-block");
  const elAudioHdr = document.getElementById("audio-hdr");
  const elAudioCaret = document.getElementById("audio-caret");
  const elAudioTopBtn = document.getElementById("btn-audio-drawer");
  const elAudioTopLbl = document.getElementById("audio-top-lbl");
  const elAudioTtsPill = document.getElementById("audio-tts-pill");
  const elAudioEndPill = document.getElementById("audio-end-pill");
  const elAudioVol = document.getElementById("audio-vol");
  const elAudioVolVal = document.getElementById("audio-vol-val");
  const elAudioMute = document.getElementById("btn-audio-mute");
  const elAudioLangGroup = document.getElementById("audio-lang-group");
  const elAudioVoice = document.getElementById("audio-voice");
  const elAudioSharedGroup = document.getElementById("audio-shared-group");
  const elAudioToneGroup = document.getElementById("audio-tone-group");
  const elAudioTest = document.getElementById("btn-audio-test");
  const elAudioTestShared = document.getElementById("btn-audio-test-shared");
  const elAudioLastLine = document.getElementById("audio-last-line");
  const elAudioFeedList = document.getElementById("audio-feed-list");
  const elAudioFeedCnt = document.getElementById("audio-feed-cnt");
  const elInvHorns = document.getElementById("inv-horns");
  const elInvCity = document.getElementById("inv-city");
  const elInvPax = document.getElementById("inv-pax");
  const elInvFx = document.getElementById("inv-fx");
  const elInvCustom = document.getElementById("inv-custom");

  let audioSliderDragging = false;
  let audioVolTimer = null;
  let lastAudioCatalogKey = "";
  let lastAudioFeedKey = "";

  // distance text
  function fmtRadioDist(m) {
    if (m == null || !Number.isFinite(m)) return "";
    if (m >= 1000) return `${(m / 1000).toFixed(1)}km`;
    return `${Math.round(m)}m`;
  }

  // refresh the sound panel
  function renderAudioPanel() {
    const a = state.audio;
    if (!a) return;

    // speech state
    let ttsLbl = T("READY");
    let ttsCls = "audio-pill mono";
    if (!a.output_ok || a.tts_status === "unavailable") {
      ttsLbl = T("PASSIVE");
      ttsCls = "audio-pill crit mono";
    } else if (a.playing) {
      ttsLbl = T("ON AIR");
      ttsCls = "audio-pill live mono";
    } else if (a.tts_status === "offline") {
      ttsLbl = T("OFFLINE");
      ttsCls = "audio-pill warn mono";
    } else if (a.tts_status === "cached") {
      ttsLbl = T("CACHE");
      ttsCls = "audio-pill mono";
    }
    elAudioTtsPill.textContent = ttsLbl;
    elAudioTtsPill.className = ttsCls;

    // muted in the game with the End key
    if (a.game_muted) {
      elAudioEndPill.textContent = T("END: MUTED");
      elAudioEndPill.className = "audio-pill crit mono";
    } else {
      elAudioEndPill.textContent = T("END: ON");
      elAudioEndPill.className = "audio-pill audio-pill-dim mono";
    }

    // button in the top bar
    const langTag = String(a.language || "en").toUpperCase();
    const isMutedAny = !a.enabled || a.muted || a.game_muted;
    elAudioTopBtn.classList.toggle("is-muted", isMutedAny);
    elAudioTopBtn.classList.toggle("is-offline", !isMutedAny && a.tts_status === "offline");
    elAudioTopBtn.classList.toggle("is-playing", !isMutedAny && !!a.playing);
    elAudioTopLbl.textContent = a.game_muted
      ? `${T("Dispatch radio")} (End)`
      : (a.muted ? T("Dispatch radio (muted)") : (a.playing ? `${T("Dispatch radio")} ${langTag} ●` : `${T("Dispatch radio")} · ${langTag}`));

    // volume and mute
    if (!audioSliderDragging && a.volume != null) {
      const pct = Math.round(a.volume * 100);
      elAudioVol.value = String(pct);
      elAudioVolVal.textContent = `${pct}%`;
    }
    elAudioMute.classList.toggle("is-muted", !!a.muted);
    elAudioMute.textContent = a.muted ? T("Unmute") : T("Mute");

    // language and voices
    const curLang = a.language || "en";
    if (elAudioLangGroup) {
      elAudioLangGroup.querySelectorAll(".audio-lang-btn").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.lang === curLang);
      });
    }
    const catEntry = a.voice_catalog && a.voice_catalog[curLang];
    const vList = (catEntry && Array.isArray(catEntry.voices)) ? catEntry.voices : null;
    if (vList) {
      const cKey = curLang + ":" + vList.map((v) => v.id).join(",");
      if (cKey !== lastAudioCatalogKey) {
        lastAudioCatalogKey = cKey;
        elAudioVoice.innerHTML = vList
          .map((v) => `<option value="${escHtml(v.id)}">${escHtml(v.label)}</option>`)
          .join("");
      }
    }
    if (a.voice && elAudioVoice.value !== a.voice) {
      elAudioVoice.value = a.voice;
    }

    // shared radio
    const curShared = a.shared_freq || "normal";
    if (elAudioSharedGroup) {
      elAudioSharedGroup.querySelectorAll(".audio-seg-btn").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.shared === curShared);
      });
    }

    // dispatcher tone
    const curTone = a.dispatch_tone || "witty";
    if (elAudioToneGroup) {
      elAudioToneGroup.querySelectorAll(".audio-seg-btn").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.tone === curTone);
      });
    }

    // last sentence or error
    if (a.last_spoken) {
      const srcTag = a.last_source === "fallback" ? "♪ " : "";
      elAudioLastLine.textContent = srcTag + a.last_spoken;
      elAudioLastLine.title = a.last_spoken;
    } else if (a.last_error) {
      elAudioLastLine.textContent = a.last_error;
      elAudioLastLine.title = a.last_error;
    } else {
      elAudioLastLine.textContent = a.device ? T("Ready · {x}", { x: a.device }) : T("Dispatch radio ready");
    }

    // last 15 radio messages
    if (elAudioFeedList) {
      const feed = Array.isArray(a.radio_feed) ? a.radio_feed : [];
      if (elAudioFeedCnt) elAudioFeedCnt.textContent = `${feed.length}/15`;
      const fKey = feed.length > 0 ? `${feed.length}:${feed[0].id}:${feed[feed.length - 1].id}` : "0";
      if (fKey !== lastAudioFeedKey) {
        lastAudioFeedKey = fKey;
        if (feed.length === 0) {
          elAudioFeedList.innerHTML = `<div class="audio-feed-empty">${T("Listening to the channel...")}</div>`;
        } else {
          elAudioFeedList.innerHTML = feed.map((it) => {
            const chCls = it.channel === "shared" ? "ch-shared" : (it.level === "CRIT" ? "ch-crit" : (it.level === "WARN" ? "ch-warn" : "ch-disp"));
            const distStr = fmtRadioDist(it.distance_m);
            const distTag = distStr ? `<span class="af-dist mono">${escHtml(distStr)}</span>` : "";
            return (
              `<div class="audio-feed-item ${chCls}">` +
              `<div class="af-top">` +
              `<span class="af-clock mono">${escHtml(it.clock || "--:--")}</span>` +
              `<span class="af-spk">${escHtml(it.speaker || T("Dispatch radio"))}</span>` +
              `${distTag}` +
              `</div>` +
              `<div class="af-txt">${escHtml(it.text || "")}</div>` +
              `</div>`
            );
          }).join("");
        }
      }
    }

    // sounds found in OMSI
    const sc = a.sound_counts || {};
    elInvHorns.textContent = String(sc.horns || 0);
    elInvCity.textContent = String(sc.city || 0);
    elInvPax.textContent = String(sc.passengers || 0);
    if (elInvFx) elInvFx.textContent = String(sc.radio_fx || 0);
    elInvCustom.textContent = String(sc.custom || 0);
  }

  async function fetchAudioState() {
    try {
      const res = await fetch("/api/audio/state", { cache: "no-store" });
      if (!res.ok) return;
      state.audio = await res.json();
      renderAudioPanel();
    } catch (_e) {}
  }

  // send changed settings
  async function postAudioPrefs(patch) {
    try {
      const res = await fetch("/api/audio/prefs", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(patch),
      });
      if (!res.ok) return;
      state.audio = await res.json();
      renderAudioPanel();
    } catch (_e) {}
  }

  function toggleAudioDrawer() {
    const collapsed = elAudioBlock.classList.toggle("collapsed");
    elAudioCaret.textContent = collapsed ? "▸" : "▾";
  }

  elAudioHdr.addEventListener("click", toggleAudioDrawer);
  elAudioTopBtn.addEventListener("click", () => {
    if (window.innerWidth <= 1080) {
      document.querySelector(".workspace").classList.add("show-panels");
      elAudioBlock.classList.remove("collapsed");
      elAudioCaret.textContent = "▾";
    } else {
      toggleAudioDrawer();
    }
  });

  elAudioVol.addEventListener("pointerdown", () => { audioSliderDragging = true; });
  window.addEventListener("pointerup", () => { audioSliderDragging = false; });
  elAudioVol.addEventListener("input", () => {
    const pct = Number(elAudioVol.value);
    elAudioVolVal.textContent = `${pct}%`;
    clearTimeout(audioVolTimer);
    audioVolTimer = setTimeout(() => {
      postAudioPrefs({ volume: pct / 100 });
    }, 120);
  });
  elAudioVol.addEventListener("change", () => {
    audioSliderDragging = false;
    clearTimeout(audioVolTimer);
    postAudioPrefs({ volume: Number(elAudioVol.value) / 100 });
  });

  elAudioMute.addEventListener("click", () => {
    const curMuted = !!(state.audio && state.audio.muted);
    postAudioPrefs({ muted: !curMuted });
  });

  if (elAudioLangGroup) {
    elAudioLangGroup.addEventListener("click", (e) => {
      const btn = e.target.closest(".audio-lang-btn");
      if (!btn || !btn.dataset.lang) return;
      postAudioPrefs({ language: btn.dataset.lang });
    });
  }

  elAudioVoice.addEventListener("change", () => {
    postAudioPrefs({ voice: elAudioVoice.value });
  });

  if (elAudioSharedGroup) {
    elAudioSharedGroup.addEventListener("click", (e) => {
      const btn = e.target.closest(".audio-seg-btn");
      if (!btn || !btn.dataset.shared) return;
      postAudioPrefs({ shared_freq: btn.dataset.shared });
    });
  }

  if (elAudioToneGroup) {
    elAudioToneGroup.addEventListener("click", (e) => {
      const btn = e.target.closest(".audio-seg-btn");
      if (!btn || !btn.dataset.tone) return;
      postAudioPrefs({ dispatch_tone: btn.dataset.tone });
    });
  }

  elAudioTest.addEventListener("click", async () => {
    elAudioTest.disabled = true;
    const orig = elAudioTest.textContent;
    elAudioTest.textContent = T("Playing...");
    try {
      const res = await fetch("/api/audio/test", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({}),
      });
      const data = await res.json();
      if (data.state) state.audio = data.state;
      if (!data.ok && data.error) {
        elAudioLastLine.textContent = data.error;
      } else if (data.speech) {
        elAudioLastLine.textContent = data.speech;
      }
      renderAudioPanel();
    } catch (_e) {
      elAudioLastLine.textContent = T("Test request failed");
    } finally {
      setTimeout(() => {
        elAudioTest.disabled = false;
        elAudioTest.textContent = orig;
        fetchAudioState();
      }, 900);
    }
  });

  if (elAudioTestShared) {
    elAudioTestShared.addEventListener("click", async () => {
      elAudioTestShared.disabled = true;
      const orig = elAudioTestShared.textContent;
      elAudioTestShared.textContent = T("Playing...");
      try {
        const res = await fetch("/api/audio/test_shared", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({}),
        });
        const data = await res.json();
        if (data.state) state.audio = data.state;
        if (!data.ok && data.error) {
          elAudioLastLine.textContent = data.error;
        } else if (data.speech) {
          elAudioLastLine.textContent = data.speech;
        }
        renderAudioPanel();
      } catch (_e) {
        elAudioLastLine.textContent = T("Shared channel test failed");
      } finally {
        setTimeout(() => {
          elAudioTestShared.disabled = false;
          elAudioTestShared.textContent = orig;
          fetchAudioState();
        }, 1200);
      }
    });
  }

  // ---- start ----
  setLang((navigator.language || "en").slice(0, 2)) || setLang("en");
  fetchAudioState();
  fetchMapVector();
  connectSSE();
  requestAnimationFrame(renderFrame);
})();
