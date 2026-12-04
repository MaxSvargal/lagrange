(function () {
  const css = (n) => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
  const lang = () => document.documentElement.lang || "en";
  const num = (v, d) => new Intl.NumberFormat(lang(), { maximumFractionDigits: d == null ? 1 : d }).format(Number(v));
  const esc = (s) => String(s == null ? "" : s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
  const moment = (o) => (ms) => new Intl.DateTimeFormat(lang(), Object.assign({ timeZone: "UTC" }, o)).format(new Date(ms));
  const clock = moment({ hour: "2-digit", minute: "2-digit", hourCycle: "h23" });
  const dayMonth = moment({ day: "2-digit", month: "2-digit" });
  const tick = (ms) => (ms % 86400000 === 0 ? dayMonth(ms) : clock(ms));
  const short = (s, n) => (s.length > n ? s.slice(0, n - 1) + "…" : s);
  const lines = (s) => esc(s).replace(/\n/g, "<br>");
  const tipped = (p) => (p.data && p.data.tip ? `<b>${esc(p.data.name)}</b><br>${lines(p.data.tip)}` : esc(p.name));
  const FMT = {
    pct: (v) => Math.round(v * 100) + "%",
    usd: (v) => "$" + num(v, 1),
    h: (v) => num(v, 1) + " h",
    k: (v) => num(v, 0) + "k",
    min: (v) => num(v, 0) + " min",
    s: (v) => num(v, 1) + " s",
    x: (v) => "×" + num(v, 2),
  };
  const fmt = (name, words) => (name && FMT[name]) || (name && words && words["unit_" + name] ? (v) => num(v) + " " + words["unit_" + name] : (v) => num(v));

  const pal = () => ["--c1", "--c2", "--c3", "--c4", "--c5", "--c6"].map(css);
  const colors = (list) => (list ? list.map((c) => (c.startsWith("--") ? css(c) : c)) : pal());
  const baseOpt = (d) => {
    const fg = css("--fg"), mu = css("--muted"), ln = css("--line");
    return {
      animation: false,
      color: colors(d && d.colors),
      textStyle: { fontFamily: "IBM Plex Sans, system-ui, sans-serif", color: fg },
      grid: { left: 8, right: 16, top: 30, bottom: 8, containLabel: true },
      tooltip: { trigger: "axis", confine: true, backgroundColor: css("--panel"), borderColor: ln, textStyle: { color: fg, fontSize: 12 } },
      legend: { top: 0, left: 0, type: "scroll", itemWidth: 10, itemHeight: 6, textStyle: { color: mu, fontSize: 11 }, icon: "roundRect" },
      _ax: { axisLine: { lineStyle: { color: ln } }, axisLabel: { color: mu, fontSize: 11, hideOverlap: true }, splitLine: { lineStyle: { color: ln, opacity: 0.6 } }, axisTick: { show: false }, nameTextStyle: { color: mu, fontSize: 10.5 } },
    };
  };
  const merge = (o, x) => (x && x.axisLabel ? { axisLabel: Object.assign({}, o._ax.axisLabel, x.axisLabel) } : {});
  const tAxis = (o) => Object.assign({ type: "time" }, o._ax, { splitLine: { show: false }, axisLabel: Object.assign({}, o._ax.axisLabel, { formatter: tick }) });
  const vAxis = (o, x) => Object.assign({ type: "value" }, o._ax, x || {}, merge(o, x));
  const cAxis = (o, data, x) => Object.assign({ type: "category", data }, o._ax, { splitLine: { show: false } }, x || {}, merge(o, x));
  const PCT = { axisLabel: { formatter: FMT.pct }, max: 1, min: 0 };
  const named = (o, name, x) => {
    o.grid = Object.assign({}, o.grid, { top: 46 });
    return vAxis(o, Object.assign({ name, nameLocation: "end", nameGap: 8 }, x || {}));
  };
  const gaugeSeries = (kind, data, name) => {
    const s = { name, data, type: kind === "bar" ? "bar" : "line", showSymbol: false, smooth: kind === "line" ? 0.25 : false, lineStyle: { width: 1.6 } };
    if (kind === "area") Object.assign(s, { areaStyle: { opacity: 0.18 }, smooth: 0.25 });
    if (kind === "step") Object.assign(s, { step: "end" });
    if (kind === "bar") s.barMaxWidth = 6;
    return s;
  };
  const markY = (marks) => ({
    silent: true, symbol: "none", lineStyle: { color: css("--warn"), type: "dashed", opacity: 0.7 },
    label: marks[0].label ? { formatter: marks[0].label, color: css("--muted"), fontSize: 10, position: "insideEndTop" } : { show: false },
    data: marks.map((m) => ({ yAxis: m.y })),
  });
  const stacked = (kind, cats, names, matrix, o, f, timeX) => {
    const norm = kind === "100%", tot = cats.map((_, j) => names.reduce((a, _, i) => a + matrix[i][j], 0) || 1);
    return Object.assign(o, {
      xAxis: timeX ? tAxis(o) : cAxis(o, cats, { boundaryGap: kind !== "area" }),
      yAxis: vAxis(o, norm ? PCT : { axisLabel: { formatter: f } }),
      tooltip: Object.assign(o.tooltip, { valueFormatter: norm ? FMT.pct : f }),
      series: names.map((n, i) => ({
        name: n, type: kind === "area" ? "line" : "bar", stack: "t", barMaxWidth: 18, showSymbol: false, smooth: 0.2,
        areaStyle: kind === "area" ? { opacity: 0.55 } : undefined, lineStyle: { width: kind === "area" ? 0 : 1 },
        data: matrix[i].map((v, j) => { const y = norm ? +(v / tot[j]).toFixed(3) : v; return timeX ? [cats[j], y] : y; }),
      })),
    });
  };
  const share = (kind, names, vals, o, f) => {
    if (kind === "bar") return Object.assign(o, {
      legend: { show: false }, tooltip: { trigger: "item", confine: true, formatter: (p) => esc(p.name) + ": " + f(p.value) }, grid: { left: 8, right: 56, top: 8, bottom: 8, containLabel: true },
      xAxis: vAxis(o, { axisLabel: { formatter: f } }), yAxis: cAxis(o, names.map((n) => short(n, 30)), { inverse: true }),
      series: [{ type: "bar", data: vals, barMaxWidth: 13, itemStyle: { borderRadius: [0, 3, 3, 0] }, label: { show: true, position: "right", color: css("--muted"), fontSize: 10.5, formatter: (p) => f(p.value) } }],
    });
    if (kind === "ring") return Object.assign(o, {
      tooltip: { trigger: "item", confine: true, formatter: (p) => `${esc(p.name)}: ${f(p.value)} (${num(p.percent, 0)}%)` }, legend: { type: "scroll", orient: "vertical", right: 0, top: "middle", textStyle: o.legend.textStyle },
      series: [{ type: "pie", radius: ["46%", "72%"], center: ["30%", "52%"], label: { show: false }, itemStyle: { borderColor: css("--panel"), borderWidth: 2 }, data: names.map((n, i) => ({ name: n, value: vals[i] })) }],
    });
    return Object.assign(o, {
      tooltip: { trigger: "item", confine: true, formatter: (p) => esc(p.name) + ": " + f(p.value) }, legend: { show: false },
      series: [{ type: "treemap", roam: false, nodeClick: false, breadcrumb: { show: false }, width: "100%", height: "100%", top: 0, left: 0,
        label: { color: "#fff", fontSize: 11, formatter: (p) => p.name + "\n" + f(p.value) }, itemStyle: { borderColor: css("--panel"), borderWidth: 2, gapWidth: 2 }, levels: [{ color: pal() }],
        data: names.map((n, i) => ({ name: n, value: vals[i] })) }],
    });
  };
  const viewKind = (v) => (v === "stacked bar" ? "bar" : v);
  const nowLine = (now, w) => ({ silent: true, symbol: "none", label: { formatter: w.now || "", color: css("--muted"), fontSize: 10 }, lineStyle: { color: css("--fg"), opacity: 0.45, type: "solid" }, data: [{ xAxis: now }] });
  const emptyOpt = (w) => ({ title: { text: w.empty || "", left: "center", top: "middle", textStyle: { color: css("--muted"), fontSize: 12, fontWeight: 400 } } });

  const B = {};

  B.gauge = (v, d) => {
    const o = baseOpt(d), stack = v === "stacked area", kind = stack ? "area" : v, list = d.axes || [{}];
    const axes = list.map((a, i) => {
      const f = a.pct ? FMT.pct : a.thousands ? (x) => num(x / 1000, 0) + "k" : (x) => num(a.neg ? Math.abs(x) : x);
      const x = Object.assign({}, a.pct ? PCT : {}, a.min != null ? { min: a.min } : {}, a.max != null ? { max: a.max } : {}, { axisLabel: { formatter: f } }, i ? { splitLine: { show: false } } : {});
      return a.name ? named(o, a.name, x) : vAxis(o, x);
    });
    const unit = list[0].unit ? " " + list[0].unit : "";
    return Object.assign(o, {
      xAxis: tAxis(o), yAxis: axes.length === 1 ? axes[0] : axes,
      tooltip: Object.assign(o.tooltip, { valueFormatter: list[0].pct ? (x) => num(x * 100, 1) + "%" : (x) => num(Math.abs(x), 2) + unit }),
      series: d.series.map((s, i) => Object.assign(gaugeSeries(kind, s.data, s.name), s.axis ? { yAxisIndex: s.axis } : {},
        stack ? { stack: "t", areaStyle: { opacity: 0.55 }, lineStyle: { width: 0 } } : {},
        d.marks && d.marks.length && (d.marks[0].all || i === d.series.length - 1) ? { markLine: markY(d.marks) } : {},
        d.bands && d.bands.length && i === 0 ? { markArea: { silent: true, itemStyle: { color: css("--crit"), opacity: 0.12 }, data: d.bands.map((b) => [{ xAxis: b[0] }, { xAxis: b[1] }]) } } : {})),
    });
  };

  B.stacked = (v, d, w) => stacked(viewKind(v), d.cats, d.names, d.matrix, baseOpt(d), fmt(d.fmt, w), d.time);

  B.share = (v, d, w) => {
    const o = share(v, d.names, d.vals, baseOpt(d), fmt(d.fmt, w));
    if (d.markX != null && v === "bar") o.series[0].markLine = { silent: true, symbol: "none", label: { show: false }, lineStyle: { color: css("--fg"), opacity: 0.4 }, data: [{ xAxis: d.markX }] };
    if (d.labels && v === "bar") o.series[0].label.formatter = (p) => d.labels[p.dataIndex];
    if (d.labels && v === "bar") o.grid.right = 96;
    return o;
  };

  B.hbars = (v, d, w) => {
    const o = baseOpt(d), norm = v === "100%", f = fmt(d.fmt, w);
    const tot = d.cats.map((_, j) => d.matrix.reduce((a, r) => a + r[j], 0) || 1);
    return Object.assign(o, {
      tooltip: Object.assign(o.tooltip, { axisPointer: { type: "shadow" }, valueFormatter: norm ? FMT.pct : f }),
      yAxis: cAxis(o, d.cats.map((n) => short(n, 30)), { inverse: true }), xAxis: vAxis(o, norm ? PCT : { minInterval: d.integer ? 1 : 0, axisLabel: { formatter: f } }),
      series: d.names.map((n, i) => ({ name: n, type: "bar", stack: "t", barMaxWidth: d.integer ? 13 : 12, data: d.matrix[i].map((x, j) => (norm ? +(x / tot[j]).toFixed(3) : x)) })),
    });
  };

  B.lines = (v, d, w) => {
    const o = baseOpt(d), bars = v === "bar" || v === "bars", mixed = v === "bars + lines";
    const axes = d.axes.map((a, i) => vAxis(o, Object.assign(
      { name: a.name, minInterval: a.integer ? 1 : 0 },
      a.log ? { type: "log", min: a.min || 0.1 } : {},
      a.fmt ? { axisLabel: { formatter: fmt(a.fmt, w) } } : {},
      i ? { splitLine: { show: false } } : {})));
    if (d.axes.some((a) => a.name)) o.grid.top = 46;
    const series = d.series.map((s) => {
      const bar = bars || (mixed && s.bar);
      const color = s.color ? { color: css(s.color) } : {};
      return Object.assign(
        { name: s.name, type: bar ? "bar" : "line", data: s.data, showSymbol: false, smooth: 0.2, barMaxWidth: s.bar ? 16 : 8, itemStyle: Object.assign({}, color, s.dash && bar ? { opacity: 0.45 } : {}) },
        s.axis ? { yAxisIndex: s.axis } : {},
        { lineStyle: s.dash ? { type: "dashed", width: 1.3 } : { width: s.bar ? 1.6 : 1.8 } });
    });
    if (d.marks) series.push({ type: "line", data: [], markLine: Object.assign(markY(d.marks), { lineStyle: { color: css("--crit"), type: "dotted" } }) });
    return Object.assign(o, {
      tooltip: Object.assign(o.tooltip, d.axes[0].fmt ? { valueFormatter: fmt(d.axes[0].fmt, w) } : {}),
      xAxis: cAxis(o, d.cats, { boundaryGap: bars || mixed }),
      yAxis: axes.length === 1 ? axes[0] : axes,
      series,
    });
  };

  B.xy = (v, d, w) => {
    if (v === "bar") return B.share("bar", d.bar, w);
    const o = baseOpt(d);
    return Object.assign(o, {
      legend: { show: false }, grid: { left: 8, right: 24, top: 24, bottom: 26, containLabel: true },
      tooltip: { trigger: "item", confine: true, formatter: tipped },
      xAxis: vAxis(o, Object.assign({ name: d.x.name, nameLocation: "middle", nameGap: 22, minInterval: d.x.integer ? 1 : 0 }, d.x.log ? { type: "log", min: d.x.min || 1 } : {})),
      yAxis: vAxis(o, Object.assign({ name: d.y.name, minInterval: d.y.integer ? 1 : 0 }, d.y.log ? { type: "log", min: d.y.min || 1 } : {})),
      series: [Object.assign({
        type: "scatter", itemStyle: { opacity: 0.75 },
        symbolSize: (val, p) => (d.points[p.dataIndex] && d.points[p.dataIndex].size) || 12,
        data: d.points.map((p) => ({ name: p.name, tip: p.tip, value: [p.x, p.y] })),
      },
      d.labels ? { label: { show: true, position: "right", formatter: (p) => p.data.name, color: css("--muted"), fontSize: 10 }, labelLayout: { hideOverlap: true } } : {},
      d.markY != null ? { markLine: { silent: true, symbol: "none", lineStyle: { color: css("--warn"), type: "dashed" }, label: { color: css("--muted"), fontSize: 10, formatter: d.markLabel || "" }, data: [{ yAxis: d.markY }] } } : {})],
    });
  };

  B.estAct = (v, d, w) => {
    if (v === "bar") return B.share("bar", Object.assign({ fmt: "x", markX: 1 }, d.bar), w);
    const o = baseOpt(d), vals = d.points.flatMap((p) => [p.est, p.val]);
    const lo = Math.max(1, Math.min(25, ...vals) / 1.3), hi = Math.max(600, ...vals) * 1.1;
    const ln = (m, dash) => ({ type: "line", data: [[lo, lo * m], [hi, hi * m]], showSymbol: false, silent: true, lineStyle: { color: css("--muted"), width: 1, type: dash ? "dashed" : "solid", opacity: dash ? 0.5 : 0.8 }, tooltip: { show: false } });
    const pt = (p) => ({
      name: p.name, tip: p.tip, value: [p.est, p.val], symbolSize: 8 + Math.sqrt(p.tasks || 1) * 2,
      itemStyle: p.done ? { color: p.val / p.est > 1.25 ? css("--crit") : css("--ok") } : { color: "transparent", borderColor: css("--accent"), borderWidth: 1.5 },
    });
    return Object.assign(o, {
      legend: { show: false }, tooltip: { trigger: "item", confine: true, formatter: (p) => (p.seriesIndex ? "" : tipped(p)) },
      grid: { left: 8, right: 20, top: 24, bottom: 26, containLabel: true },
      xAxis: vAxis(o, { type: "log", min: lo, max: hi, name: w.estimate_axis, nameLocation: "middle", nameGap: 22, axisLabel: { formatter: (x) => num(x, 0) } }),
      yAxis: vAxis(o, { type: "log", min: lo, max: hi, name: w.actual_axis, axisLabel: { formatter: (x) => num(x, 0) } }),
      series: [{ type: "scatter", data: d.points.map(pt), z: 3 }, ln(1), ln(1.25, 1), ln(0.8, 1)],
    });
  };

  const KIND = { task: "--c1", check: "--c3", sub: "--c4", deploy: "--c2" };
  B.work = (v, d, w, el) => {
    const o = baseOpt(d), lanes = [], groups = [], first = [], now = d.now;
    d.actors.forEach((a, ai) => { first[ai] = lanes.length; for (let s = 0; s < Math.max(1, a.cap); s++) lanes.push({ a, s }); groups.push([first[ai], lanes.length - 1, ai, now]); });
    const data = [], meta = [];
    const push = (val, col, it, eta) => { data.push({ value: val, itemStyle: { color: col } }); meta.push({ it, eta }); };
    d.actors.forEach((a, ai) => a.items.forEach((it) => {
      const y = first[ai] + Math.min(it.slot || 0, Math.max(1, a.cap) - 1), col = css(KIND[it.kind] || "--c1");
      if (it.running) { push([y, it.start, now], col, it); if (it.eta) push([y, now, it.end], col, it, true); }
      else push([y, it.start, it.end], it.failed ? css("--crit") : col, it);
    }));
    el.style.height = Math.max(160, lanes.length * 13 + 60) + "px";
    return Object.assign(o, {
      legend: { show: false },
      tooltip: { trigger: "item", confine: true, formatter: (p) => (p.seriesIndex === 0 ? "" : `<b>${esc(meta[p.dataIndex].it.label)}</b><br>${lines(meta[p.dataIndex].it.tip)}`), backgroundColor: css("--panel"), borderColor: css("--line"), textStyle: { color: css("--fg"), fontSize: 12 } },
      grid: { left: 8, right: 18, top: 8, bottom: 8, containLabel: true },
      dataZoom: [{ type: "inside", xAxisIndex: 0, filterMode: "none" }],
      xAxis: Object.assign(tAxis(o), { min: now - d.hours * 3600e3, max: now + Math.max(0.5, d.hours / 8) * 3600e3 }),
      yAxis: cAxis(o, lanes.map((l) => (l.s === 0 ? l.a.label : "")), { inverse: true, axisLabel: { color: css("--fg"), fontSize: 11, interval: 0, hideOverlap: false, verticalAlign: "top", padding: [-4, 0, 0, 0] } }),
      series: [
        { type: "custom", silent: true, z: 0, encode: { x: 3, y: 0 }, data: groups, tooltip: { show: false }, renderItem: (params, api) => {
          const cs = params.coordSys, bh = api.size([0, 1])[1], ya = api.coord([api.value(3), api.value(0)])[1], yb = api.coord([api.value(3), api.value(1)])[1];
          return { type: "rect", shape: { x: cs.x, y: ya - bh / 2, width: cs.width, height: yb - ya + bh }, style: { fill: api.value(2) % 2 ? "transparent" : css("--sunk"), opacity: 0.7 } };
        } },
        { type: "custom", encode: { x: [1, 2], y: 0 }, data, renderItem: (params, api) => {
          const y = api.value(0), s = api.coord([api.value(1), y]), e = api.coord([api.value(2), y]), bh = api.size([0, 1])[1] * 0.72, cs = params.coordSys;
          const r = echarts.graphic.clipRectByRect({ x: s[0], y: s[1] - bh / 2, width: Math.max(1.5, e[0] - s[0]), height: bh }, { x: cs.x, y: cs.y, width: cs.width, height: cs.height });
          if (!r) return;
          const m = meta[params.dataIndex];
          return { type: "rect", shape: r, style: m.eta ? { fill: "transparent", stroke: api.visual("color"), lineDash: [3, 2], lineWidth: 1 } : { fill: api.visual("color"), opacity: m.it.running ? 1 : 0.62 } };
        }, markLine: nowLine(now, w) },
      ],
    });
  };

  B.heat = (v, d) => {
    const o = baseOpt(d);
    if (v === "calendar") return Object.assign(o, {
      tooltip: { trigger: "item", confine: true, formatter: (p) => `${esc(p.data[0])} · ${FMT.pct(p.data[1])}` }, legend: { show: false },
      visualMap: { show: false, min: 0, max: 1, inRange: { color: [css("--sunk"), css("--accent")] } },
      calendar: { range: [d.from, d.to], cellSize: ["auto", 22], top: 30, left: 40, right: 10, itemStyle: { borderColor: css("--panel"), borderWidth: 2, color: css("--sunk") }, splitLine: { show: false }, dayLabel: { color: css("--muted"), fontSize: 10, nameMap: d.dayNames }, monthLabel: { color: css("--muted"), nameMap: d.monthNames }, yearLabel: { show: false } },
      series: [{ type: "heatmap", coordinateSystem: "calendar", data: d.days }],
    });
    const hours = [...Array(24).keys()].map((h) => String(h).padStart(2, "0"));
    return Object.assign(o, {
      tooltip: { position: "top", formatter: (p) => `${esc(d.rows[p.data[1]])} ${hours[p.data[0]]}:00 · ${FMT.pct(p.data[2])}` }, legend: { show: false },
      grid: { left: 8, right: 10, top: 8, bottom: 40, containLabel: true },
      xAxis: cAxis(o, hours), yAxis: cAxis(o, d.rows),
      visualMap: { min: 0, max: 1, orient: "horizontal", left: "center", bottom: 0, itemHeight: 120, itemWidth: 8, textStyle: { color: css("--muted"), fontSize: 10 }, formatter: FMT.pct, inRange: { color: [css("--sunk"), css("--c1")] } },
      series: [{ type: "heatmap", data: d.cells, itemStyle: { borderColor: css("--panel"), borderWidth: 1 } }],
    });
  };

  B.road = (v, d, w, el) => {
    const o = baseOpt(d);
    if (v === "flow") {
      el.style.height = "";
      return Object.assign(o, { tooltip: { trigger: "item" }, legend: { show: false }, series: [{ type: "sankey", left: 4, right: 110, top: 10, bottom: 10, nodeGap: 12, emphasis: { focus: "adjacency" },
        label: { color: css("--fg"), fontSize: 11 }, lineStyle: { color: "gradient", opacity: 0.35 }, data: d.flow.nodes.map((n) => ({ name: n })), links: d.flow.links.map((l) => ({ source: l[0], target: l[1], value: l[2] })) }] });
    }
    const rows = d.rows, now = d.now, bars = rows.map((r, i) => (r.head ? null : [i, r.start, r.end, i])).filter(Boolean);
    const col = { done: css("--ok"), running: css("--accent"), approved: css("--accent"), draft: css("--faint") };
    const spans = rows.filter((r) => !r.head), lo = Math.min(now, ...spans.map((r) => r.start)), hi = Math.max(now, ...spans.map((r) => r.end));
    el.style.height = rows.length * 26 + 60 + "px";
    return Object.assign(o, {
      legend: { show: false },
      tooltip: { trigger: "item", confine: true, formatter: (p) => { if (p.seriesIndex) return ""; const r = rows[p.data[3]]; return `<b>${esc(r.name)}</b><br>${lines(r.tip)}`; }, backgroundColor: css("--panel"), borderColor: css("--line"), textStyle: { color: css("--fg"), fontSize: 12 } },
      grid: { left: 8, right: 16, top: 26, bottom: 8, containLabel: true },
      dataZoom: [{ type: "inside", xAxisIndex: 0, filterMode: "none" }],
      xAxis: Object.assign(tAxis(o), { position: "top", min: lo - 86400e3, max: hi + (hi - lo) * 0.22, splitLine: { show: true, lineStyle: { color: css("--line"), opacity: 0.5 } }, axisLabel: Object.assign({}, o._ax.axisLabel, { formatter: dayMonth }) }),
      yAxis: cAxis(o, rows.map((r) => (r.head ? r.head.toUpperCase() : short(r.name, 40))), { inverse: true, axisLabel: { interval: 0, fontSize: 11, color: css("--fg"),
        formatter: (val, i) => (rows[i].head ? `{h|${val}}` : rows[i].critical ? `{c|${val}}` : val), rich: { h: { fontWeight: 600, color: css("--muted"), fontSize: 10.5 }, c: { color: css("--crit"), fontSize: 11 } } } }),
      series: [
        { type: "custom", encode: { x: [1, 2], y: 0 }, data: bars, z: 3, renderItem: (params, api) => {
          const r = rows[bars[params.dataIndex][3]], y = api.value(0), a = api.coord([r.start, y]), b = api.coord([r.end, y]), nx = api.coord([now, y])[0];
          const h = api.size([0, 1])[1] * 0.56, top = a[1] - h / 2, wd = Math.max(3, b[0] - a[0]), k = col[r.kind], op = r.waiting ? 0.5 : 1, ch = [];
          const edge = r.critical ? { stroke: css("--crit"), lineWidth: 2 } : {};
          if (r.kind === "done") ch.push({ type: "rect", shape: { x: a[0], y: top, width: wd, height: h, r: 2 }, style: Object.assign({ fill: k, opacity: 0.55 }, edge) });
          else if (r.kind === "running") {
            ch.push({ type: "rect", shape: { x: a[0], y: top, width: Math.max(2, nx - a[0]), height: h, r: 2 }, style: { fill: k } });
            ch.push({ type: "rect", shape: { x: nx, y: top, width: Math.max(2, b[0] - nx), height: h, r: 2 }, style: Object.assign({ fill: "transparent", stroke: k, lineDash: [3, 2], lineWidth: 1.2 }, edge) });
          } else ch.push({ type: "rect", shape: { x: a[0], y: top, width: wd, height: h, r: 2 }, style: Object.assign({ fill: r.kind === "approved" ? css("--accent-soft") : "transparent", stroke: k, lineWidth: 1.2, lineDash: r.kind === "draft" ? [4, 3] : null, opacity: op }, edge) });
          ch.push({ type: "text", style: { x: b[0] + 6, y: a[1], text: r.text || "", fill: css("--muted"), font: "10.5px IBM Plex Mono, monospace", verticalAlign: "middle", opacity: op } });
          return { type: "group", children: ch };
        }, markLine: nowLine(now, w) },
        { type: "custom", silent: true, z: 2, data: d.links, encode: { x: 1, y: 0 }, tooltip: { show: false }, renderItem: (params, api) => {
          const p = api.coord([api.value(1), api.value(0)]), q = api.coord([api.value(3), api.value(2)]), hot = api.value(4), h = api.size([0, 1])[1] * 0.28, x = p[0] - 3;
          return { type: "polyline", shape: { points: [[x, p[1] + h], [x, q[1]], [q[0], q[1]]] }, style: { fill: null, stroke: hot ? css("--crit") : css("--faint"), lineWidth: hot ? 1.6 : 1, opacity: hot ? 0.9 : 0.7 } };
        } },
      ],
    });
  };

  const quant = (a, p) => a[Math.floor(p * (a.length - 1))];
  B.dur = (v, d) => {
    const o = baseOpt(d), y = cAxis(o, d.names, { inverse: true }), x = vAxis(o, { type: "log", axisLabel: { formatter: FMT.s } });
    const sorted = d.samples.map((a) => [...a].sort((m, n) => m - n));
    if (v === "boxplot") return Object.assign(o, { tooltip: { trigger: "item", confine: true }, legend: { show: false }, xAxis: x, yAxis: y,
      series: [{ type: "boxplot", data: sorted.map((a) => (a.length ? [a[0], quant(a, 0.25), quant(a, 0.5), quant(a, 0.75), a[a.length - 1]] : [])), itemStyle: { color: css("--accent-soft"), borderColor: css("--c1") } }] });
    if (v === "scatter") return Object.assign(o, { tooltip: { trigger: "item", confine: true, formatter: (p) => FMT.s(p.data[0]) }, legend: { show: false }, xAxis: x, yAxis: [y, { type: "value", show: false, inverse: true, min: -0.5, max: d.names.length - 0.5 }],
      series: [{ type: "scatter", yAxisIndex: 1, symbolSize: 5, itemStyle: { opacity: 0.55 }, data: sorted.flatMap((a, i) => a.map((val, j) => [val, i + (((j * 37) % 10) / 10 - 0.45) * 0.8])) }] });
    return Object.assign(o, { tooltip: Object.assign(o.tooltip, { valueFormatter: FMT.s }), xAxis: x, yAxis: y, series: [{ name: "p50", type: "bar", barGap: "-100%", barMaxWidth: 12, data: d.p50, z: 3 }, { name: "p95", type: "bar", barMaxWidth: 12, itemStyle: { opacity: 0.35 }, data: d.p95 }] });
  };

  const limCol = (v) => (v > 85 ? css("--crit") : v > 70 ? css("--warn") : css("--c1"));
  B.limits = (v, d) => {
    const o = baseOpt(d), A = d.names, L = d.vals, n = Math.max(1, A.length);
    if (v === "gauge") return Object.assign(o, { legend: { show: false }, series: A.map((a, i) => ({ type: "gauge", center: [(100 / n) * (i + 0.5) + "%", "58%"], radius: Math.min(42, 170 / n) + "%", startAngle: 210, endAngle: -30, min: 0, max: 100,
      progress: { show: true, width: 8, itemStyle: { color: limCol(L[i]) } }, axisLine: { lineStyle: { width: 8, color: [[1, css("--sunk")]] } }, axisTick: { show: false }, splitLine: { show: false }, axisLabel: { show: false }, pointer: { show: false },
      title: { offsetCenter: [0, "78%"], color: css("--muted"), fontSize: 11 }, detail: { offsetCenter: [0, "5%"], formatter: "{value}%", color: css("--fg"), fontSize: 14, fontFamily: "IBM Plex Mono" }, data: [{ value: L[i], name: a }] })) });
    return Object.assign(o, { legend: { show: false }, tooltip: { show: false }, grid: { left: 8, right: 44, top: 10, bottom: 8, containLabel: true }, xAxis: vAxis(o, { max: 100, axisLabel: { formatter: "{value}%" } }), yAxis: cAxis(o, A, { inverse: true }),
      series: [{ type: "bar", data: A.map(() => 100), barWidth: 14, itemStyle: { color: css("--sunk") }, silent: true },
        { type: "bar", barGap: "-100%", barWidth: 14, data: L.map((x) => ({ value: x, itemStyle: { color: limCol(x) } })), label: { show: true, position: "right", color: css("--fg"), fontSize: 11, formatter: "{c}%" },
          markLine: { silent: true, symbol: "none", lineStyle: { color: css("--warn"), type: "dashed" }, label: { show: false }, data: [{ xAxis: 85 }] } }] });
  };

  B.spark = (v, d) => {
    const pts = d.points || [], last = pts.length ? pts[pts.length - 1][1] : 0;
    const col = d.crit != null && last > d.crit ? css("--crit") : d.warn != null && last > d.warn ? css("--warn") : css("--c1");
    return { animation: false, grid: { left: 0, right: 0, top: 2, bottom: 2 }, xAxis: { type: "time", show: false }, yAxis: { show: false, min: 0, max: d.max || null, scale: !d.max },
      series: [{ type: "line", data: pts, showSymbol: false, silent: true, lineStyle: { width: 1.3, color: col }, areaStyle: { color: col, opacity: 0.14 } }] };
  };

  const hasData = (d) => {
    if (d.kind === "spark") return true;
    if (d.series) return d.series.some((s) => s.data && s.data.length);
    if (d.matrix) return d.matrix.some((r) => r.some((x) => x));
    if (d.vals) return d.vals.length > 0;
    if (d.points) return d.points.length > 0;
    if (d.actors) return d.actors.length > 0;
    if (d.rows) return d.rows.length > 0;
    if (d.cells) return d.cells.length > 0;
    if (d.samples) return d.samples.length > 0;
    return true;
  };

  const views = {}, live = new Set();
  const Chart = {
    mounted() {
      live.add(this);
      this.chart = window.echarts ? window.echarts.init(this.el) : null;
      this.resize = () => this.chart && this.chart.resize();
      window.addEventListener("resize", this.resize);
      this.draw();
    },
    updated() { this.draw(); },
    draw() {
      if (!this.chart || !this.el.dataset.plot) return;
      const d = JSON.parse(this.el.dataset.plot), w = d.words || {}, id = this.el.id, list = d.views || [d.kind];
      if (!list.includes(views[id])) views[id] = list[0];
      this.switcher(id, list, w);
      const o = hasData(d) && B[d.kind] ? B[d.kind](views[id], d, w, this.el) : emptyOpt(w);
      delete o._ax;
      this.chart.setOption(o, true);
      this.chart.resize();
    },
    switcher(id, list, w) {
      const el = document.querySelector(`[data-switch="${id}"]`);
      if (!el) return;
      if (list.length < 2) { el.innerHTML = ""; return; }
      el.className = "seg"; el.setAttribute("role", "group"); el.setAttribute("aria-label", w.view || "");
      el.innerHTML = list.map((v) => `<button type="button" data-v="${esc(v)}" aria-pressed="${v === views[id]}">${esc(w["view_" + v] || v)}</button>`).join("");
      el.onclick = (e) => { const b = e.target.closest("button"); if (!b) return; views[id] = b.dataset.v; this.draw(); };
    },
    destroyed() {
      live.delete(this);
      window.removeEventListener("resize", this.resize);
      if (this.chart) this.chart.dispose();
    },
  };
  const redraw = () => live.forEach((c) => c.draw());

  const theme = () => { try { return localStorage.getItem("lc.theme"); } catch (e) { return null; } };
  if (theme()) document.documentElement.dataset.theme = theme();
  const Theme = {
    mounted() {
      this.el.addEventListener("click", () => {
        const r = document.documentElement, dark = r.dataset.theme ? r.dataset.theme === "dark" : matchMedia("(prefers-color-scheme: dark)").matches;
        r.dataset.theme = dark ? "light" : "dark";
        try { localStorage.setItem("lc.theme", r.dataset.theme); } catch (e) {}
        redraw();
      });
    },
  };
  matchMedia("(prefers-color-scheme: dark)").addEventListener("change", redraw);

  const sorts = new Map();
  const tableKey = (table) => `${location.pathname}#${Array.from(document.querySelectorAll("table")).indexOf(table)}`;
  const cellValue = (row, col) => {
    const cell = row.cells[col];
    if (!cell) return "";
    const text = (cell.dataset.sort ?? cell.textContent).trim();
    const units = { d: 86400, h: 3600, m: 60, s: 1, ms: 0.001 };
    if (/^(\d+(?:\.\d+)?\s*(?:ms|d|h|m|s)\s*)+$/i.test(text)) {
      return Array.from(text.matchAll(/(\d+(?:\.\d+)?)\s*(ms|d|h|m|s)/gi)).reduce((sum, [, n, u]) => sum + Number(n) * units[u.toLowerCase()], 0);
    }
    const n = text.replace(/[\s,$%×]/g, "");
    return n !== "" && !Number.isNaN(Number(n)) ? Number(n) : text.toLowerCase();
  };
  const compare = (a, b) => (typeof a === "number" && typeof b === "number" ? a - b : String(a).localeCompare(String(b), undefined, { numeric: true }));
  const applySort = (table) => {
    const state = sorts.get(tableKey(table)), body = table.tBodies[0];
    if (!state || !body) return;
    table.querySelectorAll("thead th").forEach((th, i) => th.setAttribute("aria-sort", i === state.col ? (state.dir > 0 ? "ascending" : "descending") : "none"));
    const rows = Array.from(body.rows);
    const sorted = rows.map((row, i) => ({ row, i, v: cellValue(row, state.col) })).sort((x, y) => compare(x.v, y.v) * state.dir || x.i - y.i).map((x) => x.row);
    if (sorted.some((row, i) => row !== rows[i])) sorted.forEach((row) => body.appendChild(row));
  };
  document.addEventListener("click", (event) => {
    const th = event.target.closest("table thead th");
    if (!th) return;
    const table = th.closest("table"), key = tableKey(table), col = th.cellIndex, prev = sorts.get(key);
    sorts.set(key, { col, dir: prev && prev.col === col ? -prev.dir : 1 });
    applySort(table);
  });
  let pending = false;
  new MutationObserver(() => {
    if (pending) return;
    pending = true;
    requestAnimationFrame(() => { pending = false; document.querySelectorAll("table").forEach(applySort); });
  }).observe(document.body, { childList: true, subtree: true, characterData: true });

  const token = document.querySelector("meta[name='csrf-token']").getAttribute("content");
  const socket = new window.LiveView.LiveSocket("/live", window.Phoenix.Socket, { params: { _csrf_token: token }, hooks: { Chart, Theme } });
  socket.connect();
  window.liveSocket = socket;
})();
