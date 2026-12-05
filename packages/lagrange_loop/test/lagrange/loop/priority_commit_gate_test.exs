Code.require_file("../../../../gatehouse/test/support/git_fixture.exs", __DIR__)
Code.require_file("../../../../gatehouse/test/support/commit_gate_fixture.exs", __DIR__)

defmodule Lagrange.Loop.PriorityCommitGateTest do
  # protects: coding-loop/FR-791 a priority commit goes through the product's
  # hooks and its gate runs no product step.
  use Lagrange.Loop.Case, async: true

  import Gatehouse.Tests.CommitGateFixture, only: [fixture: 2]

  alias Gatehouse.Verdicts
  alias Lagrange.Loop.Priority

  @moduletag timeout: 900_000

  defp git_for_hooks!(root, bin) do
    dir = Path.join(root, "git-for-hooks")
    File.mkdir_p!(dir)
    git = Path.join(dir, "git")

    File.write!(git, """
    #!/bin/sh
    unset GATEHOUSE_IN_HOOK GATEHOUSE_COMMIT_SHADOW
    PATH=#{bin}:$PATH GATEHOUSE_ACTOR=orchestrator GATEHOUSE_LOCAL_ONLY=1 TMPDIR=#{root} \\
      exec #{System.find_executable("git")} "$@"
    """)

    File.chmod!(git, 0o755)
    git
  end

  @tag env: %{"GATEHOUSE_ACTOR" => "orchestrator"}
  @tag scenario: "coding-loop/FR-791/S1"
  test "a priority commit runs no product step", %{tmp_dir: root} do
    fx = fixture(root, loop_state: true)
    Gatehouse.Config.put_scoped(:git, git_for_hooks!(root, fx.bin))

    assert {:ok, sha} = Priority.set(fx.project, "c", 3, by: :orchestrator, base: "main")

    assert git!(fx.project, ["log", "-1", "--format=%B", sha]) =~ "Priority-Set-By: orchestrator"
    refute File.exists?(fx.marker)
    tree = git!(fx.project, ["rev-parse", sha <> "^{tree}"])

    assert %{"status" => "ok", "reason" => "loop state only: priority of c"} =
             Verdicts.fetch(fx.project, tree, "precommit")
  end
end
