defmodule Gatehouse.ReviewYieldTest do
  @moduledoc "`verification/FR-908`: a rule's yield is measured."
  use ExUnit.Case, async: true

  alias Gatehouse.Review.{Finding, Yield}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp finding(line, rule \\ "blast.removed") do
    Finding.new!(
      source: :blast,
      rule: rule,
      file: "lib/a.ex",
      line: line,
      claim: "calls A.go/1",
      failure: "it no longer resolves."
    )
  end

  defp record(dir, findings, sources \\ [blast: :ran], branch \\ "feature") do
    :ok =
      Yield.record(
        Path.join(dir, "review.tsv"),
        dir,
        %{sources: sources, findings: findings},
        branch
      )
  end

  defp rule(dir, name),
    do: dir |> Path.join("review.tsv") |> Yield.rules() |> Enum.find(&(&1.rule == name))

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "lib"))
    lines = for n <- 1..20, do: "  x#{n} = A.go(#{n})"
    File.write!(Path.join(dir, "lib/a.ex"), Enum.join(lines, "\n") <> "\n")
    %{dir: dir}
  end

  @tag scenario: "verification/FR-908/S1"
  test "a finding gone from a later run on its branch counts as acted on", %{dir: dir} do
    record(dir, [finding(2)])
    record(dir, [finding(2)], blast: :ran)
    assert %{firings: 1, acted: 0} = rule(dir, "blast.removed")

    record(dir, [], blast: {:not_run, "skipped"})
    record(dir, [], [blast: :ran], "other")
    assert %{firings: 1, acted: 0} = rule(dir, "blast.removed")

    record(dir, [])
    assert %{firings: 1, acted: 1} = rule(dir, "blast.removed")
  end

  @tag scenario: "verification/FR-908/S2"
  test "a rule with 20 firings and 5 acted on is listed for removal", %{dir: dir} do
    record(dir, Enum.map(1..20, &finding/1) ++ [finding(1, "blast.changed")])
    record(dir, Enum.map(6..20, &finding/1))

    assert %{firings: 20, acted: 5, remove?: true} = rule(dir, "blast.removed")
    assert %{firings: 1, acted: 1, remove?: false} = rule(dir, "blast.changed")

    listing = dir |> Path.join("review.tsv") |> Yield.rules() |> Yield.listing()
    assert listing =~ "| blast.removed | blast | 20 | 5 | remove:"
    assert listing =~ "| blast.changed | blast | 1 | 1 | keep |"
  end

  test "a line moved down ten lines keeps its fingerprint", %{dir: dir} do
    before = Yield.fingerprint(dir, finding(2))
    path = Path.join(dir, "lib/a.ex")
    [first, second | rest] = path |> File.read!() |> String.split("\n")
    {upper, lower} = Enum.split(rest, 10)
    File.write!(path, Enum.join([first | upper] ++ ["    " <> second] ++ lower, "\n"))

    assert Yield.fingerprint(dir, finding(12)) == before
    refute Yield.fingerprint(dir, finding(2)) == before
  end
end
