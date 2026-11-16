defmodule Ops.PackageTmpDirRunTest do
  @moduledoc """
  A package test that tags `:tmp_dir` plainly shares `tmp/<module>/<test>`
  with every other run of its suite in the checkout, and ExUnit removes the
  directory before each test. The seeded repeats of a push and of the
  hand-back trial run one suite side by side, so such a test loses its files
  to a sibling run.
  """
  # guards: a package test's :tmp_dir is `Gatehouse.Tests.TmpDir.run()`, one folder per run
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)
  @plain ~r/^\s*@(?:module|describe)?tag :tmp_dir\s*$/

  @tag scenario: "testing/FR-1261/S1"
  test "no package test tags :tmp_dir without the run folder" do
    plain =
      for file <- Path.wildcard(Path.join(@root, "packages/*/test/**/*_test.exs")),
          not String.ends_with?(file, "shares_machine_claim_test.exs"),
          {line, n} <- file |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          Regex.match?(@plain, line),
          do: "#{Path.relative_to(file, @root)}:#{n}"

    assert plain == [],
           "tag these `tmp_dir: Gatehouse.Tests.TmpDir.run()`:\n" <> Enum.join(plain, "\n")
  end
end
