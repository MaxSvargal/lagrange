defmodule LagrangeGen.GeneratedAppGatesTest do
  @moduledoc "`verification/FR-066`: a generated app gets precommit and prepush from `gatehouse`."
  use ExUnit.Case, async: true

  @base Path.expand("../../priv/base", __DIR__)

  defp section(text, key) do
    [_, rest] = String.split(text, ~r/#{key}:\s*\[/, parts: 2)
    rest |> String.split("]", parts: 2) |> hd()
  end

  @tag scenario: "verification/FR-066/S1"
  test "the scaffold depends on gatehouse and sobelow for dev and test" do
    assert Enum.find(LagrangeGen.dependencies(), &(&1 =~ "{:gatehouse,")) ==
             ~s({:gatehouse, path: "vendor/gatehouse", only: [:dev, :test], runtime: false})

    assert Enum.find(LagrangeGen.dependencies(), &(&1 =~ "{:sobelow,")) ==
             ~s({:sobelow, "~> 0.15", only: [:dev, :test], runtime: false})
  end

  @tag scenario: "verification/FR-066/S2"
  test "the generated config holds the default set and mix.exs the aliases" do
    config = File.read!(Path.join(@base, ".gatehouse.exs"))
    precommit = section(config, "precommit")
    prepush = section(config, "prepush")

    names = fn text -> Regex.scan(~r/:"?([a-z_. ]+)"?/, text) |> Enum.map(&List.last/1) end

    assert names.(precommit) ==
             [
               "compile",
               "deps.unlock",
               "format",
               "test_hygiene",
               "restated deps",
               "encapsulated libraries",
               "append_only",
               "sobelow",
               "quarantine"
             ]

    assert names.(prepush) == names.(precommit) ++ ["framework_pin", "test.affected"]
    assert section(config, "sobelow") =~ ~s(projects: ".")

    mix = File.read!(Path.join(@base, "mix.exs.eex"))
    assert mix =~ ~s(precommit: [&fetch_locked/1, "gatehouse.run precommit"])
    assert mix =~ ~s(check: [&fetch_locked/1, "gatehouse.run prepush"])
    refute mix =~ "prepush:"
  end

  @tag subject: "LagrangeGen.Lanes.base_lanes/one-lane-runs-the-app-suite"
  test "the generated config names a lane table whose one lane takes every selected test" do
    {config, _binding} = Code.eval_file(Path.join(@base, ".gatehouse.exs"))
    table = config[:tests][:lanes]
    selection = %{tests: ["test/shop_web/page_test.exs"], machine_global: MapSet.new()}

    assert Gatehouse.Tests.Affected.lane_files(table.base_lanes(), selection, %{}, nil) ==
             [{"app", ["test/shop_web/page_test.exs"]}]
  end

  @tag scenario: "verification/FR-066/S3"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a hygiene finding in a generated app is printed and passes", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "test"))

    File.write!(Path.join(dir, "test/sleep_test.exs"), """
    defmodule SleepTest do
      use ExUnit.Case
      test "waits", do: Process.sleep(100)
    end
    """)

    assert {:ok, output} = Gatehouse.Gates.run_check(LagrangeGen.TestHygiene.Check, dir)
    assert output =~ "test/sleep_test.exs:3"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Mix.Tasks.LagrangeGen.New/vendors-sibling-path-deps"
  test "every package a vendored package names by a sibling path is vendored", %{tmp_dir: tmp} do
    dir = Path.join(tmp, "shop")
    Mix.Tasks.LagrangeGen.New.run([dir, "--render", "plain", "--app", "shop"])

    named =
      for mix <- Path.wildcard(Path.join(dir, "vendor/*/mix.exs")),
          [_, name] <- Regex.scan(~r{path: "\.\./([a-z_]+)"}, File.read!(mix)),
          uniq: true,
          do: name

    assert "gatehouse_seat" in named
    assert Enum.reject(named, &File.regular?(Path.join([dir, "vendor", &1, "mix.exs"]))) == []
  end
end
