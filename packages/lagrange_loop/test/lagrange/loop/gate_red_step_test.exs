defmodule Lagrange.Loop.GateRedStepTest do
  # protects: coding-loop/FR-1672, a red gate whose log shows a red step is
  # judged by that step and its first lines; only a log with no red step is a
  # harness fault.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Gate

  @moduletag scenario: "coding-loop/FR-1672/S1"

  @fixtures Path.expand("../../fixtures/loop/gates", __DIR__)

  defp fixture(name), do: File.read!(Path.join(@fixtures, name))

  test "the change 234 log names its rows' source and first rows after the rerun here" do
    check = Gate.parse(fixture("seat_output_cyrillic_rows.txt"), 1)

    assert %{environment: :seat_output, red_step: %{step: "config/cyrillic_baseline.tsv"}} =
             check

    named = Gate.named(check)

    assert %{environment: nil, failing: ["config/cyrillic_baseline.tsv"], passed: false} = named
    assert [%{owner: :agent, message: message}] = named.findings
    assert message =~ "access_groups_live.ex raised to 37 from 36"
    assert message |> String.split("\n") |> length() == 6
    refute message =~ "dashes: clean"
  end

  test "a seatless product red with violation rows is a finding, not a harness fault" do
    out =
      "dashes: clean\n.gatehouse.exs: a read-only path changed in an agent branch\nviolations: 1\n"

    assert %{environment: nil, failing: [step], findings: [%{message: message}]} =
             Gate.parse(out, 1)

    assert step == "violations: 1"
    assert message =~ ".gatehouse.exs: a read-only path"
  end

  test "a product step that names itself in its count is named so" do
    out = "a.ex: 2 lines over\nresher.lint.cyrillic: violations: 1\n"

    assert %{failing: ["resher.lint.cyrillic"]} = Gate.parse(out, 1)
  end

  test "a failed test lane names the lane and the first failing test" do
    out = """
      1) test a thing (ATest)
         test/a_test.exs:12
         ** (MatchError) no match
      test-5of8 FAILED (2), full log at /tmp/gl-1/test-5of8.log
    ** (Mix) the suite failed in: test-5of8
    """

    assert %{failing: ["tests: test-5of8"], findings: [%{message: message}]} =
             Gate.parse(out, 1)

    assert message =~ "test/a_test.exs:12"
  end

  test "a refusal before the first step names the refusal and its reason" do
    out = """
    prepush: the local main is at aaa and origin/main is at bbb, ahead of it
    ** (Mix) prepush refused before its first step: the base is not the mirror's
    """

    assert %{failing: ["refused before its first step"], findings: [%{message: message}]} =
             Gate.parse(out, 1)

    assert message =~ "the local main is at aaa"
  end

  test "the lane gate's red line names the step" do
    out = "lane-gate: red step dead_paths: ops/baselines/memory.tsv:10: stale_row\n"

    assert %{failing: ["dead_paths"]} = Gate.parse(out, 1)
  end

  test "a seat output with no red step is still a harness fault after the rerun" do
    out = "lane-gate: seat 1 of demo runs tree abc in lagrange-runs.slice as u\nboom\n"

    check = Gate.parse(out, 1)

    refute Map.has_key?(check, :red_step)
    assert %{environment: :harness, findings: []} = Gate.named(check)
    assert %{environment: :harness} = Gate.parse("boom\n", 1)
  end
end
