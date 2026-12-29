defmodule Lagrange.Loop.WatchOrphanResumeTest do
  # protects: coding-loop/FR-381 a running run whose loop was orphaned keeps
  # its working tree under its ref and waits on an ask naming the owner that
  # ended, when its worktree exists, and fails when it does not; the watch
  # answers that ask, in a unit of its own, by `rule:orphaned`, each time the
  # run is reaped back to it up to `Reap.limit/0` answers, in the tick that
  # reaps it, starts no other loop of the change, then alerts the orchestrator
  # and asks no person (coding-loop/FR-10018), closing that alert once the run
  # no longer waits on it (coding-loop/FR-10198), and never answers an ask the
  # coder parked on.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the answer runs mix lagrange.loop in the repository, which changes the process cwd"

  alias Lagrange.Loop.{Decide, Inbox, Reap, Worktree}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/a.ex`"])})}

  # A code loop of `c` owned by 4242, its worktree on the run's branch with
  # an uncommitted change to `lib/a.ex`, a task run `running` with no ask,
  # and the `orphaned` event the watch records when the owner is gone.
  defp orphan!(dir, orphaned \\ %{}) do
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
      %{
        loop_id: loop.id,
        repo_root: root,
        kind: "orphaned",
        data: Map.put(orphaned, "owner", "4242")
      },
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
    assert_received {:started, "deliver", ["c"], _}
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

  @tag scenario: "coding-loop/FR-10018/S1"
  test "the reap tick answers the orphan ask once and delivers it in its own unit, starting no loop",
       %{dir: dir} do
    {root, loop, run, _worktree} = orphan!(dir)
    short = String.slice(run.id, 0, 8)
    bin = fakes(dir)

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

  # The watch's answer to the run's ask, decided by `rule:orphaned`, whose
  # process ended with the run `running`; then the reap of the next tick.
  defp answered_and_gone(root, run) do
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

    Reap.reap(root)
  end

  @tag scenario: "coding-loop/FR-381/S6"
  test "a run reaped again after the watch's answer is resumed again by the rule", %{dir: dir} do
    {root, loop, run, _worktree} = orphan!(dir)
    short = String.slice(run.id, 0, 8)
    bin = fakes(dir)
    Reap.reap(root)
    parked = Ash.get!(TaskRun, run.id)
    answered_and_gone(root, run)

    again = Ash.get!(TaskRun, run.id)
    assert {again.state, again.ask, again.ref} == {:waiting, parked.ask, parked.ref}
    unit_tick(root, bin)

    assert [call] = calls(bin)
    assert call =~ "--unit lagrange-answer-#{short} "
    assert Enum.map(code_loops(root), & &1.id) == [loop.id]

    [_mix, "lagrange.loop" | args] =
      call |> String.split(" -- ") |> List.last() |> String.split(" ")

    loop!(root, args)
    assert_received {:turn_on, "half done"}
  end

  @tag scenario: "coding-loop/FR-10018/S3"
  test "a run the watch resumed three times, each ended the same way, alerts the orchestrator and asks no person",
       %{dir: dir} do
    {root, loop, run, _worktree} = orphan!(dir)
    short = String.slice(run.id, 0, 8)
    bin = fakes(dir)
    Reap.reap(root)
    parked = Ash.get!(TaskRun, run.id)
    for _ <- 1..Reap.limit(), do: answered_and_gone(root, run)

    unit_tick(root, bin)
    unit_tick(root, bin)

    again = Ash.get!(TaskRun, run.id)
    assert {again.state, again.ask, again.ref} == {:waiting, parked.ask, parked.ref}
    assert length(events(loop, "answered")) == Reap.limit()
    assert calls(bin) == []
    assert Decide.addressee(root, again) == "orchestrator"

    assert [%{addressee: "orchestrator", reason: reason}] =
             Enum.filter(Inbox.items(root), &(&1.key == "harness:c:1.1:orphaned"))

    assert reason =~ "ended #{Reap.limit()} times"
    assert Enum.map(code_loops(root), & &1.id) == [loop.id]

    loop!(root, ["answer", short, "go on"])
    loop!(root, ["deliver", short])
    assert_received {:turn_on, "half done"}
  end

  # On 178 run 36609362 spent its three resumes on one crash in minutes and
  # then stood on its alert for two days while the base moved.
  @tag scenario: "coding-loop/FR-10018/S3"
  test "a run past its resumes is resumed again once the base moves", %{dir: dir} do
    {root, _loop, run, _worktree} = orphan!(dir)
    short = String.slice(run.id, 0, 8)
    bin = fakes(dir)
    Reap.reap(root)
    for _ <- 1..Reap.limit(), do: answered_and_gone(root, run)
    alerts = fn -> Enum.filter(Inbox.items(root), &(&1.key == Reap.alert_key(run))) end

    unit_tick(root, bin)
    assert calls(bin) == []
    assert [_] = alerts.()

    write!(root, "lib/fix.ex", "fix")
    git!(root, ["add", "-A"])
    later = DateTime.utc_now() |> DateTime.add(60) |> DateTime.to_iso8601()

    {_, 0} =
      System.cmd("git", ["commit", "-q", "-m", "fix"],
        cd: root,
        env: [{"GIT_COMMITTER_DATE", later}]
      )

    unit_tick(root, bin)

    assert [call] = Enum.reject(calls(bin), &(&1 =~ "--unit lagrange-train-review-"))
    assert call =~ "--unit lagrange-answer-#{short} "
    assert alerts.() == []
  end

  # On 178 on 2026-12-18 five orphan alerts stayed open after their runs were
  # withdrawn, converged or ticked on main.
  @tag scenario: "coding-loop/FR-10198/S1"
  test "an orphan alert closes once its run no longer waits on the orphan ask", %{dir: dir} do
    {root, _loop, run, _worktree} = orphan!(dir)
    bin = fakes(dir)
    Reap.reap(root)
    for _ <- 1..Reap.limit(), do: answered_and_gone(root, run)
    alerts = fn -> Enum.filter(Inbox.items(root), &(&1.key == Reap.alert_key(run))) end

    unit_tick(root, bin)
    assert [_] = alerts.()

    Inbox.withdraw_run(root, Ash.get!(TaskRun, run.id), "the change converged")
    unit_tick(root, bin)
    assert alerts.() == []
  end

  @tag scenario: "coding-loop/FR-381/S8"
  test "an ask the coder parked on after the watch's answer is not the rule's", %{dir: dir} do
    {root, loop, run, _worktree} = orphan!(dir)
    bin = fakes(dir)
    Reap.reap(root)
    answered_and_gone(root, run)
    asked = Ash.update!(Ash.get!(TaskRun, run.id), %{}, action: :resume)
    Ash.update!(asked, %{ask: "which sku do the tests use?", ref: asked.ref}, action: :park)

    unit_tick(root, bin)

    assert calls(bin) == []
    assert [_] = events(loop, "answered")
    assert Ash.get!(TaskRun, run.id).ask == "which sku do the tests use?"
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

  @tag scenario: "coding-loop/FR-10174/S1"
  test "a stop the watch made spends none of the run's resumes", %{dir: dir} do
    {root, _loop, run, _worktree} = orphan!(dir, %{"harness" => true})
    short = String.slice(run.id, 0, 8)
    bin = fakes(dir)
    Reap.reap(root)
    for _ <- 1..Reap.limit(), do: answered_and_gone(root, run)

    unit_tick(root, bin)

    assert [call] = calls(bin)
    assert call =~ "--unit lagrange-answer-#{short} "
    assert Enum.filter(Inbox.items(root), &(&1.key == "harness:c:1.1:orphaned")) == []
  end
end
