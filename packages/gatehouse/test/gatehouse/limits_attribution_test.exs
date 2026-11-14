# protects: verification/FR-1092/S1 S2 S3 S4 - a step answers only for the limits its diff touched
defmodule Gatehouse.LimitsAttributionTest do
  use ExUnit.Case, async: true

  import Gatehouse.DocsRepo, only: [lane!: 2, sized: 1]

  alias Gatehouse.{Complexity, DocRules, GitFixture, Touched}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp gates_over!(dir) do
    lane!(dir, %{
      "docs/agents/gates.md" => sized(16_000),
      "docs/bytes.ceiling" => "CLAUDE.md 600\ndocs/agents/gates.md 14742\n"
    })
  end

  @tag scenario: "verification/FR-1092/S1"
  test "an untouched overrun is not the lane's", %{tmp_dir: dir} do
    gates_over!(dir)
    GitFixture.put!(dir, "packages/lagrange_engine/lib/a.ex", "defmodule A, do: nil\n")
    GitFixture.commit!(dir, "engine work")

    assert DocRules.main([], dir) == :ok
    refute_received {:mix_shell, :info, [:yellow, _]}
  end

  @tag scenario: "verification/FR-1092/S2"
  test "a touched overrun is the lane's, even when committed before the run", %{tmp_dir: dir} do
    gates_over!(dir)
    GitFixture.put!(dir, "docs/agents/gates.md", sized(16_100))
    GitFixture.commit!(dir, "gates prose")

    assert {:warned,
            "docs/agents/gates.md: 16100 bytes, over its row of 14742 in docs/bytes.ceiling"} =
             DocRules.main([], dir)
  end

  @tag scenario: "verification/FR-1092/S3"
  test "a pool member touches the pool", %{tmp_dir: dir} do
    lane!(dir, %{
      "docs/agents/testing-tiers.md" => sized(3000),
      "docs/agents/testing-runs.md" => sized(3000),
      "docs/bytes.ceiling" => "CLAUDE.md 600\ndocs/agents/testing*.md 5000\n"
    })

    GitFixture.put!(dir, "docs/agents/testing-tiers.md", sized(3100))

    assert {:warned, text} = DocRules.main([], dir)

    assert text ==
             "docs/agents/testing*.md: 6100 bytes in 2 docs, over its row of 5000 in docs/bytes.ceiling"
  end

  defp module(name, lines) do
    body = Enum.map_join(1..(lines - 2), "\n", &"  def f#{&1}, do: #{&1}")
    "defmodule #{name} do\n#{body}\nend\n"
  end

  @tag scenario: "verification/FR-1092/S4"
  test "a new violation in a touched file names that file alone", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{
      "packages/p/lib/big.ex" => module("Big", 450),
      "packages/p/lib/grow.ex" => module("Grow", 390),
      "packages/p/complexity.ceiling" => "modules_over_400 0\n"
    })

    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
    GitFixture.put!(dir, "packages/p/lib/grow.ex", module("Grow", 410))
    GitFixture.commit!(dir, "grow")

    assert [finding] = Complexity.findings(dir)
    assert finding.message == "modules_over_400 2 > 0: packages/p/lib/grow.ex Grow 410"
    assert Complexity.findings(dir, :all) |> hd() |> Map.get(:message) =~ "big.ex"
  end

  test "a run with no base touches every file", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{"a.md" => "a\n"})
    assert Touched.files(dir) == :all
  end
end
