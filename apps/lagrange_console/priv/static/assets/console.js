(function () {
  const css = (name) => getComputedStyle(document.documentElement).getPropertyValue(name).trim();

  const number = (v, digits) =>
    Number(v).toLocaleString(undefined, { maximumFractionDigits: digits });

  const label = (unit, digits) => (v) => (unit ? `${number(v, digits)} ${unit}` : number(v, digits));

  const option = (title, resolution, points, unit) => ({
    animation: false,
    color: [css("--c1"), css("--c2"), css("--c3")],
    textStyle: { color: css("--fg") },
    grid: { left: 8, right: 16, top: 24, bottom: 8, containLabel: true },
    tooltip: { trigger: "axis", confine: true, valueFormatter: label(unit, 1) },
    xAxis: { type: "time", axisLabel: { color: css("--muted"), hideOverlap: true } },
    yAxis: {
      type: "value",
      max: unit === "%" ? 100 : null,
      axisLabel: { color: css("--muted"), formatter: label(unit, 1) },
      splitLine: { lineStyle: { color: css("--line") } },
    },
    series: [{ name: title || resolution, type: "line", showSymbol: false, data: points }],
  });

  const spark = ({ points }) => ({
    animation: false,
    grid: { left: 0, right: 0, top: 2, bottom: 2 },
    xAxis: { type: "time", show: false },
    yAxis: { type: "value", show: false, scale: true },
    series: [
      { type: "line", showSymbol: false, silent: true, data: points, lineStyle: { width: 1.5, color: css("--c1") } },
    ],
  });

  const scatter = ({ points }) => {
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
          `${p.name}: estimate ${tokens(p.value[0])}, ${p.seriesName} ${tokens(p.value[1])}`,
      },
      xAxis: axis("estimate, tokens (log)"),
      yAxis: axis("actual, tokens (log)"),
      series: [
        {
          type: "line",
          silent: true,
          showSymbol: false,
          data: [[lo, lo], [hi, hi]],
          lineStyle: { color: css("--muted"), width: 1 },
        },
        {
          name: "actual",
          type: "scatter",
          symbolSize: 10,
          itemStyle: { color: css("--ok") },
          data: points.filter((p) => p.done).map(item),
        },
        {
          name: "projected",
          type: "scatter",
          symbolSize: 10,
          itemStyle: { color: "transparent", borderColor: css("--accent"), borderWidth: 1.5 },
          data: points.filter((p) => !p.done).map(item),
        },
      ],
    };
  };

  const gantt = ({ rows, links, now }) => {
    const index = new Map(rows.map((r, i) => [r.name, i]));
    const style = (row, part) => {
      const stroke = row.critical ? css("--crit") : null;
      const width = row.critical ? 2 : 1.2;
      const kinds = {
        done: { fill: css("--ok"), opacity: 0.55, stroke },
        approved: { fill: css("--accent-soft"), stroke: stroke || css("--accent") },
        draft: { fill: "none", stroke: stroke || css("--faint"), lineDash: [4, 3] },
        spent: { fill: css("--accent"), stroke },
        eta: { fill: "none", stroke: stroke || css("--accent"), lineDash: [3, 2] },
      };
      return Object.assign({ lineWidth: width, opacity: row.waiting ? 0.5 : 1 }, kinds[part]);
    };

    const bar = (params, api) => {
      const row = rows[params.dataIndex];
      const y = api.coord([row.start, params.dataIndex])[1];
      const h = api.size([0, 1])[1] * 0.6;
      const rect = (from, to, part) => {
        const x1 = api.coord([from, params.dataIndex])[0];
        const x2 = api.coord([to, params.dataIndex])[0];
        return { type: "rect", shape: { x: x1, y: y - h / 2, width: Math.max(x2 - x1, 2), height: h, r: 2 }, style: style(row, part) };
      };
      const parts =
        row.kind === "running" && now > row.start && now < row.end
          ? [rect(row.start, now, "spent"), rect(now, row.end, "eta")]
          : [rect(row.start, row.end, row.kind === "running" ? "spent" : row.kind)];
      return { type: "group", children: parts };
    };

    const link = (params, api) => {
      const l = links[params.dataIndex];
      const from = rows[index.get(l.from)];
      const to = rows[index.get(l.to)];
      if (!from || !to) return null;
      const [x1, y1] = api.coord([from.end, index.get(l.from)]);
      const [x2, y2] = api.coord([to.start, index.get(l.to)]);
      return {
        type: "polyline",
        shape: { points: [[x1 - 3, y1], [x1 - 3, y2], [x2, y2]] },
        style: { fill: "none", stroke: l.critical ? css("--crit") : css("--faint"), lineWidth: l.critical ? 1.6 : 1 },
      };
    };

    return {
      animation: false,
      textStyle: { color: css("--fg") },
      grid: { left: 8, right: 16, top: 8, bottom: 24, containLabel: true },
      tooltip: {
        trigger: "item",
        confine: true,
        formatter: (p) => {
          const r = rows[p.dataIndex];
          return r && p.seriesName === "changes"
            ? `${r.name}: ${new Date(r.start).toLocaleString()} to ${new Date(r.end).toLocaleString()}`
            : "";
        },
      },
      xAxis: {
        type: "time",
        axisLabel: { color: css("--muted"), hideOverlap: true },
        splitLine: { show: true, lineStyle: { color: css("--line") } },
      },
      yAxis: {
        type: "category",
        inverse: true,
        data: rows.map((r) => ({ value: r.name, textStyle: { color: r.critical ? css("--crit") : css("--fg") } })),
        axisTick: { show: false },
        axisLabel: { fontFamily: css("--mono") },
      },
      series: [
        {
          name: "changes",
          type: "custom",
          renderItem: bar,
          encode: { x: [0, 1], y: 2 },
          data: rows.map((r, i) => [r.start, r.end, i]),
          markLine: {
            silent: true,
            symbol: "none",
            label: { show: false },
            lineStyle: { color: css("--fg"), opacity: 0.45, type: "solid" },
            data: [{ xAxis: now }],
          },
        },
        {
          name: "links",
          type: "custom",
          silent: true,
          renderItem: link,
          encode: { x: [0, 2], y: [1, 3] },
          data: links.map((l) => [(rows[index.get(l.from)] || {}).end, index.get(l.from), (rows[index.get(l.to)] || {}).start, index.get(l.to)]),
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
      this.handleEvent("chart-load", ({ id, title, resolution, points, unit }) => {
        if (id !== this.el.dataset.chart) return;
        this.points = points;
        if (this.chart) this.chart.setOption(option(title, resolution, points, unit), true);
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
      if (this.chart && plots[spec.kind]) this.chart.setOption(plots[spec.kind](spec), true);
    },
    destroyed() {
      window.removeEventListener("resize", this.resize);
      if (this.chart) this.chart.dispose();
    },
  };

  const token = document.querySelector("meta[name='csrf-token']").getAttribute("content");
  const socket = new window.LiveView.LiveSocket("/live", window.Phoenix.Socket, {
    params: { _csrf_token: token },
    hooks: { Chart },
  });
  socket.connect();
  window.liveSocket = socket;
})();
