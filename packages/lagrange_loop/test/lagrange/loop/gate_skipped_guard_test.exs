# protects: coding-loop/FR-525 a guard step the gate skipped behind an earlier red is no gaming; a guard step that failed is
defmodule Lagrange.Loop.GateSkippedGuardTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Gate

  @tag subject: "Lagrange.Loop.Gate.parse/2"
  test "readonly skipped behind a red deps_own does not mark the check gaming" do
    out = """
    precommit:
      deps_own           FAILED                       0.1
      compile            skipped, deps_own failed     0.0
      readonly           skipped, deps_own, compile failed   0.0

    failed steps:
      deps_own:
        deps_own:
          deps is a link to /w/deps, shared with another checkout
    ** (Mix) precommit: 1 failed, 2 skipped: deps_own, compile, readonly
    """

    check = Gate.parse(out, 1)

    assert %{passed: false, gaming: false} = check
    assert "deps_own" in check.failing
  end

  @tag subject: "Lagrange.Loop.Gate.parse/2"
  test "a readonly step that failed still marks the check gaming" do
    out = """
    precommit:
      readonly           FAILED                       0.1

    readonly failed:
    config/readonly_paths.txt names test/a_test.exs
    ** (Mix) precommit: 1 failed, 0 skipped: readonly
    """

    assert %{passed: false, gaming: true, failing: ["readonly"]} = Gate.parse(out, 1)
  end
end
