# protects: coding-loop/FR-055 only a person or the orchestrator sets the start order, in one commit through the hooks
defmodule Lagrange.Loop.PriorityTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Priority

  @hook """
  #!/bin/sh
  globs=$(cat "$(git rev-parse --show-toplevel)/.readonly-globs" 2>/dev/null || true)
  for path in $(git diff --cached --name-only); do
    for glob in $globs; do
      case $path in
        $glob) echo "readonly: $path matches the readonly glob $glob"; exit 1 ;;
      esac
    done
  done
  """

  defp fixture(dir) do
    shape = %{contract: contract_of([{"App.Stock.Item", "modified"}])}

    repo!(dir, %{
      "c12" => planned("status: approved\n", shape),
      "c30" => planned("status: approved\n", shape)
    })
  end

  test "coding-loop/FR-055/S1 the orchestrator reorders in one commit and the next watch follows",
       %{dir: dir} do
    root = fixture(dir)

    view =
      Lagrange.Loop.Watch.view(root, git!(root, ["rev-parse", "HEAD"]),
        worktrees: Path.join(dir, "worktrees")
      )

    rows = Lagrange.Loop.Watch.read(view, Gatehouse.OpenSpec.settings(view))

    ctx = %{
      paused: nil,
      limit: nil,
      live: [],
      plan_approval: :auto,
      line_tasks: 0,
      followups: MapSet.new(),
      followups_max: 10,
      ran: MapSet.new(),
      planning: MapSet.new()
    }

    assert Lagrange.Loop.Watch.decide(rows, ctx).start == [["c12"]]

    before = git!(root, ["rev-parse", "HEAD"])

    assert {:ok, sha} = Priority.set(root, "c30", 1, by: :orchestrator, actor: :person)

    assert git!(root, ["rev-list", "#{before}..HEAD"]) == sha

    assert git!(root, ["diff", "--name-only", before, sha]) ==
             "openspec/changes/c30/.openspec.yaml"

    assert git!(root, ["log", "-1", "--format=%B"]) =~ "Priority-Set-By: orchestrator"
    assert meta(root, "c30") =~ "priority: 1"

    decision = tick(root)
    assert decision.start == [["c30"]]

    assert {"c12", "waiting on the shape lock of App.Stock.Item held by c30's loop"} in decision.waiting

    assert {:ok, _} = Priority.set(root, "c30", :none, actor: :person)
    refute meta(root, "c30") =~ "priority:"
    assert git!(root, ["log", "-1", "--format=%B"]) =~ "Priority-Set-By: person"

    long = String.duplicate("a-long-change-name-", 4) <> "x"

    File.cp_r!(
      Path.join([root, "openspec/changes/c30"]),
      Path.join([root, "openspec/changes", long])
    )

    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Add #{String.slice(long, 0, 20)}"])
    assert {:ok, _} = Priority.set(root, long, 2, actor: :person)
    [subject | _] = String.split(git!(root, ["log", "-1", "--format=%B"]), "\n")
    assert subject == "Set the priority of a change to 2"
    assert git!(root, ["log", "-1", "--format=%B"]) =~ "Change: #{long}"
  end

  test "coding-loop/FR-055/S2 an agent, the runner and an archived change are refused", %{
    dir: dir
  } do
    root = fixture(dir)
    archive!(root, "old")
    head = git!(root, ["rev-parse", "HEAD"])

    assert {:error, agent} = Priority.set(root, "c30", 1, actor: :agent)
    assert agent =~ "GATEHOUSE_ACTOR is agent"
    assert {:error, _} = Priority.set(root, "c30", 1, actor: :runner)
    assert {:error, archived} = Priority.set(root, "old", 1, actor: :person)
    assert archived =~ "no open change named old"

    assert git!(root, ["rev-parse", "HEAD"]) == head
    assert git!(root, ["status", "--porcelain"]) == ""
  end

  test "coding-loop/FR-055/S3 the priority commit goes through the hooks and a refusal restores the file",
       %{dir: dir} do
    root = fixture(dir)
    write!(root, ".githooks/pre-commit", @hook)
    File.chmod!(Path.join(root, ".githooks/pre-commit"), 0o755)
    git!(root, ["config", "core.hooksPath", ".githooks"])
    write!(root, ".readonly-globs", "openspec/specs/*\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Install the hooks"])

    assert {:ok, _} = Priority.set(root, "c30", 1, by: :orchestrator, actor: :person)

    File.write!(
      Path.join(root, ".readonly-globs"),
      "openspec/specs/*\nopenspec/changes/*/.openspec.yaml\n"
    )

    git!(root, ["commit", "-q", "-am", "Cover change metadata"], [])
    head = git!(root, ["rev-parse", "HEAD"])
    before = meta(root, "c30")

    assert {:error, refusal} = Priority.set(root, "c30", 2, by: :orchestrator, actor: :person)
    assert refusal =~ "readonly: openspec/changes/c30/.openspec.yaml matches the readonly glob"
    assert git!(root, ["rev-parse", "HEAD"]) == head
    assert meta(root, "c30") == before
    assert git!(root, ["status", "--porcelain"]) == ""
  end
end
