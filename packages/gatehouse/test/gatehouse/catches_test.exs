defmodule Gatehouse.CatchesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Catches, Gates, Result, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(main)
    git!(main, ~w(init -b main -q))
    File.write!(Path.join(main, "a.txt"), "a")
    git!(main, ~w(add .))
    git!(main, ~w(-c user.email=t@t -c user.name=t commit -q -m a))
    git!(main, ["worktree", "add", "-q", Path.join(dir, "lane")])

    %{main: main, lane: Path.join(dir, "lane")}
  end

  @tag subject: "verification/FR-078/S1"
  test "a failing step is recorded in the ledger every worktree shares", %{main: main, lane: lane} do
    Catches.record(main, "precommit", Gates.run([step("compile"), step("format")]))

    Catches.record(
      lane,
      "precommit",
      Gates.run([step("compile"), step("format", fn _ -> Mix.raise("unformatted") end)])
    )

    assert Catches.path(main) == Catches.path(lane)

    rows =
      main
      |> Catches.path()
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&String.split(&1, "\t"))

    assert [
             [_, "precommit", "compile", "ok", _, _],
             [_, "precommit", "format", "ok", _, _],
             [_, "precommit", "compile", "ok", _, _],
             [_, "precommit", "format", "failed", _, head, "unformatted"]
           ] = rows

    assert head != ""
  end

  @tag subject: "verification/FR-078/S2"
  test "an unwritable ledger is printed and the gate still passes", %{main: main} do
    dir = main |> Catches.path() |> Path.dirname()
    File.mkdir_p!(dir)
    File.chmod!(dir, 0o500)
    on_exit(fn -> File.chmod(dir, 0o700) end)

    results = Gates.run([step("compile")])

    assert Catches.record(main, "precommit", results) == :ok
    assert_received {:mix_shell, :error, ["catch ledger not written: " <> _]}
    assert Gates.report("precommit", results) == :ok
  end

  @tag subject: "verification/FR-078/earlier"
  test "a step passed in an earlier run is not a row", %{main: main} do
    Catches.record(main, "prepush", [%Result{step: step("compile"), status: :earlier}])
    refute File.exists?(Catches.path(main))
  end

  @tag subject: "Gatehouse.Tests.Repeat.package_reports/3"
  test "a failed row ends with what the step said, so a seed that ran no tests says why",
       %{main: main} do
    report =
      Enum.join(
        [
          "package_repeat failed:",
          "  packages/a: seed 7 ran no tests after 0.5 min; its output ended:",
          "** (CompileError) lib/a.ex:1: undefined function b/0"
        ],
        "\n"
      )

    Catches.record(
      main,
      "prepush",
      Gates.run([step("package_repeat", fn _ -> Mix.raise(report) end)])
    )

    [row] = main |> Catches.path() |> File.read!() |> String.split("\n", trim: true)

    assert [_, "prepush", "package_repeat", "failed", _, _, detail] = String.split(row, "\t")
    assert detail =~ "packages/a: seed 7 ran no tests after 0.5 min; its output ended:"
    assert detail =~ "(CompileError) lib/a.ex:1: undefined function b/0"
  end

  defp step(name, run \\ fn _ -> :ok end), do: %Step{name: name, run: run, fix: {:edit, "x"}}

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
end
