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
end
