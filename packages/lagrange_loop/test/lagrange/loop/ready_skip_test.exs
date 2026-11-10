defmodule Lagrange.Loop.ReadySkipTest do
  # protects: the loop starts no model turn for a task whose Verify names a Mix task the base does not define (verification/FR-1178)
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Status

  @tag scenario: "verification/FR-1178/S6"
  test "verification/FR-1178/S6 a task naming an undefined Mix task is skipped before a turn, the next task runs",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{
          tasks:
            tasks([
              "1.1 Count it. Verify `mix gatehouse.flake x --load 2` passes.",
              "1.2 Build it. Verify `mix test` passes."
            ])
        }
      })

    {{:ok, outcome, loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert outcome == :waiting
    assert Enum.map(runs(loop), & &1.task) == ["1.2"]

    assert [%{change: "c", data: %{"task" => "1.1", "reason" => reason}}] =
             events(loop, "skipped")

    assert reason =~ "gatehouse.flake"
    assert Status.report(root) =~ "c 1.1"
  end
end
