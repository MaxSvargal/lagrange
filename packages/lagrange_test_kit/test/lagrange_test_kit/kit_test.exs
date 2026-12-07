defmodule LagrangeTestKit.KitTest.LedgerLaws do
  @moduledoc false
  use LagrangeTestKit.Laws, domains: [KitTest.Ledger]
end

defmodule LagrangeTestKit.KitTest do
  @moduledoc """
  `testing/FR-1267`: kits are found by the `LagrangeTestKit.Kit` behaviour,
  `use LagrangeTestKit.Laws` runs every kit's laws under their subject keys,
  and the kits check names an uncovered extension and a missing part.
  """
  # protects: testing/FR-1267
  use ExUnit.Case, async: true

  alias LagrangeTestKit.{Kit, Laws}
  alias LagrangeTestKit.KitTest.LedgerLaws

  @known MapSet.new(["testing/FR-1267"])

  @tag scenario: "testing/FR-1267/S1"
  @tag subject: "testing/FR-1267/S1/a-kit-is-found-by-its-behaviour"
  test "every kit covering the resource's extension runs its laws under their subject keys" do
    assert KitTest.ActionsKit in Kit.all()
    assert KitTest.SecondKit in Kit.all()

    tests = LedgerLaws.__ex_unit__().tests
    subjects = tests |> Enum.map(& &1.tags.subject) |> Enum.sort()

    assert subjects == ["KitTest.Entry/actions_read_back", "KitTest.Entry/strict_holds"]
    assert Enum.uniq(Enum.map(tests, & &1.tags.derived)) == ["KitTest.Entry"]

    for test <- tests, do: apply(LedgerLaws, test.name, [%{}])

    assert_received {:law_ran, KitTest.ActionsKit, :actions_read_back, KitTest.Entry}
    assert_received {:law_ran, KitTest.SecondKit, :strict_holds, KitTest.Entry}
  end

  @tag subject: "testing/FR-1267/one-call-runs-the-kits-that-answer-it"
  test "one call asks each kit that answers it, and names every failing one" do
    assert :ok = Laws.assert_laws([KitTest.Ledger], product: :shop)
    assert_received {:asserted, KitTest.SecondKit, [KitTest.Ledger], [product: :shop]}

    Process.put({KitTest.SecondKit, :fails}, "strict? is off")

    error =
      assert_raise ExUnit.AssertionError, fn -> Laws.assert_laws(KitTest.Ledger) end

    assert error.message =~ "KitTest.SecondKit: strict? is off"

    assert_raise ArgumentError, ~r/no kit/, fn ->
      Laws.assert_laws(KitTest.Ledger, [], [KitTest.ActionsKit])
    end
  end

  @tag scenario: "testing/FR-1267/S2"
  @tag subject: "testing/FR-1267/S2/an-extension-without-a-kit"
  test "the kits check reports a package's extension that no kit covers" do
    app = :"kit_fixture_#{System.unique_integer([:positive])}"

    :ok =
      :application.load(
        {:application, app,
         [
           description: ~c"fixture",
           vsn: ~c"0.0.0",
           modules: [KitTest.Lawful, KitTest.Unkitted],
           registered: [],
           applications: [:kernel, :stdlib]
         ]}
      )

    on_exit(fn -> :application.unload(app) end)

    findings = Kit.check(apps: [app], kits: [KitTest.ActionsKit], requirements: @known)

    assert findings == [%{part: :kit, package: app, extension: KitTest.Unkitted}]
    assert Kit.describe(hd(findings)) == "#{app}: extension KitTest.Unkitted has no kit"
  end

  @tag scenario: "testing/FR-1267/S3"
  @tag subject: "testing/FR-1267/S3/a-law-without-a-mutant"
  test "the kits check reports a law with no mutant, naming the kit, the law and the part" do
    Process.put({KitTest.SecondKit, :mutant}, nil)

    assert [finding] =
             Kit.check(
               apps: [],
               kits: [KitTest.ActionsKit, KitTest.SecondKit],
               requirements: @known
             )

    assert %{kit: KitTest.SecondKit, law: :strict_holds, part: :mutant} = finding

    assert Kit.describe(finding) ==
             "KitTest.SecondKit: law :strict_holds of KitTest.Lawful lacks mutant"
  end

  @tag scenario: "testing/FR-1267/S3"
  @tag subject: "testing/FR-1267/S3/a-law-grading-an-undeclared-requirement"
  test "the kits check reports a law whose requirement openspec does not declare" do
    assert [%{kit: KitTest.ActionsKit, law: :actions_read_back, part: :requirement}, _second] =
             Kit.check(
               apps: [],
               kits: [KitTest.ActionsKit, KitTest.SecondKit],
               requirements: MapSet.new()
             )

    ids = Kit.requirements()
    assert ids == :any or MapSet.member?(ids, "testing/FR-1267")
  end
end
