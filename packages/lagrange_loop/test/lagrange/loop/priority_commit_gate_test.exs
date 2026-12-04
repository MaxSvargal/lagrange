Code.require_file("../../../../gatehouse/test/support/git_fixture.exs", __DIR__)
Code.require_file("../../../../gatehouse/test/support/commit_gate_fixture.exs", __DIR__)

defmodule Lagrange.Loop.PriorityCommitGateTest do
  # protects: coding-loop/FR-791 a priority commit goes through the product's
  # hooks and its gate runs no product step.
  use ExUnit.Case, async: false

  import Gatehouse.Tests.CommitGateFixture, only: [fixture: 2]
  import Gatehouse.GitFixture, only: [git!: 2]

  alias Gatehouse.Verdicts
  alias Lagrange.Loop.Priority

  @moduletag :tmp_dir
  @moduletag timeout: 900_000

  defp with_env(env, fun) do
    saved = for {name, _} <- env, do: {name, System.get_env(name)}
    put = fn pairs -> for {name, value} <- pairs, do: put_env(name, value) end
    put.(env)

    try do
      fun.()
    after
      put.(saved)
    end
  end

  defp put_env(name, nil), do: System.delete_env(name)
  defp put_env(name, value), do: System.put_env(name, value)

  @tag scenario: "coding-loop/FR-791/S1"
  test "a priority commit runs no product step", %{tmp_dir: root} do
    fx = fixture(root, loop_state: true)

    env = [
      {"PATH", fx.bin <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_ACTOR", "orchestrator"},
      {"GATEHOUSE_LOCAL_ONLY", "1"},
      {"GATEHOUSE_IN_HOOK", nil},
      {"GATEHOUSE_COMMIT_SHADOW", nil},
      {"TMPDIR", root}
    ]

    assert {:ok, sha} =
             with_env(env, fn ->
               Priority.set(fx.project, "c", 3, by: :orchestrator, base: "main")
             end)

    assert git!(fx.project, ["log", "-1", "--format=%B", sha]) =~ "Priority-Set-By: orchestrator"
    refute File.exists?(fx.marker)
    tree = String.trim(git!(fx.project, ["rev-parse", sha <> "^{tree}"]))

    assert %{"status" => "ok", "reason" => "loop state only: priority of c"} =
             Verdicts.fetch(fx.project, tree, "precommit")
  end
end
