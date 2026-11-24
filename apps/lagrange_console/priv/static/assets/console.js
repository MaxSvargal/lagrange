(function () {
  const css = (name) => getComputedStyle(document.documentElement).getPropertyValue(name).trim();

  const lang = () => document.documentElement.lang || "en";

  const number = (v, digits) =>
    new Intl.NumberFormat(lang(), { maximumFractionDigits: digits }).format(Number(v));

  const moment = (options) => (ms) => new Intl.DateTimeFormat(lang(), options).format(new Date(ms));

  const clock = moment({ hour: "2-digit", minute: "2-digit", hourCycle: "h23", timeZone: "UTC" });
  const midnight = moment({ month: "short", day: "numeric", timeZone: "UTC" });
  const tick = (ms) => (ms % 86400000 === 0 ? midnight(ms) : clock(ms));

  const label = (unit, digits) => (v) => (unit ? `${number(v, digits)} ${unit}` : number(v, digits));

  const option = (title, resolution, points, unit, words) => {
    const shown = (words && words[`unit_${unit}`]) || unit;
    return {
    animation: false,
    color: [css("--c1"), css("--c2"), css("--c3")],
    textStyle: { color: css("--fg") },
    grid: { left: 8, right: 16, top: 24, bottom: 8, containLabel: true },
    tooltip: { trigger: "axis", confine: true, valueFormatter: label(shown, 1) },
    xAxis: { type: "time", axisLabel: { color: css("--muted"), hideOverlap: true, formatter: tick } },
    yAxis: {
      type: "value",
      max: unit === "%" ? 100 : null,
      axisLabel: { color: css("--muted"), formatter: label(shown, 1) },
      splitLine: { lineStyle: { color: css("--line") } },
    },
    series: [{ name: title || resolution, type: "line", showSymbol: false, data: points }],
    };
  };

  const spark = ({ points }) => ({
    animation: false,
    grid: { left: 0, right: 0, top: 2, bottom: 2 },
    xAxis: { type: "time", show: false },
    yAxis: { type: "value", show: false, scale: true },
    series: [
      { type: "line", showSymbol: false, silent: true, data: points, lineStyle: { width: 1.5, color: css("--c1") } },
    ],
  });

  const scatter = ({ points, words }) => {
    const values = points.flatMap((p) => [p.estimate, p.value]);
    const lo = Math.min(...values) / 1.5;
    const hi = Math.max(...values) * 1.5;
    const tokens = (v) => number(v, 0);
    const item = (p) => ({ name: p.name, value: [p.estimate, p.value] });
    const axis = (name) => ({
      type: "log",
      name,
      nameLocation: "middle",
      nameGap: 28,
      min: lo,
      max: hi,
      axisLabel: { color: css("--muted"), formatter: tokens, hideOverlap: true },
      nameTextStyle: { color: css("--muted") },
      splitLine: { lineStyle: { color: css("--line") } },
    });

    return {
      animation: false,
      textStyle: { color: css("--fg") },
      grid: { left: 16, right: 16, top: 16, bottom: 36, containLabel: true },
      tooltip: {
        trigger: "item",
        confine: true,
        formatter: (p) =>
          `${p.name}: ${words.estimate} ${tokens(p.value[0])}, ${p.seriesName} ${tokens(p.value[1])}`,
      },
      xAxis: axis(words.estimate_axis),
      yAxis: axis(words.actual_axis),
      series: [
        {
          type: "line",
          silent: true,
          showSymbol: false,
          data: [[lo, lo], [hi, hi]],
          lineStyle: { color: css("--muted"), width: 1 },
        },
        {
          name: words.actual,
          type: "scatter",
          symbolSize: 10,
          itemStyle: { color: css("--ok") },
          data: points.filter((p) => p.done).map(item),
        },
        {
          name: words.projected,
          type: "scatter",
          symbolSize: 10,
          itemStyle: { color: "transparent", borderColor: css("--accent"), borderWidth: 1.5 },
          data: points.filter((p) => !p.done).map(item),
        },
      ],
    };
  };

  const short = (text, max) => (text.length > max ? text.slice(0, max - 1) + "…" : text);

  const gantt = ({ rows, links, now, shown, words }, el) => {
    const index = new Map(rows.map((r, i) => [r.name, i]));
    const max = el.clientWidth < 600 ? 22 : 44;
    const style = (row, part) => {
      const edge = row.critical ? { stroke: css("--crit"), lineWidth: 2 } : {};
      const kinds = {
        done: { fill: css("--ok"), opacity: 0.55 },
        approved: { fill: css("--accent-soft"), stroke: css("--accent"), lineWidth: 1.2 },
        draft: { fill: "transparent", stroke: css("--faint"), lineWidth: 1.2, lineDash: [4, 3] },
        spent: { fill: css("--accent") },
        eta: { fill: "transparent", stroke: css("--accent"), lineWidth: 1.2, lineDash: [3, 2] },
      };
      return Object.assign({ opacity: row.waiting ? 0.5 : 1 }, kinds[part], edge);
    };

    const bar = (params, api) => {
      const row = rows[params.dataIndex];
      const y = api.coord([row.start, params.dataIndex])[1];
      const h = api.size([0, 1])[1] * 0.56;
      const rect = (from, to, part) => {
        const x1 = api.coord([from, 0])[0];
        const x2 = api.coord([to, 0])[0];
        return { type: "rect", shape: { x: x1, y: y - h / 2, width: Math.max(x2 - x1, 3), height: h, r: 2 }, style: style(row, part) };
      };
      const parts =
        row.kind === "running" && now > row.start && now < row.end
          ? [rect(row.start, now, "spent"), rect(now, row.end, "eta")]
          : [rect(row.start, row.end, row.kind === "running" ? "spent" : row.kind)];
      return { type: "group", children: parts };
    };

    const link = (params, api) => {
      const [x1, y1] = api.coord([api.value(0), api.value(1)]);
      const [x2, y2] = api.coord([api.value(2), api.value(3)]);
      const hot = api.value(4);
      return {
        type: "polyline",
        shape: { points: [[x1 - 3, y1], [x1 - 3, y2], [x2, y2]] },
        style: { fill: null, stroke: hot ? css("--crit") : css("--faint"), lineWidth: hot ? 1.6 : 1, opacity: hot ? 0.9 : 0.7 },
      };
    };

    const day = moment({ month: "short", day: "numeric", hour: "2-digit", minute: "2-digit", hourCycle: "h23", timeZone: "UTC" });
    const date = moment({ month: "short", day: "numeric", timeZone: "UTC" });
    const scroll = rows.length > shown;
    const ctx = document.createElement("canvas").getContext("2d");
    ctx.font = `11px ${css("--sans") || "sans-serif"}`;
    const left = 16 + Math.max(0, ...rows.map((r) => ctx.measureText(short(r.name, max)).width));

    return {
      animation: false,
      textStyle: { color: css("--fg"), fontFamily: css("--sans") },
      grid: { left, right: scroll ? 24 : 16, top: 26, bottom: 8 },
      tooltip: {
        trigger: "item",
        confine: true,
        backgroundColor: css("--panel"),
        borderColor: css("--line"),
        textStyle: { color: css("--fg"), fontSize: 12 },
        formatter: (p) => {
          const r = p.seriesName === "changes" && rows[p.value[2]];
          return r ? `<b>${r.name}</b><br>${words[r.kind] || r.kind}${r.critical ? ` · ${words.critical}` : ""}${r.waiting ? ` · ${words.waiting}` : ""}<br>${day(r.start)} → ${day(r.end)}` : "";
        },
      },
      dataZoom: scroll
        ? [
            { type: "slider", yAxisIndex: 0, right: 4, width: 12, startValue: 0, endValue: shown - 1, zoomLock: true, showDetail: false, brushSelect: false, filterMode: "empty", borderColor: "transparent", fillerColor: css("--sunk"), handleSize: 0, showDataShadow: false },
            { type: "inside", yAxisIndex: 0, zoomOnMouseWheel: false, moveOnMouseWheel: true, moveOnMouseMove: false, filterMode: "empty" },
          ]
        : [],
      xAxis: {
        type: "time",
        position: "top",
        axisLabel: { color: css("--muted"), hideOverlap: true, fontSize: 10.5, formatter: date },
        axisLine: { show: false },
        splitLine: { show: true, lineStyle: { color: css("--line"), opacity: 0.5 } },
      },
      yAxis: {
        type: "category",
        inverse: true,
        data: rows.map((r) => r.name),
        axisTick: { show: false },
        axisLine: { lineStyle: { color: css("--line") } },
        axisLabel: {
          interval: 0,
          fontSize: 11,
          color: css("--fg"),
          formatter: (v, i) => (rows[i] && rows[i].critical ? `{c|${short(v, max)}}` : short(v, max)),
          rich: { c: { color: css("--crit"), fontSize: 11 } },
        },
      },
      series: [
        {
          name: "changes",
          type: "custom",
          renderItem: bar,
          encode: { x: [0, 1], y: 2 },
          data: rows.map((r, i) => [r.start, r.end, i]),
          clip: true,
          z: 3,
          markLine: {
            silent: true,
            symbol: "none",
            label: { formatter: words.now, color: css("--muted"), fontSize: 10 },
            lineStyle: { color: css("--fg"), opacity: 0.45, type: "solid" },
            data: [{ xAxis: now }],
          },
        },
        {
          name: "links",
          type: "custom",
          silent: true,
          clip: true,
          z: 2,
          tooltip: { show: false },
          renderItem: link,
          encode: { x: [0, 2], y: [1, 3] },
          data: links
            .filter((l) => index.has(l.from) && index.has(l.to))
            .map((l) => [rows[index.get(l.from)].end, index.get(l.from), rows[index.get(l.to)].start, index.get(l.to), l.critical ? 1 : 0]),
        },
      ],
    };
  };

  const plots = { spark, scatter, gantt };

  const Chart = {
    mounted() {
      this.points = [];
      this.chart = window.echarts ? window.echarts.init(this.el, null, { renderer: "canvas" }) : null;
      this.resize = () => this.chart && this.chart.resize();
      window.addEventListener("resize", this.resize);
      if (this.el.dataset.plot) return this.plot();
      this.handleEvent("chart-load", ({ id, title, resolution, points, unit, words }) => {
        if (id !== this.el.dataset.chart) return;
        this.points = points;
        if (this.chart) this.chart.setOption(option(title, resolution, points, unit, words), true);
      });
      this.handleEvent("chart-append", ({ id, points }) => {
        if (id !== this.el.dataset.chart || points.length === 0) return;
        this.points = this.points.concat(points);
        if (this.chart) this.chart.setOption({ series: [{ data: this.points }] });
      });
    },
    updated() {
      if (this.el.dataset.plot) this.plot();
    },
    plot() {
      const spec = JSON.parse(this.el.dataset.plot);
      if (this.chart && plots[spec.kind]) this.chart.setOption(plots[spec.kind](spec, this.el), true);
    },
    destroyed() {
      window.removeEventListener("resize", this.resize);
      if (this.chart) this.chart.dispose();
    },
  };

  const sorts = new Map();
  const tableKey = (table) =>
    `${location.pathname}#${Array.from(document.querySelectorAll("table")).indexOf(table)}`;

  const cellValue = (row, col) => {
    const cell = row.cells[col];
    if (!cell) return "";
    const text = (cell.dataset.sort ?? cell.textContent).trim();
    const units = { d: 86400, h: 3600, m: 60, s: 1, ms: 0.001 };
    const parts = text.match(/^(\d+(?:\.\d+)?\s*(?:ms|d|h|m|s)\s*)+$/i);
    if (parts) {
      return Array.from(text.matchAll(/(\d+(?:\.\d+)?)\s*(ms|d|h|m|s)/gi)).reduce(
        (sum, [, n, u]) => sum + Number(n) * units[u.toLowerCase()],
        0,
      );
    }
    const number = text.replace(/[\s,$%×]/g, "");
    return number !== "" && !Number.isNaN(Number(number)) ? Number(number) : text.toLowerCase();
  };

  const compare = (a, b) =>
    typeof a === "number" && typeof b === "number"
      ? a - b
      : String(a).localeCompare(String(b), undefined, { numeric: true });

  const applySort = (table) => {
    const state = sorts.get(tableKey(table));
    const body = table.tBodies[0];
    if (!state || !body) return;
    table.querySelectorAll("thead th").forEach((th, i) => {
      th.setAttribute("aria-sort", i === state.col ? (state.dir > 0 ? "ascending" : "descending") : "none");
    });
    const rows = Array.from(body.rows);
    const sorted = rows
      .map((row, i) => ({ row, i, v: cellValue(row, state.col) }))
      .sort((x, y) => compare(x.v, y.v) * state.dir || x.i - y.i)
      .map((x) => x.row);
    if (sorted.some((row, i) => row !== rows[i])) sorted.forEach((row) => body.appendChild(row));
  };

  document.addEventListener("click", (event) => {
    const th = event.target.closest("table thead th");
    if (!th) return;
    const table = th.closest("table");
    const key = tableKey(table);
    const col = th.cellIndex;
    const prev = sorts.get(key);
    sorts.set(key, { col, dir: prev && prev.col === col ? -prev.dir : 1 });
    applySort(table);
  });

  let pending = false;
  new MutationObserver(() => {
    if (pending) return;
    pending = true;
    requestAnimationFrame(() => {
      pending = false;
      document.querySelectorAll("table").forEach(applySort);
    });
  }).observe(document.body, { childList: true, subtree: true, characterData: true });

  const token = document.querySelector("meta[name='csrf-token']").getAttribute("content");
  const socket = new window.LiveView.LiveSocket("/live", window.Phoenix.Socket, {
    params: { _csrf_token: token },
    hooks: { Chart },
  });
  socket.connect();
  window.liveSocket = socket;
})();
