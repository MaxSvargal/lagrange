defmodule Lagrange.Loop.RedReuseTest do
  # protects: coding-loop/FR-526, a gate is not run again on a tree, base and
  # environment that already hold its red; each gate run records what keys it.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Log
  alias Lagrange.Loop.Store.{Event, Loop}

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

  # A `gate_run` of `change` recorded before this loop: red unless `exit` is 0.
  defp prior_run!(root, change, data) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code"},
        action: :start
      )

    Ash.update!(loop, %{outcome: :stalled}, action: :finish)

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
    prior_run!(root, "c", %{"exit" => 1, "tree" => tree, "base" => base, "env" => "F1"})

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
    prior_run!(root, "c", %{"exit" => 75, "tree" => tree, "base" => base, "env" => "F"})

    {_result, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: counting(self()),
        fingerprint: fn _env -> "F" end
      )

    assert gate_runs() >= 1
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
