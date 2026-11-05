defmodule Lagrange.Loop.OutcomeTest do
  # protects: a loop ends with one named outcome and exit code, and log
  # lists every run with its verdict.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Log, Runner}

  @tag scenario: "coding-loop/FR-006/S1"
  test "one converged and one waiting task end the loop waiting on a person", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: "## 1. Work\n\n- [ ] 1.1 Edit `lib/a.ex`\n- [ ] 1.2 Edit `lib/b.ex`\n"}
      })

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "b", "openspec/changes/c/scr/001-x.md" => "why"}}
      ])

    assert Runner.exit_code(:waiting) == 10

    assert Enum.map([:converged, :stalled, :refused, :failed], &Runner.exit_code/1) == [
             0,
             12,
             16,
             20
           ]

    {:ok, log} = Log.text(root, String.slice(loop.id, 0, 8))
    assert log =~ ~r/^loop \S+ c: waiting$/m
    assert log =~ ~r/^run \S+ c 1\.1: converged$/m
    assert log =~ ~r/^run \S+ c 1\.2: waiting - change request filed/m
    assert log =~ ~r/ verdict c .*verdict=waiting/
    assert log =~ ~r/ loop_ended c? ?.*outcome=waiting/
  end
end
