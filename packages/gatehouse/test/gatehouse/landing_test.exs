# protects: coding-loop/FR-10392 the base-red rule, one for every landing route and the upgrade; coding-loop/FR-10396 a static red lands in reds.jsonl with its files
# protects: landing/FR-014 - a base tip the host had no room for is never kept as red.
defmodule Gatehouse.LandingTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.{Config, GitFixture, Landing, Reds}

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

  @tag scenario: "landing/FR-014/S3"
  test "a base the host had no room for is no verdict and is read again", %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    GitFixture.repo!(repo, %{"mix.exs" => "[]\n", "a.md" => "old\n"})
    GitFixture.git!(repo, ["worktree", "add", "-q", "--detach", Path.join(dir, "lane")])
    lane = Path.join(dir, "lane")
    File.write!(Path.join(lane, "a.md"), "new\n")
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    if [ -f #{dir}/full ] && grep -q "$(cat #{dir}/full)" a.md; then echo "the host is busy"; exit 75; fi
    echo "a.md:1: red"; exit 1
    """)

    File.chmod!(mix, 0o755)
    checks = fn -> Config.with_scoped(:mix, mix, fn -> Landing.checks(lane, "HEAD") end) end

    for full <- ["new", "old"] do
      File.write!(Path.join(dir, "full"), full)
      assert checks.() == {:lost, "the host is busy\n"}
    end

    File.rm!(Path.join(dir, "full"))
    assert {:ok, [%{file: "a.md"}]} = checks.()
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
