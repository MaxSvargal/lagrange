defmodule Lagrange.Loop.LaneClaimTasksTest do
  # protects: coding-loop/FR-241 a lane and the loop never do the same task: the lane's
  # claim names the tasks the loop already runs, and a running loop starts no task of a
  # change a lane claimed
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  alias Lagrange.Loop.Claims
  alias Lagrange.Loop.Store.TaskRun

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    remote
  end

  defp run!(root, change, task, action \\ nil) do
    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: Ecto.UUID.generate(),
          repo_root: root,
          change: change,
          task: task,
          branch: "b"
        },
        action: :start
      )

    if action, do: Ash.update!(run, %{}, action: action), else: run
  end

  defp changes do
    %{
      "c" => %{
        tasks:
          tasks([
            "1.1 Edit `lib/a.ex`",
            "1.2 Edit `lib/b.ex`",
            "2.1 Edit `lib/c.ex`",
            "2.2 Edit `lib/d.ex`"
          ])
      }
    }
  end

  defp tick!(root, id) do
    path = Path.join(root, "openspec/changes/c/tasks.md")
    File.write!(path, String.replace(File.read!(path), "- [ ] #{id} ", "- [x] #{id} "))
  end

  @tag subject: "coding-loop/FR-241/claim-names-the-loop-tasks"
  test "the claim names the open tasks the loop runs or converged, not the ended or landed ones",
       %{dir: dir} do
    root = repo!(dir, changes())
    shared!(dir, root)
    run!(root, "c", "1.1", :converge)
    tick!(root, "1.1")
    run!(root, "c", "1.2")
    run!(root, "c", "2.1", :converge)
    run!(root, "c", "2.2", :stall)
    run!(root, "other", "1.2")

    assert Claims.loop_tasks(root, "c") == ["c 1.2 running", "c 2.1 converged"]

    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["claim", "--branch", "lane/x", "c"]) end)
    assert_received {:mix_shell, :info, [said]}
    assert said =~ "c is claimed by lane/x"
    assert said =~ "the loop runs these; do not do them:\n    c 1.2 running\n    c 2.1 converged"
  end

  @tag subject: "coding-loop/FR-241/loop-skips-a-lane-claimed-change"
  test "a running loop starts no task of a change a lane claimed", %{dir: dir} do
    root = repo!(dir, changes())
    shared!(dir, root)
    assert :ok = Claims.claim(root, "c", "lane/x", named: true, check: false)

    {{:ok, _outcome, loop}, script} = run_loop(root, ["c"], [])

    assert ScriptedAgent.requests(script) == []
    skipped = for e <- events(loop, "skipped"), do: {e.data["task"], e.data["reason"]}
    assert [{"1.1", reason} | _] = skipped
    assert reason =~ "claimed by lane/x on "
  end
end
