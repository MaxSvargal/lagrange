defmodule Lagrange.Loop.WatchUnitSuccessTest do
  # protects: coding-loop/FR-662 a run started with `--unit`, and each unit
  # of the watch, is collected, its outcome codes a success, and reaped.
  use Lagrange.Loop.Case,
    async: false,
    reason: "changes the working directory to run the mix task"

  import ExUnit.CaptureIO
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.{Decide, Worktree}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})}

  # A `systemd-run` that records its arguments and starts nothing, and a
  # `systemctl` that answers the version probe.
  defp fakes(dir, code \\ 0) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    script!(
      bin,
      "systemd-run",
      "printf '%s\\n' \"$*\" >> \"$(dirname \"$0\")/systemd-run.calls\"\nexit #{code}\n"
    )

    script!(bin, "systemctl", "case \"$*\" in *Version*) echo 255 ;; esac\n")
    with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH", "")})
    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp calls(bin),
    do: bin |> Path.join("systemd-run.calls") |> File.read!() |> String.split("\n", trim: true)

  defp cli(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)

  defp loops(root), do: Loop |> Ash.read!() |> Enum.filter(&(&1.repo_root == root))

  defp waiting_run!(root) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :start)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c"},
      action: :start
    )
    |> Ash.update!(%{ask: "which table?"}, action: :park)
  end

  @tag scenario: "coding-loop/FR-008/S1"
  test "a run with --unit starts the loop the watch's way, in lagrange-loop-<loop8>",
       %{dir: dir} do
    root = repo!(dir, @one)
    bin = fakes(dir)

    cli(root, ["run", "c", "--unit", "--model", "opus"])

    [loop] = loops(root)
    short = String.slice(loop.id, 0, 8)
    assert loop.owner == "lagrange-loop-" <> short
    [call] = calls(bin)
    assert call =~ "--unit lagrange-loop-#{short} "
    # A service of the user manager, never a child of the caller's terminal.
    refute call =~ ~r/--(scope|pty|pipe|wait)\b/
    assert call =~ " --collect "
    assert call =~ "-p SuccessExitStatus=10 12 16 "
    assert call =~ "-p RestartForceExitStatus=75 "
    assert call =~ " lagrange.loop reap --loop #{short}"
    assert call =~ " lagrange.loop run c --loop #{short} --base main --model opus"
    assert cli(root, ["status"]) =~ "loop #{short} c: running"
  end

  test "a run with --unit and --from continues on that loop's branches", %{dir: dir} do
    root = repo!(dir, @one)
    fakes(dir)
    old = Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :start)
    Ash.update!(old, %{outcome: :failed}, action: :finish)
    branch = Worktree.branch("c", String.slice(old.id, 0, 8))
    git!(root, ["branch", branch, "main"])

    cli(root, ["run", "c", "--unit", "--from", String.slice(old.id, 0, 8)])

    [loop] = Enum.reject(loops(root), &(&1.id == old.id))
    assert [%{data: %{"resumed" => %{"c" => ^branch}}}] = events(loop, "watch_started")
  end

  test "a run whose unit does not start ends failed and says so", %{dir: dir} do
    root = repo!(dir, @one)
    fakes(dir, 1)

    assert_raise Mix.Error, ~r/systemd-run exited 1/, fn -> cli(root, ["run", "c", "--unit"]) end
    assert [%{outcome: :failed}] = loops(root)
  end

  test "the watch's own units take the outcome codes as success", %{dir: dir} do
    root = repo!(dir, @one)
    bin = fakes(dir)

    tick(root, start: :unit, path: bin <> ":" <> System.get_env("PATH", ""))

    assert [call] = calls(bin)
    assert call =~ "--unit lagrange-loop-"
    assert call =~ " --collect "
    assert call =~ "-p SuccessExitStatus=10 12 16 "
  end

  test "the unit that delivers an answer takes the outcome codes as success", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    run = waiting_run!(root)
    {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "continue", by: :person)

    tick(root, start: :unit, path: bin <> ":" <> System.get_env("PATH", ""))

    assert [call] = calls(bin)
    assert call =~ "--unit lagrange-answer-#{String.slice(run.id, 0, 8)} "
    assert call =~ " --collect "
    assert call =~ "-p SuccessExitStatus=10 12 16 "
    assert call =~ " lagrange.loop reap --loop #{String.slice(run.loop_id, 0, 8)}"
  end

  # coding-loop/FR-12247
  test "the watch starts the review of a moved main in a unit of its own", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    opts = [start: :unit, path: bin <> ":" <> System.get_env("PATH", "")]
    tick(root, opts)
    write!(root, "lib/hand.ex", "by hand")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "By hand"])

    assert {:started, _range} = tick(root, opts).train_review
    assert [call] = calls(bin)
    assert call =~ "--unit lagrange-train-review-"
    assert call =~ " lagrange.loop review --train --base main"

    File.write!(
      Path.join([root, ".git", "lagrange", "train-reviewed"]),
      git!(root, ["rev-parse", "main"])
    )

    assert cli(root, ["review", "--train", "--base", "main", "--dir", dir]) =~ "current"
  end
end
