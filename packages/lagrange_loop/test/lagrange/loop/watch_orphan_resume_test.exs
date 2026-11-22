defmodule Lagrange.Loop.WatchOrphanResumeTest do
  # protects: coding-loop/FR-381 a running run whose loop was orphaned keeps
  # its working tree under its ref and waits on an ask naming the owner that
  # ended, when its worktree exists, and fails when it does not; the watch
  # answers that ask once, in a unit of its own, by `rule:orphaned`, starts
  # no other loop of the change, and a second orphan waits for a person.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the answer runs mix lagrange.loop in the repository, which changes the process cwd"

  alias Lagrange.Loop.{Decide, Reap, Worktree}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/a.ex`"])})}

  # A code loop of `c` owned by 4242, its worktree on the run's branch with
  # an uncommitted change to `lib/a.ex`, a task run `running` with no ask,
  # and the `orphaned` event the watch records when the owner is gone.
  defp orphan!(dir) do
    root = repo!(dir, @one)

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: "4242"},
        action: :start
      )

    short = String.slice(loop.id, 0, 8)
    branch = Worktree.branch("c", short)
    worktree = Path.join([Path.dirname(root), "worktrees", short])
    git!(root, ["worktree", "add", "-q", "-b", branch, worktree, "main"])
    loop = Ash.update!(loop, %{worktree: worktree}, action: :place)
    write!(worktree, "lib/a.ex", "half done")

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: branch},
        action: :start
      )

    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, kind: "orphaned", data: %{"owner" => "4242"}},
      action: :record
    )

    loop = Ash.update!(loop, %{outcome: :failed}, action: :finish)
    {root, loop, run, worktree}
  end

  @tag scenario: "coding-loop/FR-381/S5"
  test "an orphaned run is parked with its tree on the first tick", %{dir: dir} do
    {root, loop, run, worktree} = orphan!(dir)

    tick(root)

    parked = Ash.get!(TaskRun, run.id)
    assert parked.state == :waiting
    assert parked.ask =~ "owner 4242"
    assert parked.ref == "refs/loop/#{String.slice(run.id, 0, 8)}/1.1"
    assert git!(root, ["show", parked.ref <> ":lib/a.ex"]) == "half done"
    assert git!(worktree, ["status", "--porcelain"]) == ""

    assert [%{task_run_id: id, data: data}] = events(loop, "reaped")
    assert id == run.id
    assert data["to"] == "waiting"
    assert data["orphaned"] == true
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-381/S5"
  test "a run reaped again on a clean worktree keeps the tree already kept", %{dir: dir} do
    {root, _loop, run, worktree} = orphan!(dir)
    ref = "refs/loop/#{String.slice(run.id, 0, 8)}/1.1"
    {:ok, kept} = Worktree.keep(worktree, ref)

    tick(root)

    parked = Ash.get!(TaskRun, run.id)
    assert {parked.state, parked.ref} == {:waiting, ref}
    assert git!(root, ["rev-parse", ref]) == kept
    assert git!(root, ["show", ref <> ":lib/a.ex"]) == "half done"
  end

  # A `systemd-run` that records its arguments and runs nothing, and a
  # `systemctl` that answers the version probe.
  defp fakes(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    script!(
      bin,
      "systemd-run",
      ~s(printf '%s\\n' "$*" >> "$\(dirname "$0"\)/systemd-run.calls"\n)
    )

    script!(
      bin,
      "systemctl",
      ~s(case "$*" in *Version*\) echo 255 ;; *\) echo inactive ;; esac\n)
    )

    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp calls(bin) do
    case File.read(Path.join(bin, "systemd-run.calls")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp unit_tick(root, bin),
    do: tick(root, start: :unit, path: bin <> ":" <> System.get_env("PATH", ""))

  # `mix lagrange.loop ARGS` in `root` with a coder that reports the
  # `lib/a.ex` its turn starts on.
  defp loop!(root, args) do
    test = self()

    script =
      ScriptedAgent.start([
        %{
          run: fn req -> send(test, {:turn_on, File.read!(Path.join(req.cwd, "lib/a.ex"))}) end,
          write: %{"lib/a.ex" => "done"}
        }
      ])

    runner = [
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end,
      prepare: false
    ]

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.command(args, runner: runner) end)
  end

  defp code_loops(root),
    do: Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()

  @tag scenario: "coding-loop/FR-381/S5"
  test "the second tick answers the orphan ask once and delivers it in its own unit, starting no loop",
       %{dir: dir} do
    {root, loop, run, _worktree} = orphan!(dir)
    short = String.slice(run.id, 0, 8)
    bin = fakes(dir)

    tick(root)
    assert calls(bin) == []
    unit_tick(root, bin)

    assert [call] = calls(bin)
    assert call =~ "--unit lagrange-answer-#{short} "
    assert call =~ "ExecStopPost=-"
    assert [_, command] = String.split(call, " -- ")
    assert [_mix, "lagrange.loop" | args] = String.split(command, " ")
    assert args == ["deliver", short]
    refute_received {:started, _, _, _}
    assert Enum.map(code_loops(root), & &1.id) == [loop.id]

    loop!(root, args)

    assert_received {:turn_on, "half done"}
    assert [%{data: %{"answered_by" => "rule:orphaned"}}] = events(loop, "answered")
    assert Enum.map(code_loops(root), & &1.id) == [loop.id]
  end

  @tag scenario: "coding-loop/FR-381/S6"
  test "a run reaped again after the watch's answer waits for a person", %{dir: dir} do
    {root, loop, run, _worktree} = orphan!(dir)
    short = String.slice(run.id, 0, 8)
    bin = fakes(dir)
    tick(root)
    parked = Ash.get!(TaskRun, run.id)

    # The watch's answer, decided by `rule:orphaned`, whose process ended
    # with the run `running`.
    gone = fn {:run, held, _item}, answer ->
      Ash.create!(
        Event,
        %{
          loop_id: held.loop_id,
          task_run_id: held.id,
          repo_root: root,
          change: held.change,
          task: held.task,
          kind: "answered",
          data:
            Map.merge(Reap.mark(), %{
              "task" => held.task,
              "answer" => answer,
              "answered_by" => "rule:orphaned",
              "pid" => "99999",
              "started" => "never"
            })
        },
        action: :record
      )

      Ash.update!(held, %{}, action: :resume)
      throw(:gone)
    end

    assert :gone ==
             catch_throw(
               Decide.decide(root, {:run, run.id}, "resume",
                 by: :orchestrator,
                 person: "rule:orphaned",
                 effect: gone
               )
             )

    unit_tick(root, bin)
    unit_tick(root, bin)

    again = Ash.get!(TaskRun, run.id)
    assert {again.state, again.ask, again.ref} == {:waiting, parked.ask, parked.ref}
    assert [_, %{task_run_id: id, data: %{"to" => "waiting"}}] = events(loop, "reaped")
    assert id == run.id
    assert [_] = events(loop, "answered")
    assert calls(bin) == []
    assert Enum.map(code_loops(root), & &1.id) == [loop.id]

    loop!(root, ["answer", short, "go on"])
    loop!(root, ["deliver", short])
    assert_received {:turn_on, "half done"}
  end

  @tag scenario: "coding-loop/FR-381/S7"
  test "an orphaned run with no worktree fails", %{dir: dir} do
    {root, loop, run, worktree} = orphan!(dir)
    git!(root, ["worktree", "remove", "--force", worktree])

    tick(root)

    assert Ash.get!(TaskRun, run.id).state == :failed
    assert [%{task_run_id: id, data: %{"to" => "failed"}}] = events(loop, "reaped")
    assert id == run.id
  end
end
