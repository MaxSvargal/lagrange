defmodule Gatehouse.GatesSummaryErrorTest do
  @moduledoc "A failed step's error text is printed and kept (`testing/FR-1322`, `testing/FR-1323`)."
  # protects: the summary of a red prepush names why a step failed, not only its fix hint
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Result, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp failed(name, message, fix \\ {:run, "mix lagrange.loop rehearse CHANGE"}) do
    %Result{
      step: %Step{name: name, run: fn _ -> :ok end, fix: fix},
      status: :failed,
      message: message,
      seconds: 16.0
    }
  end

  defp ok(name),
    do: %Result{step: %Step{name: name, run: fn _ -> :ok end, fix: nil}, status: :ok}

  defp with_run(opts, fun) do
    Gatehouse.Config.with_override(:root, opts[:root], fn ->
      Gatehouse.Config.with_override(:step_run_id, opts[:run_id], fun)
    end)
  end

  # Runs the report with a process shell and returns everything it printed.
  defp report(results, opts) do
    Mix.shell(Mix.Shell.Process)
    assert_raise Mix.Error, fn -> with_run(opts, fn -> Gates.report("prepush", results) end) end
    drain([])
  end

  defp drain(acc) do
    receive do
      {:mix_shell, _kind, [text]} -> drain([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  @tag scenario: "testing/FR-1322/S1"
  test "the changes that need a rehearsal are named in the row and the closing block",
       %{tmp_dir: dir} do
    out =
      report([failed("loop.rehearsal", "no rehearsal for: a, b, c")], root: dir, run_id: "r1")

    [summary, closing] = String.split(out, "failed steps:", parts: 2)
    assert summary =~ "no rehearsal for: a, b, c"
    assert summary =~ "mix lagrange.loop rehearse CHANGE"
    assert closing =~ "loop.rehearsal"
    assert closing =~ "no rehearsal for: a, b, c"
  end

  @tag scenario: "testing/FR-1322/S2"
  test "long text is bounded to 20 lines and names the file", %{tmp_dir: dir} do
    text = Enum.map_join(1..150, "\n", &"line #{&1}")
    out = report([failed("text", text)], root: dir, run_id: "r2")
    [_before, closing] = String.split(out, "failed steps:", parts: 2)

    assert closing =~ "line 20"
    refute closing =~ "line 21\n"
    assert closing =~ "130 more lines in"
    assert closing =~ Path.join([dir, "_build", "gatehouse", "prepush-steps", "r2", "text.log"])
  end

  @tag scenario: "testing/FR-1322/S3"
  test "no text, the hint alone and no empty error line", %{tmp_dir: dir} do
    out = report([failed("text", nil, {:edit, "the text file"})], root: dir, run_id: "r3")

    assert out =~ "edit the text file"
    refute out =~ "failed steps:"
    refute out =~ ~r/\n\s*\n\s*\n/
  end

  @tag scenario: "testing/FR-1323/S1"
  test "the log of a failed step holds all its lines and the row names it", %{tmp_dir: dir} do
    text = Enum.map_join(1..300, "\n", &"line #{&1}")
    out = report([failed("text", text)], root: dir, run_id: "r4")

    path = Path.join([dir, "_build", "gatehouse", "prepush-steps", "r4", "text.log"])
    assert File.read!(path) |> String.split("\n", trim: true) |> length() == 300
    [summary, _closing] = String.split(out, "failed steps:", parts: 2)
    assert summary =~ path
  end

  @tag scenario: "testing/FR-1323/S2"
  test "a passed step leaves nothing", %{tmp_dir: dir} do
    Mix.shell(Mix.Shell.Process)
    with_run([root: dir, run_id: "r5"], fn -> Gates.report("prepush", [ok("text")]) end)

    refute File.exists?(Path.join([dir, "_build", "gatehouse", "prepush-steps", "r5"]))
  end

  @tag scenario: "testing/FR-1323/S3"
  test "old runs are pruned to 20", %{tmp_dir: dir} do
    base = Path.join([dir, "_build", "gatehouse", "prepush-steps"])

    for n <- 1..20 do
      File.mkdir_p!(Path.join(base, "run-" <> String.pad_leading("#{n}", 4, "0")))
    end

    report([failed("text", "boom")], root: dir, run_id: "run-0099")

    dirs = base |> File.ls!() |> Enum.sort()
    assert length(dirs) == 20
    refute "run-0001" in dirs
    assert "run-0099" in dirs
  end

  test "a gate other than prepush writes no log", %{tmp_dir: dir} do
    Mix.shell(Mix.Shell.Process)

    assert_raise Mix.Error, fn ->
      with_run([root: dir, run_id: "r6"], fn ->
        Gates.report("precommit", [failed("text", "boom")])
      end)
    end

    refute File.exists?(Path.join([dir, "_build", "gatehouse", "prepush-steps"]))
  end
end
