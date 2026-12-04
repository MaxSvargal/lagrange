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

  @tag scenario: "coding-loop/FR-1510/S1"
  test "a memory overrun with report-only findings leads with the peak and its fix" do
    report = %{result("source_rules", 191) | message: "hygiene_ceiling: 1 > 0"}

    [%Result{status: :failed, message: message}] =
      Gates.held([report], %{"source_rules" => 36})

    assert String.starts_with?(
             message,
             "source_rules peaked at 191 MB against its baseline of 36 MB, at load unknown; " <>
               "`mix gatehouse.memory --write` accepts it"
           )

    [lead, reported] = String.split(message, "\nreport-only findings:\n")
    refute lead =~ "hygiene_ceiling"
    assert reported == "hygiene_ceiling: 1 > 0"
  end

  @tag scenario: "verification/FR-905/S2"
  test "--write keeps the rows the last run did not measure" do
    text = Memory.render(%{"lint" => 50, "compile" => 300})

    assert text |> Memory.rewrite(%{"lint" => 80}, ["lint", "compile"]) |> Memory.read() ==
             %{"lint" => 80, "compile" => 300}
  end

  @tag scenario: "testing/FR-930/S1"
  test "a row naming no gate step is stale, and a unit row never is" do
    text = "# peaks\nlint\t50  # owner: @ana until: 2027-01-01\ngone\t10\nunit:case\t5\n"

    assert Memory.read(text) == %{"lint" => 50, "gone" => 10, "unit:case" => 5}
    assert Memory.stale(text, ["lint"]) == [{3, "gone"}]
  end

  @tag scenario: "testing/FR-930/S2"
  test "--write drops a stale row and keeps each kept row's owner and date" do
    text = "# peaks\nlint\t50  # owner: @ana until: 2027-01-01\ngone\t10\nunit:case\t5\n"

    assert Memory.rewrite(text, %{"lint" => 80, "new" => 20}, ["lint", "new"]) ==
             "# peaks\nlint\t80  # owner: @ana until: 2027-01-01\nunit:case\t5\nnew\t20\n"
  end
end
