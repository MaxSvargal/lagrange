defmodule Gatehouse.ComplexityTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Complexity

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp module(name, lines) do
    body = Enum.map_join(1..lines, "\n", &"  def f#{&1}, do: #{&1}")
    "defmodule #{name} do\n#{body}\nend\n"
  end

  defp measures(dir) do
    [{"packages/p", measures}] = Complexity.measure(dir)
    Map.new(measures, fn {row, {count, _named}} -> {row, count} end)
  end

  @tag subject: "testing/FR-299/S1"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "one more module past 400 lines than the ceiling allows is reported by its path", %{
    tmp_dir: dir
  } do
    put(dir, "packages/p/lib/big.ex", module("Big", 410))
    put(dir, "packages/p/lib/small.ex", module("Small", 10))
    Complexity.write(dir)

    assert Complexity.findings(dir) == []

    put(dir, "packages/p/lib/grown.ex", module("Grown", 401))

    assert [finding] = Complexity.findings(dir)
    assert finding.file == "packages/p/complexity.ceiling"
    assert finding.message =~ "modules_over_400 2 > 1"
    assert finding.message =~ "packages/p/lib/grown.ex Grown 403"
  end

  @tag subject: "testing/FR-299/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "writing lowers a row above its measure, adds a missing one and never raises one", %{
    tmp_dir: dir
  } do
    put(dir, "packages/p/lib/big.ex", module("Big", 410))

    put(
      dir,
      "packages/p/complexity.ceiling",
      "# kept\nmodules_over_400 0\nfunctions_over_40 7 # change: c\nretired 3\n"
    )

    assert Complexity.write(dir) == ["packages/p/complexity.ceiling"]

    assert File.read!(Path.join(dir, "packages/p/complexity.ceiling")) ==
             "# kept\nmodules_over_400 0\nfunctions_over_40 0 # change: c\nretired 3\n" <>
               "moduledocs_over_15 0\nconfig_keys 0\nenv_vars 0\nsingle_impl_behaviours 0\n"

    assert [%{message: "modules_over_400 1 > 0: " <> _}] = Complexity.findings(dir)
    assert Complexity.write(dir) == []
  end

  @tag subject: "Gatehouse.Complexity.measure/1/counts-each-measure"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "functions exclude heredoc lines; config, env and lone behaviours count once", %{
    tmp_dir: dir
  } do
    heredoc = Enum.map_join(1..60, "\n", &"    line #{&1}")
    code = Enum.map_join(1..41, "\n", &"    x#{&1} = #{&1}")
    doc = Enum.map_join(1..16, "\n", &"  doc #{&1}")

    put(dir, "packages/p/lib/a.ex", """
    defmodule P.A do
      @moduledoc \"\"\"
    #{doc}
      \"\"\"
      @callback run() :: :ok
      def templated do
        \"\"\"
    #{heredoc}
        \"\"\"
      end

      def long do
    #{code}
      end

      def reads do
        {Application.get_env(:p, :key), :p |> Application.fetch_env!(:key),
         System.get_env("P_VAR"), "P_VAR" |> System.fetch_env!()}
      end
    end
    """)

    put(dir, "packages/p/lib/b.ex", """
    defmodule P.B do
      @callback go() :: :ok
    end

    defmodule P.Impl do
      alias P.{A, B}
      @behaviour A
      @behaviour B
    end
    """)

    put(dir, "packages/p/test/support/mocks.ex", "Mox.defmock(P.BMock, for: P.B)\n")

    assert measures(dir) == %{
             "modules_over_400" => 0,
             "functions_over_40" => 1,
             "moduledocs_over_15" => 1,
             "config_keys" => 1,
             "env_vars" => 1,
             "single_impl_behaviours" => 1
           }
  end

  @tag subject: "testing/FR-930/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a lowered row keeps its owner and end date", %{tmp_dir: dir} do
    put(dir, "packages/p/lib/small.ex", module("Small", 10))

    put(
      dir,
      "packages/p/complexity.ceiling",
      "modules_over_400 4  # owner: @ana until: 2027-01-01\n"
    )

    Complexity.write(dir)

    assert File.read!(Path.join(dir, "packages/p/complexity.ceiling")) =~
             ~r/\Amodules_over_400 0  # owner: @ana until: 2027-01-01\n/
  end

  @tag subject: "testing/FR-930/S3"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a write lowers a row to the measure plus its entry's headroom", %{tmp_dir: dir} do
    put(dir, "packages/p/lib/big.ex", module("Big", 410))
    put(dir, "packages/p/complexity.ceiling", "modules_over_400 6\n")

    put(dir, ".gatehouse.exs", """
    [bookkeeping: [ratchets: [{"**/complexity.ceiling", owner: "@ana", headroom: 2}]]]
    """)

    Complexity.write(dir)

    assert File.read!(Path.join(dir, "packages/p/complexity.ceiling")) =~
             ~r/\Amodules_over_400 3\n/
  end

  defp first_row!(dir) do
    put(dir, "packages/p/lib/big.ex", module("Big", 410))
    assert Complexity.write(dir) == ["packages/p/complexity.ceiling"]
    File.read!(Path.join(dir, "packages/p/complexity.ceiling"))
  end

  @tag scenario: "verification/FR-1145/S1"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a package with no file gets six rows and then reports nothing", %{tmp_dir: dir} do
    text = first_row!(dir)

    assert text =~ ~r/^modules_over_400 1$/m
    assert length(String.split(text, "\n", trim: true)) == 6
    assert Complexity.findings(dir, :all) == []
  end

  @tag scenario: "verification/FR-1145/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a first row is at the measure and carries no comment", %{tmp_dir: dir} do
    text = first_row!(dir)

    rows =
      for line <- String.split(text, "\n", trim: true), into: %{} do
        [key, value] = String.split(line, " ")
        {key, String.to_integer(value)}
      end

    assert rows == measures(dir)
    refute text =~ "#"
  end

  @tag scenario: "verification/FR-1145/S3"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a second write writes no path and leaves the bytes", %{tmp_dir: dir} do
    text = first_row!(dir)

    assert Complexity.write(dir) == []
    assert File.read!(Path.join(dir, "packages/p/complexity.ceiling")) == text
  end

  defp two_packages!(dir) do
    put(dir, ".gatehouse.exs", "[complexity: [packages: \"packages/*\"]]\n")
    put(dir, "packages/a/lib/a.ex", module("A", 410))
    put(dir, "packages/b/lib/b.ex", module("B", 10))
  end

  defp ceiling(dir, package), do: Path.join([dir, "packages", package, "complexity.ceiling"])

  @tag scenario: "verification/FR-1146/S1"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a scoped write writes that package only", %{tmp_dir: dir} do
    two_packages!(dir)

    Mix.Tasks.Gatehouse.Complexity.main(["--write", "--package", "packages/a"], dir)

    assert File.regular?(ceiling(dir, "a"))
    refute File.exists?(ceiling(dir, "b"))
  end

  @tag scenario: "verification/FR-1146/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a scoped write leaves another package's rows as they were", %{tmp_dir: dir} do
    two_packages!(dir)
    before = "modules_over_400 9\nfunctions_over_40 9\n"
    File.write!(ceiling(dir, "b"), before)

    assert Complexity.write(dir, "packages/a") == {:ok, ["packages/a/complexity.ceiling"]}
    assert File.read!(ceiling(dir, "b")) == before
  end

  @tag scenario: "verification/FR-1146/S3"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a directory that is not a package exits 1 naming the glob and writes nothing", %{
    tmp_dir: dir
  } do
    two_packages!(dir)
    put(dir, "docs/lib/d.ex", module("D", 10))

    assert_raise Mix.Error, ~r/packages\/\*/, fn ->
      Mix.Tasks.Gatehouse.Complexity.main(["--write", "--package", "docs"], dir)
    end

    refute File.exists?(ceiling(dir, "a"))
    refute File.exists?(ceiling(dir, "b"))
    refute File.exists?(Path.join(dir, "docs/complexity.ceiling"))
  end

  @tag scenario: "verification/FR-1146/S4"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a write with no scope writes every package", %{tmp_dir: dir} do
    two_packages!(dir)

    Mix.Tasks.Gatehouse.Complexity.main(["--write"], dir)

    assert File.regular?(ceiling(dir, "a"))
    assert File.regular?(ceiling(dir, "b"))
  end
end
