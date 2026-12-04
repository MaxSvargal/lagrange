# protects: testing/FR-1592
defmodule Gatehouse.Tests.ClosureDataFilesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Closure

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @reader "test/fx/reader_test.exs"
  @others for n <- 1..40, do: "test/fx/other_#{n}_test.exs"
  @users for n <- 1..3, do: "test/fx/user_#{n}_test.exs"

  defp settings(globals) do
    """
    [
      tests: [
        sources: ["lib/**/*.ex", "test/support/**/*.ex"],
        tests: ["test/**/*_test.exs"],
        globals: #{inspect(globals)},
        store: "fx-test-passes"
      ]
    ]
    """
  end

  defp put!(root, path, body) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, body)
  end

  defp test_file(name, body) do
    """
    defmodule Fx.#{name}Test do
      use ExUnit.Case
      test "it", do: #{body}
    end
    """
  end

  defp project!(root, globals, files) do
    base =
      %{
        ".gatehouse.exs" => settings(globals),
        "config/config.exs" => "import Config\n",
        "config/test.exs" => "import Config\n"
      }
      |> Map.merge(Map.new(@others, &{&1, test_file(module_name(&1), ":ok")}))

    for {path, body} <- Map.merge(base, files), do: put!(root, path, body)
    root
  end

  defp module_name(test),
    do: test |> Path.basename("_test.exs") |> Macro.camelize()

  defp selected(root, changed) do
    root
    |> Closure.affected(changed, ports: %{})
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  @tag scenario: "testing/FR-1592/S1"
  test "a data file selects its reader", %{tmp_dir: root} do
    project!(root, ["config/**"], %{
      "config/rates.tsv" => "usd\t1\n",
      @reader => test_file("Reader", ~s|File.read!("config/rates.tsv")|)
    })

    assert selected(root, ["config/rates.tsv"]) == [@reader]
    refute "config/rates.tsv" in Closure.closure(root, hd(@others), ports: %{})
  end

  @tag scenario: "testing/FR-1592/S2"
  test "a support module selects its users", %{tmp_dir: root} do
    users =
      Map.new(@users, fn test ->
        {test, test_file(module_name(test), "Fx.FakeClock.now()")}
      end)

    project!(
      root,
      ["config/**", "test/support/**"],
      Map.merge(users, %{
        "test/support/fake_clock.ex" => "defmodule Fx.FakeClock do\n  def now, do: 0\nend\n"
      })
    )

    assert selected(root, ["test/support/fake_clock.ex"]) == Enum.sort(@users)
  end

  @tag scenario: "testing/FR-1592/S3"
  test "a declared global stays wide", %{tmp_dir: root} do
    project!(root, ["config/**", "config/declared.tsv"], %{
      "config/declared.tsv" => "a\n",
      @reader => test_file("Reader", ~s|File.read!("config/declared.tsv")|)
    })

    everything = Enum.sort([@reader | @others])

    assert selected(root, ["config/test.exs"]) == everything
    assert selected(root, ["config/declared.tsv"]) == everything
  end

  @tag scenario: "testing/FR-1592/S4"
  test "a run-time path widens to its directory", %{tmp_dir: root} do
    project!(root, ["config/**"], %{
      "config/data/a.csv" => "a\n",
      "config/data/b.csv" => "b\n",
      @reader =>
        test_file(
          "Reader",
          ~s|for(name <- ["a", "b"], do: File.read!(Path.join("config/data", name <> ".csv")))|
        )
    })

    assert selected(root, ["config/data/b.csv"]) == [@reader]
    assert selected(root, ["config/data/a.csv"]) == [@reader]
  end

  test "a data file a kept global names stays wide", %{tmp_dir: root} do
    project!(root, ["config/**"], %{
      "config/test.exs" => ~s|import Config\nconfig :fx, rates: "config/rates.tsv"\n|,
      "config/rates.tsv" => "usd\t1\n",
      @reader => test_file("Reader", ~s|File.read!("config/rates.tsv")|)
    })

    assert selected(root, ["config/rates.tsv"]) == Enum.sort([@reader | @others])
  end
end
