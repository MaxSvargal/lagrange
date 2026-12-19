# protects: coding-loop/FR-10392 the base-red rule, one for every landing route and the upgrade; coding-loop/FR-10396 a static red lands in reds.jsonl with its files
defmodule Gatehouse.LandingTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.{Landing, Reds}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @credo """
  ┃ [W] ↗ There should be no calls to IO.inspect/1.
  ┃       lib/a.ex:12:5 #(A.run)
  """
  @warning """
  warning: variable "x" is unused
      │
   12 │   def f(x), do: 1
      └─ lib/b.ex:12:9: B.f/1
  """

  @tag scenario: "coding-loop/FR-10396/S1"
  test "each output line naming a file is a finding with its file and line" do
    for {output, file, line} <- [
          {@credo, "lib/a.ex", 12},
          {@warning, "lib/b.ex", 12},
          {"contract checksums diverge: openspec/changes/x/contract.yaml",
           "openspec/changes/x/contract.yaml", nil}
        ] do
      assert [%{step: "static", file: ^file, line: ^line}] = Landing.findings("static", output)
    end

    assert [%{file: nil, message: "Ash sections diverge 29"}] =
             Landing.findings("ash_sections", "\nAsh sections diverge 29\n")
  end

  @tag scenario: "coding-loop/FR-10392/S2"
  test "a finding the base has refuses nothing; a new one or one in a written file refuses" do
    old = Landing.findings("static", @credo)
    moved = Landing.findings("static", String.replace(@credo, "12:5", "14:5"))
    new = Landing.findings("static", @warning)

    assert Landing.refusing(moved, base: old) == []
    assert Landing.refusing(moved ++ new, base: old) == new
    assert Landing.refusing(old ++ new, touched: ["lib/b.ex"]) == new
    assert [%{file: nil}] = Landing.refusing(Landing.findings("s", "red"), touched: [])
  end

  @tag scenario: "coding-loop/FR-10396/S1"
  test "a static red without a test file writes one row per file it names", %{tmp_dir: dir} do
    Reds.reset(dir)
    step = %Gatehouse.Step{name: "credo", run: nil, fix: nil}

    capture_io(:stderr, fn ->
      Reds.record(dir, %Gatehouse.Result{step: step, status: :failed, message: @credo <> @warning})
    end)

    rows =
      dir
      |> Reds.path()
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&JSON.decode!/1)

    assert Enum.map(rows, &{&1["step"], &1["file"], &1["line"]}) == [
             {"credo", "lib/a.ex", 12},
             {"credo", "lib/b.ex", 12}
           ]
  end
end
