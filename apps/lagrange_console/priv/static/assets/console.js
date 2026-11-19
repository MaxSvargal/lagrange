(function () {
  const css = (name) => getComputedStyle(document.documentElement).getPropertyValue(name).trim();

  const option = (title, resolution, points) => ({
    animation: false,
    color: [css("--c1"), css("--c2"), css("--c3")],
    textStyle: { color: css("--fg") },
    grid: { left: 8, right: 16, top: 24, bottom: 8, containLabel: true },
    tooltip: { trigger: "axis", confine: true },
    xAxis: { type: "time", axisLabel: { color: css("--muted"), hideOverlap: true } },
    yAxis: { type: "value", axisLabel: { color: css("--muted") }, splitLine: { lineStyle: { color: css("--line") } } },
    series: [{ name: title || resolution, type: "line", showSymbol: false, data: points }],
  });

  const Chart = {
    mounted() {
      this.points = [];
      this.chart = window.echarts ? window.echarts.init(this.el, null, { renderer: "canvas" }) : null;
      this.resize = () => this.chart && this.chart.resize();
      window.addEventListener("resize", this.resize);
      this.handleEvent("chart-load", ({ id, title, resolution, points }) => {
        if (id !== this.el.dataset.chart) return;
        this.points = points;
        if (this.chart) this.chart.setOption(option(title, resolution, points), true);
      });
      this.handleEvent("chart-append", ({ id, points }) => {
        if (id !== this.el.dataset.chart || points.length === 0) return;
        this.points = this.points.concat(points);
        if (this.chart) this.chart.setOption({ series: [{ data: this.points }] });
      });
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
