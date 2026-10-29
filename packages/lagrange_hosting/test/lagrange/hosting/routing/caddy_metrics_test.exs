defmodule Lagrange.Hosting.Routing.CaddyMetricsTest do
  @moduledoc """
  The parser refuses rather than reporting silence.

  ## What every test here is really guarding

  One caller reads this, and it decides whether a sandbox keeps running. The
  difference between `{:ok, %{}}` and `{:error, _}` is the difference between
  "no hostname was requested" and "I could not tell", and those two produce
  opposite correct actions. A parser that collapses them hands the sweep a
  confident wrong answer, and the sweep has no way to notice.

  So the assertions below are mostly *negative*: `refute match?({:ok, _}, ...)`
  on every shape that is not an answer. A test that only checked the happy path
  would pass against a parser that returns an empty map for all of them.
  """
  use ExUnit.Case, async: true
  # guards: routing requirement: activity is counted per hostname off the request path

  alias Lagrange.Hosting.Routing.CaddyMetrics

  @sample """
  # HELP caddy_http_requests_total Counter of HTTP(S) requests made.
  # TYPE caddy_http_requests_total counter
  caddy_http_requests_total{code="200",handler="reverse_proxy",host="a.example.com",method="GET",server="srv0"} 3
  caddy_http_requests_total{code="404",handler="reverse_proxy",host="a.example.com",method="GET",server="srv0"} 1
  caddy_http_requests_total{code="200",handler="reverse_proxy",host="b.example.com",method="POST",server="srv0"} 7
  caddy_http_request_duration_seconds_count{host="a.example.com"} 4
  """

  describe "reading counts" do
    @tag subject:
           "Lagrange.Hosting.Routing.CaddyMetrics/entry-per-hostname-summed-across-every-other"
    test "one entry per hostname, summed across every other label" do
      # `code`, `method` and `handler` split one hostname into many series. The
      # question asked of the result is only "is this larger than last time", so
      # the sum is the host's traffic and the breakdown is noise.
      assert {:ok, counts} = CaddyMetrics.parse(@sample)
      assert counts == %{"a.example.com" => 4, "b.example.com" => 7}
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/comments-blank-lines-samples"
    test "comments and blank lines are not samples" do
      assert {:ok, %{"a.example.com" => 4}} =
               CaddyMetrics.parse("\n" <> @sample <> "\n\n# trailing comment\n")
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/trailing-timestamp-does-become-value"
    test "a trailing timestamp does not become the value" do
      # Exposition permits `name{labels} value timestamp`. Reading the last
      # field would make every count a millisecond epoch -- enormous, always
      # increasing, and therefore silently reporting every host as busy.
      text = ~s|caddy_http_requests_total{host="a.example.com"} 12 1700000000000\n|

      assert {:ok, %{"a.example.com" => 12}} = CaddyMetrics.parse(text)
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/float-value-accepted"
    test "a float value is accepted" do
      text = ~s|caddy_http_requests_total{host="a.example.com"} 12.0\n|

      assert {:ok, %{"a.example.com" => 12.0}} = CaddyMetrics.parse(text)
    end

    @tag subject:
           "Lagrange.Hosting.Routing.CaddyMetrics/label-value-containing-escaped-quote-does-break"
    test "a label value containing an escaped quote does not break the host" do
      text =
        ~s|caddy_http_requests_total{handler="a\\"b",host="a.example.com",code="200"} 5\n|

      assert {:ok, %{"a.example.com" => 5}} = CaddyMetrics.parse(text)
    end

    @tag subject:
           "Lagrange.Hosting.Routing.CaddyMetrics/metric-name-host-label-configurable-without-release"
    test "the metric name and host label are configurable without a release" do
      text = ~s|other_metric{vhost="a.example.com"} 2\n|

      assert {:ok, %{"a.example.com" => 2}} =
               CaddyMetrics.parse(text, metric: "other_metric", host_label: "vhost")
    end
  end

  describe "⚠️ every ambiguity is an error, and never an empty map (D5)" do
    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/unparseable-text"
    test "unparseable text" do
      # An HTML error page from something that is not Caddy, a proxy's own 502,
      # or a truncated read. None of them is an observation of no traffic.
      assert {:error, :unparseable} = CaddyMetrics.parse("<html><body>502</body></html>")
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/empty-body"
    test "an empty body" do
      assert {:error, :unparseable} = CaddyMetrics.parse("")
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/body-text-all"
    test "a body that is not text at all" do
      assert {:error, :unparseable} = CaddyMetrics.parse(nil)
      assert {:error, :unparseable} = CaddyMetrics.parse(%{})
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/metric-absent-distinguishable-traffic"
    test "the metric is absent, and that is distinguishable from no traffic" do
      # A real exposition body from a Caddy whose metric names moved. Plenty of
      # samples, none of them ours.
      text = """
      # TYPE go_goroutines gauge
      go_goroutines 24
      process_open_fds 19
      """

      assert {:error, :metric_absent} = CaddyMetrics.parse(text)
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/metric-present-host-label"
    test "the metric is present with no host label" do
      # ⚠️ The likeliest production failure: per-host metrics are a Caddy
      # *configuration option*, and a deployment without them exposes this body.
      # A parser answering `{:ok, %{}}` would report the entire fleet idle.
      text = """
      # TYPE caddy_http_requests_total counter
      caddy_http_requests_total{code="200",handler="reverse_proxy",server="srv0"} 91
      """

      assert {:error, :host_label_absent} = CaddyMetrics.parse(text)
    end

    @tag subject:
           "Lagrange.Hosting.Routing.CaddyMetrics/our-metric-value-number-halts-whole-parse"
    test "our metric with a value that is not a number halts the whole parse" do
      # Skipping the line would under-count the host, and under-counting is the
      # direction that stops a sandbox. The shape is not what this understands,
      # so it says so.
      text = """
      caddy_http_requests_total{host="a.example.com"} 3
      caddy_http_requests_total{host="b.example.com"} banana
      """

      assert {:error, :unparseable} = CaddyMetrics.parse(text)
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/nan-rejected-rather-than-counted"
    test "NaN is rejected rather than counted" do
      # ⚠️ Prometheus admits `NaN` as a float value. Every comparison against it
      # is false, so a host whose counter is `NaN` would read as never
      # increasing -- which reads as idle, forever.
      text = ~s|caddy_http_requests_total{host="a.example.com"} NaN\n|

      assert {:error, :unparseable} = CaddyMetrics.parse(text)
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/refusal-ever-ok-tuple"
    test "no refusal is ever an ok tuple" do
      # The property, stated once over every refusing input above. A future
      # change that made any of them "succeed emptily" would pass each
      # individual assertion's shape and fail here.
      for text <- [
            "",
            "<html></html>",
            "go_goroutines 24\n",
            ~s|caddy_http_requests_total{server="srv0"} 91\n|,
            ~s|caddy_http_requests_total{host="a.example.com"} NaN\n|
          ] do
        refute match?({:ok, _}, CaddyMetrics.parse(text)),
               "parsing #{inspect(text)} produced an ok tuple; " <>
                 "an ok tuple means 'these hosts had this much traffic'"
      end
    end
  end

  describe "the refusals are distinguishable from each other" do
    @tag subject: "Lagrange.Hosting.Routing.CaddyMetrics/three-reasons-three-atoms"
    test "three reasons, three atoms" do
      # An operator's next step differs for each: fix the proxy, follow Caddy's
      # rename, or turn per-host metrics on. One generic `:error` would tell
      # them only that idle-stop has stopped working.
      assert {:error, :unparseable} = CaddyMetrics.parse("nonsense that is not exposition {")
      assert {:error, :metric_absent} = CaddyMetrics.parse("go_goroutines 24\n")

      assert {:error, :host_label_absent} =
               CaddyMetrics.parse(~s|caddy_http_requests_total{server="srv0"} 91\n|)
    end
  end
end
