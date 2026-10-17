defmodule Axonn.Verification.HandMadeLinesTest do
  @moduledoc """
  Reports each context whose hand-made test lines grew past
  `ops/baselines/hand_made_test_lines.tsv`; report-only until M7.
  """
  use ExUnit.Case, async: true
  # guards: hand-made test lines: a context that grew is printed, never failed

  alias Axonn.Examples.HandMade

  @root Path.expand("../../../../..", __DIR__)

  test "contexts whose hand-made test lines grew past the baseline are printed" do
    path = HandMade.baseline_path(@root)
    baseline = if File.exists?(path), do: path |> File.read!() |> HandMade.from_tsv(), else: %{}

    for {context, before, now} <- HandMade.grown(baseline, HandMade.measure(@root)) do
      IO.puts("hand-made test lines grew in #{context}: #{before} -> #{now}")
    end
  end

  test "growth is measured per context, a new context counting from zero" do
    assert HandMade.grown(%{"routing" => 10, "billing" => 5}, %{
             "routing" => 9,
             "billing" => 6,
             "design" => 1
           }) == [{"billing", 5, 6}, {"design", 0, 1}]

    assert HandMade.from_tsv(HandMade.to_tsv(%{"routing" => 3})) == %{"routing" => 3}
  end
end
