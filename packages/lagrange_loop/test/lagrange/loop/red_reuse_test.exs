defmodule Lagrange.Loop.RedReuseTest do
  # protects: coding-loop/FR-526, a gate is not run again on a tree, base and
  # environment that already hold its red; each gate run records what keys it.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Log}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @red [%{"step" => "format", "file" => "lib/a.ex", "line" => 1, "message" => "RED marker"}]
  @partial %{
    "partial" => true,
    "done" => "nothing",
    "fragile" => "nothing",
    "next" => "nothing",
    "blocked" => "waits on a person"
  }

  # The scripted check, counting its runs in the test's mailbox.
  defp counting(test) do
    fn dir, _gate, _base, _opts ->
      send(test, :gate_ran)
      check(dir)
    end
  end

  defp gate_runs(n \\ 0) do
    receive do
      :gate_ran -> gate_runs(n + 1)
    after
      0 -> n
    end
  end

  # A `gate_run` of `change` recorded before this loop, in a loop that ended
  # stalled; `{loop, event}`.
  defp prior_run!(root, change, data) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code"},
        action: :start
      )

    Ash.update!(loop, %{outcome: :stalled}, action: :finish)

    event =
      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: "1.1",
          kind: "gate_run",
          data:
            Map.merge(
              %{"task" => "1.1", "gate" => "precommit", "duration_ms" => 1000, "log" => "/l.log"},
              data
            )
        },
        action: :record
      )

    {loop, event}
  end

  # The prior loop's task 1.1 ended stalled.
  defp stalled_run!(root, loop) do
    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "b"},
      action: :start
    )
    |> Ash.update!(%{ask: "the turn moved no line"}, action: :stall)
  end

  defp red_repo(dir),
    do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{"lib/a.ex" => "RED"})

  defp key(root) do
    {git!(root, ["rev-parse", "main^{tree}"]), git!(root, ["rev-parse", "main"])}
  end

  @tag scenario: "coding-loop/FR-526/S3"
  test "one more executable on a PATH directory changes the fingerprint", %{dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "elixir-x"), "#!/bin/sh\n")
    env = [{"PATH", bin}, {"GATEHOUSE_TASK", "1.1"}]

    before = Gatehouse.Environment.fingerprint(env)
    assert Gatehouse.Environment.fingerprint(env) == before
    assert Gatehouse.Environment.fingerprint([{"GATEHOUSE_TASK", "1.2"} | env]) == before

    File.write!(Path.join(bin, "chromium"), "#!/bin/sh\n")
    File.chmod!(Path.join(bin, "chromium"), 0o755)
    refute Gatehouse.Environment.fingerprint(env) == before
  end

  @tag scenario: "coding-loop/FR-526/S3"
  test "a red under another fingerprint runs the gate and records the key", %{dir: dir} do
    root = red_repo(dir)
    {tree, base} = key(root)

    prior_run!(
      root,
      "c",
      %{"exit" => 1, "outcome" => "red_agent", "findings" => @red}
      |> Map.merge(%{"tree" => tree, "base" => base, "env" => "F1"})
    )

    {{:ok, _outcome, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: counting(self()),
        fingerprint: fn _env -> "F2" end
      )

    assert gate_runs() >= 1
    [first | _] = events(loop, "gate_run")

    assert %{"tree" => ^tree, "base" => ^base, "env" => "F2", "outcome" => "red_agent"} =
             first.data

    assert [%{"step" => "format", "message" => "RED marker"}] = first.data["findings"]
    assert List.last(events(loop, "gate_run")).data["outcome"] == "green"
    refute Map.has_key?(List.last(events(loop, "gate_run")).data, "findings")

    {:ok, text} = Log.text(root)
    assert text =~ "gate_run"
  end

  @tag scenario: "coding-loop/FR-526/S4"
  test "a capped run on the same key runs the gate", %{dir: dir} do
    root = red_repo(dir)
    {tree, base} = key(root)

    prior_run!(
      root,
      "c",
      %{"exit" => 75, "outcome" => "red_agent", "findings" => @red}
      |> Map.merge(%{"tree" => tree, "base" => base, "env" => "F"})
    )

    {{:ok, _outcome, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: counting(self()),
        fingerprint: fn _env -> "F" end
      )

    assert gate_runs() >= 1
    assert [_] = events(loop, "start_check")
    assert events(loop, "check_reused") == []
  end

  @tag scenario: "coding-loop/FR-526/S1"
  test "the next task after a park reuses the red", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}}, files: %{"lib/a.ex" => "RED"})

    {{:ok, _outcome, loop}, script} =
      run_loop(root, ["c"], [%{note: @partial}, %{write: %{"lib/a.ex" => "a"}}],
        check: counting(self()),
        fingerprint: fn _env -> "F" end
      )

    [first, last] = events(loop, "gate_run")
    assert first.data["task"] == "1.1"
    assert last.data["outcome"] == "green"
    assert gate_runs() == 2

    assert [%{data: %{"task" => "1.2", "seq" => seq}}] =
             Enum.filter(events(loop, "check_reused"), &(&1.data["task"] == "1.2"))

    assert seq == first.seq
    [_one, two] = ScriptedAgent.requests(script)
    assert two.prompt =~ "RED marker"
  end

  @tag scenario: "coding-loop/FR-526/S2"
  test "a turn that made no edit runs no gate", %{dir: dir} do
    root = red_repo(dir)

    {{:ok, :stalled, loop}, _script} =
      run_loop(root, ["c"], [%{}], check: counting(self()), fingerprint: fn _env -> "F" end)

    assert gate_runs() == 1
    assert [run] = runs(loop)
    assert run.ask =~ "the turn moved no line"
  end

  @tag scenario: "coding-loop/FR-526/S5"
  test "a restart onto the red it stalled on parks before a gate and a turn", %{dir: dir} do
    root = red_repo(dir)
    {tree, base} = key(root)

    {prior, event} =
      prior_run!(
        root,
        "c",
        %{"exit" => 1, "outcome" => "red_agent", "findings" => @red, "log" => "/gates/l.log"}
        |> Map.merge(%{"tree" => tree, "base" => base, "env" => "F"})
      )

    stalled_run!(root, prior)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [], check: counting(self()), fingerprint: fn _env -> "F" end)

    assert gate_runs() == 0
    assert ScriptedAgent.requests(script) == []
    assert [run] = runs(loop)
    assert run.ask =~ "/gates/l.log"

    # The one ask is the run's, folded into its inbox item (`coding-loop/FR-363`).
    assert [item] =
             for(i <- Inbox.items(root), is_nil(i.closed_at), i.change == "c", do: i)

    assert item.reason =~ "/gates/l.log"
    seq = event.seq

    assert [%{data: %{"key" => "red-unmoved:c:1.1", "red_unmoved" => ^seq}}] =
             Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "waiting"))
  end

  @tag scenario: "coding-loop/FR-526/S5"
  test "a restart after a run that did not stall on that red starts a turn", %{dir: dir} do
    root = red_repo(dir)
    {tree, base} = key(root)

    {prior, _event} =
      prior_run!(
        root,
        "c",
        %{"exit" => 1, "outcome" => "red_agent", "findings" => @red}
        |> Map.merge(%{"tree" => tree, "base" => base, "env" => "F"})
      )

    # Its last check was a later gate run on another tree.
    Ash.create!(
      Event,
      %{
        loop_id: prior.id,
        repo_root: root,
        change: "c",
        task: "1.1",
        kind: "gate_run",
        data: %{"task" => "1.1", "gate" => "precommit", "exit" => 0, "tree" => "other"}
      },
      action: :record
    )

    stalled_run!(root, prior)

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: counting(self()),
        fingerprint: fn _env -> "F" end
      )

    assert [_turn] = ScriptedAgent.requests(script)
  end

  @tag scenario: "coding-loop/FR-526/S5"
  test "a check on a verify host is never reused", %{dir: dir} do
    root = red_repo(dir)
    {tree, base} = key(root)

    prior_run!(
      root,
      "c",
      %{"exit" => 1, "outcome" => "red_agent", "findings" => @red}
      |> Map.merge(%{"tree" => tree, "base" => base, "env" => "F"})
    )

    {:ok, profile} = Lagrange.Loop.HostProfile.load(root)

    {{:ok, _outcome, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: counting(self()),
        fingerprint: fn _env -> "F" end,
        profile: %{profile | verify_host: "verify.example"}
      )

    assert [_] = events(loop, "start_check")
    assert events(loop, "check_reused") == []
  end

  @tag scenario: "coding-loop/FR-527/S1"
  test "each gate run records its outcome", %{dir: _dir} do
    assert Lagrange.Loop.Runner.outcome(%{passed: true}, 0) == "green"
    assert Lagrange.Loop.Runner.outcome(%{passed: false, findings: []}, 75) == "capped"

    assert Lagrange.Loop.Runner.outcome(%{passed: false, environment: :harness, findings: []}, 1) ==
             "harness"

    person = %{passed: false, findings: [%{step: "registries", owner: :person}]}
    assert Lagrange.Loop.Runner.outcome(person, 1) == "red_person"
    agent = %{passed: false, findings: [%{step: "format", owner: :agent}]}
    assert Lagrange.Loop.Runner.outcome(agent, 1) == "red_agent"
  end
end
