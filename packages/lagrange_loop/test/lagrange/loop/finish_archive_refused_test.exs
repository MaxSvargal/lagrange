# protects: coding-loop/FR-642 a refused archive commit is undone, recorded and parked, and the runner does not raise
defmodule Lagrange.Loop.FinishArchiveRefusedTest do
  use Lagrange.Loop.Case, async: true

  @req "x/FR-#{300 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @hook """
  #!/bin/sh
  if git diff --cached --name-only | grep -q '^openspec/changes/archive/'; then
    echo "assets.stale: priv/static is older than assets"
    exit 1
  fi
  """

  @tag scenario: "coding-loop/FR-642/S1"
  test "a hook refuses the archive", %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: @spec_text
      })

    root =
      repo!(dir, %{"c" => change}, config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]")

    hook =
      Path.join(
        git!(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]),
        "hooks/pre-commit"
      )

    File.mkdir_p!(Path.dirname(hook))
    File.write!(hook, @hook)
    File.chmod!(hook, 0o755)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok"}}], review: [verdict("pass")])

    wt = worktree(loop)
    assert File.dir?(Path.join(wt, "openspec/changes/c"))
    assert Path.wildcard(Path.join(wt, "openspec/changes/archive/*-c")) == []
    assert git!(wt, ["status", "--porcelain"]) == ""

    assert [%{data: %{"tail" => tail}}] = events(loop, "archive_refused")
    assert tail =~ "assets.stale"
    assert events(loop, "archived") == []

    assert [item] = Enum.filter(Lagrange.Loop.Inbox.items(root), &is_nil(&1.closed_at))
    assert item.change == "c"
    assert item.reason =~ "mix lagrange.loop log"
  end

  # guards: coding-loop/FR-642 the archive commit never waits on the heavy-run
  # room: the platform hook's gate is skipped (`GATEHOUSE_IN_HOOK`), the landing after it is the gate.
  @busy """
  #!/bin/sh
  [ -z "${GATEHOUSE_IN_HOOK:-}" ] || exit 0
  echo "lagrange-lane-gate: heavy run r7 has waited 1503 s on the load; new precommits wait"
  exit 75
  """

  test "a hook whose gate waits on the heavy-run room does not refuse the archive", %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks: "## 1. Work\n\n- [x] 1.1 Edit `lib/app.ex`\n",
        spec: @spec_text
      })

    root = repo!(dir, %{"c" => change})

    hook =
      Path.join(
        git!(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]),
        "hooks/pre-commit"
      )

    File.mkdir_p!(Path.dirname(hook))
    File.write!(hook, @busy)
    File.chmod!(hook, 0o755)

    assert {:ok, sha} = Lagrange.Loop.Finish.archive(root, "c")
    assert git!(root, ["log", "-1", "--format=%s", sha]) == "c: archive"
    assert Path.wildcard(Path.join(root, "openspec/changes/archive/*-c")) != []
  end
end
