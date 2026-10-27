defmodule LagrangeAdminWeb.FormatTest do
  # guards: the admin pages' shared formatters
  @moduledoc """
  The shared amount, duration, rate and tone helpers read exactly as each
  page's own helper did, with that page's word for a missing value.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- each admin page reads amounts, durations and rates alike

  alias LagrangeAdminWeb.Format

  describe "duration/2" do
    @tag subject: "LagrangeAdminWeb.Format/switches-unit-at-a-second-and-at"
    test "switches unit at a second and at a minute" do
      assert Format.duration(0) == "0 ms"
      assert Format.duration(999) == "999 ms"
      assert Format.duration(999.4) == "999 ms"
      assert Format.duration(1000) == "1.0 s"
      assert Format.duration(1500) == "1.5 s"
      assert Format.duration(59_999) == "60.0 s"
      assert Format.duration(60_000) == "1.0 min"
      assert Format.duration(95_000) == "1.6 min"
    end

    @tag subject: "LagrangeAdminWeb.Format/a-missing-value-reads-as-the-page"
    test "a missing value reads as the page's word" do
      assert Format.duration(nil) == "—"
      assert Format.duration(nil, empty: "no data") == "no data"
    end
  end

  describe "percent/2" do
    @tag subject: "LagrangeAdminWeb.Format/a-0-1-rate-to-one-decimal"
    test "a 0..1 rate to one decimal" do
      assert Format.percent(0.0) == "0.0%"
      assert Format.percent(0) == "0.0%"
      assert Format.percent(0.5) == "50.0%"
      assert Format.percent(1) == "100.0%"
      assert Format.percent(0.12345) == "12.3%"
      assert Format.percent(nil) == "—"
      assert Format.percent(nil, empty: "no data") == "no data"
    end
  end

  describe "usd/2" do
    @tag subject: "LagrangeAdminWeb.Format/a-number-to-the-cent-a-decimal"
    test "a number to the cent, a Decimal at its scale, a string as written" do
      assert Format.usd(0.07) == "$0.07"
      assert Format.usd(2.5) == "$2.50"
      assert Format.usd(3) == "$3.00"
      assert Format.usd(Decimal.new("2.5")) == "$2.5"
      assert Format.usd(Decimal.new("1.250")) == "$1.250"
      assert Format.usd("0.070000") == "$0.070000"
      assert Format.usd(nil) == "—"
      assert Format.usd(nil, empty: "none") == "none"
    end
  end

  @page_helpers [
    {"performance_live percent", :percent, [empty: "no data"],
     [{nil, "no data"}, {0.0, "0.0%"}, {0.25, "25.0%"}, {1.0, "100.0%"}]},
    {"performance_live duration", :duration, [empty: "no data"],
     [{nil, "no data"}, {400, "400 ms"}, {1500, "1.5 s"}, {95_000, "1.6 min"}]},
    {"experiment_live/page usd", :usd, [empty: "no data"],
     [{nil, "no data"}, {0.0, "$0.00"}, {1.234, "$1.23"}]},
    {"replay_live/page duration", :duration, [empty: "no data"],
     [{nil, "no data"}, {1500, "1.5 s"}, {120_000, "2.0 min"}]},
    {"plan_cap_live usd", :usd, [empty: "none"],
     [{nil, "none"}, {Decimal.new("2.5"), "$2.5"}, {Decimal.new("10"), "$10"}]},
    {"capture_live/components cost", :usd, [], [{nil, "—"}, {0.1, "$0.10"}, {12, "$12.00"}]},
    {"run_live/page cost", :usd, [], [{nil, "—"}, {"0.07", "$0.07"}]}
  ]

  @tag subject: "LagrangeAdminWeb.Format/each-page-s-helper-reads-the-same"
  test "each page's helper reads the same through the shared one" do
    for {page, helper, opts, cases} <- @page_helpers, {input, expected} <- cases do
      assert apply(Format, helper, [input, opts]) == expected, "#{page}(#{inspect(input)})"
    end
  end

  @page_tones [
    {"run_live/page badge",
     [
       completed: :success,
       failed: :error,
       cancelled: :warning,
       expired: :warning,
       admitted: :info,
       running: :info,
       awaiting_input: :info,
       stranded: :info,
       paused: :warning
     ]},
    {"template_live/page state_badge", [published: :success, draft: :warning, retired: :neutral]},
    {"tenant_live/badges state_class",
     [active: :success, suspended: :warning, offboarding: :error, provisioning: :neutral]},
    {"capture_live/progress stage_class",
     [done: :success, current: :info, failed: :error, abandoned: :warning, pending: :neutral]},
    {"capture_live/progress page_class",
     [done: :success, current: :info, failed: :error, paused: :warning, waiting: :neutral]},
    {"capture_live/components outcome_class",
     [kept: :success, reverted: :warning, failed: :error, written: :neutral]}
  ]

  @tag subject: "LagrangeAdminWeb.Format/every-state-a-page-s-colour-map"
  test "every state a page's colour map names keeps its colour" do
    for {map, states} <- @page_tones, {state, tone} <- states do
      assert Format.tone(state) == tone, "#{map}: #{state}"
    end
  end
end
