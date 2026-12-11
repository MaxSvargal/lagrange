defmodule Gatehouse.PresetTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Brief, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp brief(dir) do
    Brief.main(["--gates"], dir)
    assert_received {:mix_shell, :info, [text]}
    text
  end

  defp section(text, title) do
    [_, rest] = String.split(text, title, parts: 2)
    rest |> String.split("\n\n`mix", parts: 2) |> hd()
  end

  defp names(section),
    do: for([_, name] <- Regex.scan(~r/^\| `([^`]+)` \|/m, section), do: name)

  @tag scenario: "testing/FR-1132/S1"
  test "the preset brings the steps a product skipped", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{".gatehouse.exs" => "[gates: [preset: :product]]\n"})

    text = brief(dir)
    precommit = names(section(text, "`mix precommit`:"))
    prepush = Gatehouse.Gates.steps(:prepush, Gatehouse.Config.read(dir)) |> Enum.map(& &1.name)

    for step <- ~w(text readonly registries test_integrity deprecations shellcheck),
        do: assert(step in precommit, "precommit lacks #{step}")

    for step <- ~w(sobelow test.affected), do: assert(step in prepush, "prepush lacks #{step}")
    refute "sobelow" in precommit
    assert prepush -- precommit == ~w(connection sobelow deps.audit test.affected)
  end

  test "a listed step joins the preset's and a skip with its reason leaves it, named in the brief",
       %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{
      ".gatehouse.exs" => """
      [gates: [preset: :product, precommit: [:doc_rules], skip: [text: "Russian copy until its locale ships"]]]
      """
    })

    steps = Gatehouse.Gates.steps(:precommit, Gatehouse.Config.read(dir)) |> Enum.map(& &1.name)
    assert "doc_rules" in steps
    refute "text" in steps

    assert brief(dir) =~ "| `text` | Russian copy until its locale ships |"
  end

  @tag scenario: "testing/FR-1132/S2"
  test "a skip without a reason stops the gate naming the step and asking for one",
       %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{".gatehouse.exs" => "[gates: [preset: :product, skip: [:text]]]\n"})

    for gate <- [:precommit, :prepush] do
      error =
        assert_raise ArgumentError, fn ->
          Gatehouse.Gates.steps(gate, Gatehouse.Config.read(dir))
        end

      assert error.message =~ ":text"
      assert error.message =~ "reason"
    end
  end

  # protects: testing/FR-1838 - the product precommit holds retired_helpers after ceilings, scoped to its inputs
  test "the product precommit runs retired_helpers after ceilings and skips a diff it cannot affect" do
    steps = :product |> Gatehouse.Preset.steps(:precommit) |> Gatehouse.Steps.build()
    names = Enum.map(steps, & &1.name)

    assert Enum.drop_while(names, &(&1 != "ceilings")) |> Enum.take(2) ==
             ~w(ceilings retired_helpers)

    step = Enum.find(steps, &(&1.name == "retired_helpers"))
    plan = &Gatehouse.Planner.plan(step, &1, fn _, _ -> flunk("no planner") end)

    assert plan.(["lib/shop.ex", "config/config.exs", "README.md"]) == :skip

    for path <- ~w(.gatehouse.exs retired_helpers.ceiling test/shop/order_test.exs),
        do: assert(plan.([path]) == {:run, []}, path)
  end

  test "gates: without a preset lists only its own steps" do
    assert [:format] |> Gatehouse.Steps.build() |> Enum.map(& &1.name) == ["format"]

    assert Gatehouse.Gates.steps(:precommit, gates: [precommit: [:format]])
           |> Enum.map(& &1.name) == ["format", "dead_paths"]
  end
end
