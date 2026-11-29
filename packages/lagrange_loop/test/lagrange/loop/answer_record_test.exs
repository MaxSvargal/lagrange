defmodule Lagrange.Loop.AnswerRecordTest do
  # protects: coding-loop/FR-461 an answer records the decision of a run's
  # ask and returns without starting the run; a later answer is refused.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the answer runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.{Item, TaskRun}

  @scr "openspec/changes/c/scr/001-why.md"

  # A run of `c` waiting on its ask, and an agent CLI that writes a marker
  # when started and then runs for ten minutes.
  defp parked!(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "wip", @scr => "evidence"}}])

    [run] = runs(loop)
    marker = Path.join(dir, "agent-started")
    cli = Path.join(dir, "slow-agent")
    File.write!(cli, "#!/bin/sh\ntouch #{marker}\nsleep 600\n")
    File.chmod!(cli, 0o755)
    {root, run, cli, marker}
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, []) end) end)
  end

  defp item(run) do
    [item] = Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id))
    item
  end

  @tag scenario: "coding-loop/FR-461/S1"
  test "an answer returns at once", %{dir: dir} do
    {root, run, cli, marker} = parked!(dir)
    short = String.slice(run.id, 0, 8)
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "ann"})

    {micros, out} =
      :timer.tc(fn -> loop!(root, ["answer", short, "use the sku", "--agent-cli", cli]) end)

    assert out =~ "run #{short}: answer recorded; the watch resumes it"
    assert micros < 10_000_000
    refute File.exists?(marker)
    assert Ash.get!(TaskRun, run.id).state == :waiting

    assert %{decision: "use the sku", decided_by: "ann", decided_surface: "cli", closed_at: nil} =
             item(run)
  end

  @tag scenario: "coding-loop/FR-461/S2"
  test "no watch is live", %{dir: dir} do
    {root, run, cli, marker} = parked!(dir)
    short = String.slice(run.id, 0, 8)

    out = loop!(root, ["answer", short, "use the sku", "--agent-cli", cli])

    assert out =~ "answer recorded"
    assert out =~ "the answer is kept"
    assert out =~ "mix lagrange.loop watch"
    assert item(run).decision == "use the sku"
    refute File.exists?(marker)
  end

  @tag scenario: "coding-loop/FR-461/S3"
  test "a second answer is refused", %{dir: dir} do
    {root, run, cli, marker} = parked!(dir)
    short = String.slice(run.id, 0, 8)
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "ann"})
    loop!(root, ["answer", short, "use the sku", "--agent-cli", cli])
    first = item(run)

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "bo"})

    error =
      assert_raise Mix.Error, fn ->
        loop!(root, ["answer", short, "use the lot", "--agent-cli", cli])
      end

    at = Calendar.strftime(first.decided_at, "%Y-%m-%d %H:%M:%SZ")
    assert error.message =~ "already decided by ann at #{at}"
    assert %{decision: "use the sku", decided_by: "ann"} = item(run)
    refute File.exists?(marker)
  end
end
