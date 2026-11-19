defmodule LagrangeApp.ProbeFindingsTest do
  @moduledoc "Each probe finding carries its rule id and fix, and every rule is in the usage rules (`platform/FR-313`)."
  use ExUnit.Case, async: false

  alias LagrangeApp.Probe.Rule

  @drawn %{
    app: :probe_drawn,
    web: LagrangeApp.ProbeDrawnWeb,
    endpoint: LagrangeApp.ProbeDrawnWeb.Endpoint,
    repo: nil,
    accounts: nil
  }

  @usage_rules Path.expand("../../usage-rules.md", __DIR__)

  @tag scenario: "platform/FR-313/S1"
  test "a form whose input is named id says its rule and the input to rename" do
    start_supervised!(LagrangeApp.ProbeDrawnWeb.Endpoint)

    {_submitted, findings} = LagrangeApp.Probe.findings(:create_task, @drawn)

    assert [finding] = Enum.filter(findings, &(&1["check"] == "form"))
    assert finding["rule"] == :form_input
    assert finding["rule"] in Rule.rules()
    assert finding["fix"] == "rename the input id to title, or add an input named title"
    refute finding["fix"] =~ "\n"
  end

  @tag scenario: "platform/FR-313/S2"
  test "every rule has its row in the usage rules" do
    rules = File.read!(@usage_rules)

    for rule <- Rule.rules() do
      assert rules =~ "| `#{rule}` |",
             "the rule #{rule} has no row in packages/lagrange_app/usage-rules.md; add the table of LagrangeApp.Probe.Rule.table/0"
    end

    assert rules =~ Rule.table(),
           "the rule table in packages/lagrange_app/usage-rules.md differs from LagrangeApp.Probe.Rule.table/0"
  end
end
