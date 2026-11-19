defmodule Lagrange.Loop.ProgressTest do
  # protects: a loop run prints one short line per phase as the runner records it, and prints nothing when no sink is given (coding-loop/FR-236)
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Progress

  @long "Build the lot with a title that runs far past sixty characters so the line has to cut it short"

  defp collect(root, steps) do
    me = self()
    result = run_loop(root, ["c"], steps, progress: &send(me, {:line, &1}))
    {result, drain([])}
  end

  defp drain(acc) do
    receive do
      {:line, line} -> drain([line | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "coding-loop/FR-236/S1"
  test "a converging run prints a line per phase, the title cut", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 #{@long}"])}})

    {{{:ok, :converged, _}, _}, lines} =
      collect(root, [%{write: %{"lib/a.ex" => "RED"}}, %{write: %{"lib/a.ex" => "a"}}])

    assert "task 1.1: #{Progress.cut(@long, 60)}" in lines
    assert String.length(Progress.cut(@long, 60)) == 60
    assert "  coder session started" in lines

    assert Enum.any?(
             lines,
             &(&1 =~ ~r/^  coder turn ended: \d+ weighted tokens, peak context \d+$/)
           )

    assert "  check failed: 1 findings (format)" in lines
    assert "  check passed" in lines
    assert Enum.any?(lines, &(&1 =~ ~r/^  task 1.1 ticked, commit [0-9a-f]{8}$/))
    assert List.last(lines) == "loop ended: converged, exit 0"
  end

  @tag scenario: "coding-loop/FR-236/S2"
  test "a parked task prints its ask and the loop's exit", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot", "1.2 Then"])}},
        config: "[session_tokens: 220_000, soft_share: 0.8]"
      )

    note = %{
      "partial" => true,
      "done" => "none",
      "not_done" => "all",
      "learned" => "x",
      "fragile" => "x",
      "next" => "x",
      "stable_files" => [],
      "blocked" => "change x has not landed"
    }

    {{{:ok, :waiting, _}, _}, lines} =
      collect(root, [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 180_000, 181_000], soft_note: note},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert "  task 1.1 overflowed: blocked" in lines
    assert "  task 1.1 parked, ask: blocked: task 1.1: change x has not landed" in lines
    assert List.last(lines) == "loop ended: waiting, exit 10"
  end

  @tag scenario: "coding-loop/FR-236/S3"
  test "without a sink the runner prints nothing", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    output =
      ExUnit.CaptureIO.capture_io(fn ->
        assert {{:ok, :converged, _}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
      end)

    assert output == ""
  end

  @tag scenario: "coding-loop/FR-236/S4"
  test "a cache-heavy turn's line shows its weighted tokens and peak context" do
    turn = %{
      "role" => "coder",
      "usage_reported" => true,
      "input" => 400,
      "cache_creation" => 140_000,
      "cache_read" => 17_930_000,
      "output" => 20_000,
      "weighted" => 2_068_400,
      "turn_peak" => 160_002
    }

    assert Progress.line("turn", turn) ==
             "  coder turn ended: 2068400 weighted tokens, peak context 160002"
  end

  @tag scenario: "coding-loop/FR-236/S5"
  test "a turn recorded before the weights is weighed at the default weights" do
    turn = %{
      "role" => "coder",
      "usage_reported" => true,
      "input" => 1_000,
      "cache_creation" => 2_000,
      "cache_read" => 100_000,
      "output" => 3_000,
      "turn_peak" => 103_000
    }

    assert Progress.line("turn", turn) ==
             "  coder turn ended: 28500 weighted tokens, peak context 103000"
  end

  @tag scenario: "coding-loop/FR-237/S2"
  test "with no subject in the note the loop's subject is the change title and the task id",
       %{dir: dir} do
    text = "Prove the kit under rootless, after 3.5. As each account starts it runs"
    root = repo!(dir, %{"add-stock-check" => %{tasks: tasks(["1.1 #{text}"])}})

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["add-stock-check"], [%{write: %{"lib/a.ex" => "a"}}])

    lane = Gatehouse.OpenSpec.TaskCommit.message("add-stock-check", %{id: "1.1", text: text}, [])

    assert subjects(root, "loop/add-stock-check/#{String.slice(loop.id, 0, 8)}") ==
             ["Add stock check 1.1"]

    assert String.starts_with?(lane, "Add stock check 1.1\n")
  end
end
