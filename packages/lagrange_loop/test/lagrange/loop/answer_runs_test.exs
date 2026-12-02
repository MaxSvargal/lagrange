defmodule Lagrange.Loop.AnswerRunsTest do
  # protects: coding-loop/FR-463 one answer to several named runs records each
  # in order, a refused run stops none of the others, and no agent starts.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the answer runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.{Item, Loop, LoopMove, TaskRun}

  defp started!(root, change, n) do
    loop =
      case LoopMove.holding(root, [change]) do
        [{_, held, _}] ->
          held

        [] ->
          Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main", kind: "code"},
            action: :start
          )
      end

    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: "#{n}.1",
          branch: "loop/#{change}/#{String.slice(loop.id, 0, 8)}"
        },
        action: :start
      )

    {loop, run}
  end

  defp parked!(root, change, n) do
    {loop, run} = started!(root, change, n)
    if loop.outcome != :waiting, do: Ash.update!(loop, %{outcome: :waiting}, action: :finish)
    Ash.update!(run, %{ask: "change #{change} task #{n}.1: which sku?"}, action: :park)
  end

  # The command's output and its exit status.
  defp answer!(root, args) do
    out =
      File.cd!(root, fn ->
        capture_io(fn ->
          status =
            try do
              Mix.Tasks.Lagrange.Loop.command(["answer" | args], [])
              0
            catch
              :exit, {:shutdown, code} -> code
            end

          send(self(), {:status, status})
        end)
      end)

    assert_received {:status, status}
    {out, status}
  end

  defp decision(run) do
    Item
    |> Ash.read!()
    |> Enum.find(&(&1.target == "ask:" <> run.id))
    |> then(&(&1 && &1.decision))
  end

  defp short(run), do: String.slice(run.id, 0, 8)

  defp agent!(dir) do
    marker = Path.join(dir, "agent-started")
    cli = Path.join(dir, "agent")
    File.write!(cli, "#!/bin/sh\necho started >> #{marker}\nsleep 600\n")
    File.chmod!(cli, 0o755)
    {cli, marker}
  end

  @tag scenario: "coding-loop/FR-463/S1"
  test "one refused run does not stop the batch", %{dir: dir} do
    root = repo!(dir, %{})
    a = parked!(root, "alpha", 1)
    {_loop, b} = started!(root, "bravo", 2)
    c = parked!(root, "charlie", 3)

    {out, status} =
      answer!(root, [
        "--runs",
        Enum.map_join([a, b, c], ",", &short/1),
        "use the sku",
        "--by",
        "orchestrator"
      ])

    assert status == 1

    assert [line_a, line_b, line_c] =
             out |> String.split("\n", trim: true) |> Enum.filter(&(&1 =~ ~r/^run /))

    assert line_a == "run #{short(a)}: answer recorded; the watch resumes it"
    assert line_b =~ "run #{short(b)}: refused: "
    assert line_c == "run #{short(c)}: answer recorded; the watch resumes it"

    assert decision(a) == "use the sku"
    assert decision(c) == "use the sku"
    assert decision(b) == nil
    assert Ash.get!(TaskRun, b.id).state != :waiting
  end

  test "an empty list is a usage error", %{dir: dir} do
    root = repo!(dir, %{})

    assert_raise Mix.Error, ~r/the list is empty/, fn ->
      answer!(root, ["--runs", ",", "use the sku", "--by", "orchestrator"])
    end
  end

  @tag scenario: "coding-loop/FR-463/S2"
  test "twenty-eight runs cost no agent work", %{dir: dir} do
    root = repo!(dir, %{})
    {cli, marker} = agent!(dir)
    runs = for n <- 1..28, do: parked!(root, "change-#{rem(n, 7)}", n)

    {micros, {out, status}} =
      :timer.tc(fn ->
        answer!(root, [
          "--runs",
          Enum.map_join(runs, ",", &short/1),
          "continue",
          "--by",
          "orchestrator",
          "--agent-cli",
          cli
        ])
      end)

    assert status == 0, out
    assert length(Regex.scan(~r/answer recorded/, out)) == 28
    assert micros < 60_000_000
    refute File.exists?(marker)

    for run <- runs do
      assert decision(run) == "continue"
      assert Ash.get!(TaskRun, run.id).state == :waiting
    end
  end
end
