defmodule Gatehouse.ReviewTest.Quiet do
  @behaviour Gatehouse.Review.Source
  def name, do: :quiet
  def run(_diff, _opts), do: {:ok, []}
end

defmodule Gatehouse.ReviewTest.Missing do
  @behaviour Gatehouse.Review.Source
  def name, do: :missing
  def run(_diff, _opts), do: {:not_run, "no tool on this host"}
end

defmodule Gatehouse.ReviewTest.Loud do
  @behaviour Gatehouse.Review.Source
  def name, do: :loud

  def run(_diff, _opts) do
    {:ok,
     [
       Gatehouse.Review.Finding.new!(
         source: :blast,
         rule: "loud",
         file: "lib/a.ex",
         line: 2,
         claim: "says so.",
         failure: "it breaks."
       )
     ]}
  end
end

defmodule Gatehouse.ReviewTest do
  @moduledoc "`verification/FR-906`: a diff gets one report."
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Review
  alias Gatehouse.Review.Finding
  alias Gatehouse.ReviewTest.{Loud, Missing, Quiet}

  @moduletag :tmp_dir

  defp review(dir, sources, opts \\ []) do
    Review.run(
      dir,
      [base: "main", settings: [sources: sources, judge: nil, mutant_budget: 1000, yield: nil]] ++
        opts
    )
  end

  setup %{tmp_dir: dir} do
    repo!(dir, %{"lib/a.ex" => "defmodule A do\n  def a, do: 1\nend\n"})
    put!(dir, "lib/a.ex", "defmodule A do\n  def a, do: 2\nend\n")
    %{dir: dir}
  end

  @tag scenario: "verification/FR-906/S2"
  test "nothing found while a source could not run names it and does not call the diff clean",
       %{dir: dir} do
    report = review(dir, [Quiet, Missing])

    assert report.findings == []
    assert Review.not_run(report) == [{:missing, "no tool on this host"}]

    text = Review.markdown(report)
    assert text =~ "Not run: missing, no tool on this host."
    assert text =~ "Not a clean diff: missing did not run."
    refute text =~ "No findings from any source"

    json = JSON.decode!(Review.json(report))

    assert %{"name" => "missing", "status" => "not_run", "reason" => "no tool on this host"} in json[
             "sources"
           ]
  end

  test "a source left out by --source is listed as not run", %{dir: dir} do
    report = review(dir, [Quiet], only: [:other])
    assert Review.not_run(report) == [{:quiet, "not selected by --source"}]
  end

  test "each finding names its file, line, claim and failure", %{dir: dir} do
    report = review(dir, [Loud])
    assert [%Finding{file: "lib/a.ex", line: 2}] = report.findings
    assert Review.markdown(report) =~ "- `lib/a.ex:2` blast/loud: says so. Fails: it breaks."
  end

  test "a finding without a failure is refused" do
    assert_raise ArgumentError, fn ->
      Finding.new!(source: :blast, rule: "r", file: "f", line: 1, claim: "c", failure: " ")
    end
  end
end
