# protects: coding-loop/FR-738 a waiting run whose task is done on main is withdrawn
defmodule Lagrange.Loop.WithdrawDoneOnMainTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "status runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  @tasks "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"

  defp waiting_run!(root, change, task) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)

    run =
      TaskRun
      |> Ash.create!(
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: task,
          branch: "loop/#{change}"
        },
        action: :start
      )
      |> Ash.update!(%{ask: "which table holds the rows of #{change}?"}, action: :park)

    Ash.create!(
      Item,
      %{
        repo_root: root,
        kind: "question",
        addressee: "orchestrator",
        change: change,
        task: task,
        reason: run.ask,
        target: "ask:" <> run.id
      },
      action: :hold
    )

    run
  end

  defp land!(root, message, fun) do
    fun.()
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", message])
    git!(root, ["rev-parse", "--short=7", "HEAD"])
  end

  defp open_asks(root, run),
    do:
      Enum.filter(
        Ash.read!(Item),
        &(&1.repo_root == root and &1.target == "ask:" <> run.id and !&1.closed_at)
      )

  @tag scenario: "coding-loop/FR-12246/S1"
  test "a finish item closes once its change is archived on main", %{dir: dir} do
    root = repo!(dir, %{"155" => %{tasks: @tasks}, "55" => %{tasks: @tasks}})

    for change <- ["155", "55"],
        do:
          Inbox.open(root, %{
            kind: "question",
            addressee: "person",
            change: change,
            reason: "every task is ticked, but the change cannot be archived: SCR undecided",
            key: "finish:#{change}:archive_ready"
          })

    open = fn -> for i <- Inbox.items(root), do: i.change end
    Inbox.withdraw_done(root, "main")
    assert Enum.sort(open.()) == ["155", "55"]

    land!(root, "archive 155", fn ->
      changes = Path.join(root, "openspec/changes")
      File.mkdir_p!(Path.join(changes, "archive"))
      File.rename!(Path.join(changes, "155"), Path.join(changes, "archive/2026-12-19-155"))
    end)

    Inbox.withdraw_done(root, "main")
    assert open.() == ["55"]

    assert [%{closed_at: %DateTime{}} = item] =
             Enum.filter(Ash.read!(Item), &(&1.change == "155"))

    assert item.data["closed"] =~ ~r/^its change is archived on main at [0-9a-f]{7}$/
  end

  @tag scenario: "coding-loop/FR-738/S1"
  test "a task ticked on main withdraws its run while the checkout still has it open", %{
    dir: dir
  } do
    root = repo!(dir, %{"140" => %{tasks: @tasks}})
    run = waiting_run!(root, "140", "2.1")
    file = Path.join(root, "openspec/changes/140/tasks.md")

    sha =
      land!(root, "tick 2.1", fn ->
        File.write!(file, String.replace(@tasks, "- [ ] 2.1", "- [x] 2.1"))
      end)

    git!(root, ["checkout", "-q", "-b", "behind", "HEAD~1"])
    refute File.read!(file) =~ "- [x] 2.1"

    tick(root)

    run = Ash.get!(TaskRun, run.id)
    assert run.state == :failed
    assert run.ask == "withdrawn: done on main at #{sha}"
    assert Inbox.waiting(root) == []
    assert open_asks(root, run) == []
  end

  @tag scenario: "coding-loop/FR-738/S2"
  test "status withdraws a run of a change archived on main", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: @tasks}})
    run = waiting_run!(root, "c", "2.2")

    sha =
      land!(root, "archive c", fn ->
        File.mkdir_p!(Path.join(root, "openspec/changes/archive"))

        File.rename!(
          Path.join(root, "openspec/changes/c"),
          Path.join(root, "openspec/changes/archive/2026-12-01-c")
        )
      end)

    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["status"]) end) end)

    run = Ash.get!(TaskRun, run.id)
    assert run.state == :failed
    assert run.ask == "withdrawn: done on main at #{sha}"
  end

  @tag scenario: "coding-loop/FR-738/S3"
  test "an open task on main keeps its run waiting", %{dir: dir} do
    root = repo!(dir, %{"140" => %{tasks: @tasks}})
    run = waiting_run!(root, "140", "2.2")

    land!(root, "tick 2.1", fn ->
      file = Path.join(root, "openspec/changes/140/tasks.md")
      File.write!(file, String.replace(@tasks, "- [ ] 2.1", "- [x] 2.1"))
    end)

    tick(root)

    assert Ash.get!(TaskRun, run.id).state == :waiting
    assert [_] = open_asks(root, run)
  end
end
