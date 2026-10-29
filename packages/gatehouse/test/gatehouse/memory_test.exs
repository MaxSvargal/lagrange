defmodule Gatehouse.MemoryTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Memory, Result, Step}

  @mb 1024 * 1024

  defp result(name, peak_mb),
    do: %Result{
      step: struct!(Step, name: name, run: fn _ -> :ok end, fix: {:edit, "x"}),
      status: :ok,
      peak: peak_mb * @mb
    }

  @tag scenario: "verification/FR-905/S1"
  test "a step past double its baseline plus 100 MB fails naming its peak and baseline" do
    [over, within] =
      Gates.held([result("lint", 400), result("compile", 150)], %{"lint" => 50, "compile" => 50})

    assert %Result{status: :failed, message: message} = over
    assert message =~ "lint peaked at 400 MB against its baseline of 50 MB"
    assert %Result{status: :ok} = within
    assert Gates.summary([within]) =~ ~r/compile\s+ok\s+0\.0\s+150 MB/
  end

  @tag scenario: "verification/FR-905/S2"
  test "--write keeps the rows the last run did not measure" do
    accepted = Memory.read(Memory.render(%{"lint" => 50, "compile" => 300}))
    assert Memory.merged(accepted, %{"lint" => 80}) == %{"lint" => 80, "compile" => 300}
  end
end
