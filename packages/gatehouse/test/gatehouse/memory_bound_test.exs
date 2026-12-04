defmodule Gatehouse.MemoryBoundTest do
  # protects: gates/FR-024 a step over its memory bound runs once more
  # alone and fails the gate only when the second peak is over too; a step
  # within its bound runs once.
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Result, Step}

  @mb 1024 * 1024
  @accepted %{"lint" => 17}

  defp result(peak_mb, load),
    do: %Result{
      step: struct!(Step, name: "lint", run: fn _ -> :ok end, fix: {:edit, "x"}),
      status: :ok,
      peak: peak_mb * @mb,
      stats: %{"load_max" => load}
    }

  # A scripted run alone: it says it ran and answers its peak and load.
  defp alone(peak_mb, load) do
    test = self()

    fn %Result{step: %{name: name}} ->
      send(test, {:alone, name})
      %{peak: peak_mb * @mb, load: load}
    end
  end

  @tag scenario: "gates/FR-024/S1"
  test "a load artefact passes and names both peaks and both loads" do
    [held] = Gates.held([result(150, 40)], @accepted, alone(20, 3))

    assert_received {:alone, "lint"}
    assert %Result{status: :ok, message: message} = held
    assert message =~ "lint peaked at 150 MB against its baseline of 17 MB, at load 40"
    assert message =~ "run alone it peaked at 20 MB at load 3"
    assert Gates.summary([held]) =~ "lint peaked at 150 MB"
  end

  @tag scenario: "gates/FR-024/S2"
  test "a real growth fails naming the step, both peaks, the baseline and the loads" do
    [held] = Gates.held([result(150, 40)], @accepted, alone(150, 2))

    assert_received {:alone, "lint"}
    assert %Result{status: :failed, owner: :person, message: message} = held
    assert message =~ "lint peaked at 150 MB against its baseline of 17 MB, at load 40"
    assert message =~ "run alone it peaked at 150 MB at load 2"
    assert message =~ "`mix gatehouse.memory --write` accepts it"
  end

  @tag scenario: "gates/FR-024/S3"
  test "a step within its bound runs once" do
    [held] = Gates.held([result(30, 40)], @accepted, alone(500, 1))

    refute_received {:alone, _}
    assert %Result{status: :ok, message: nil} = held
  end
end
