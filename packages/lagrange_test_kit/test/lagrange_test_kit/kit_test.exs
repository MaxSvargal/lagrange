defmodule LagrangeTestKit.KitTest do
  # protects: a DSL package's verification kit is found by its behaviour, its laws run per resource under their own subject keys, and the kits check names an uncovered extension and a law missing a part
  use ExUnit.Case, async: true
  use LagrangeTestKit.Laws, domains: [KitTest.Lawful]

  alias LagrangeTestKit.Kit

  @tag scenario: "testing/FR-1267/S1"
  test "every kit covering the resource's extension runs its law here, under its subject key" do
    tests = for {name, 1} <- __MODULE__.__info__(:functions), do: Atom.to_string(name)

    assert "test KitTest.LawKit titled holds for KitTest.Lawful.Entry (testing/FR-1267)" in tests

    assert "test KitTest.SecondLawKit keyed holds for KitTest.Lawful.Entry (testing/FR-1267)" in tests

    assert [KitTest.LawKit, KitTest.SecondLawKit] =
             KitTest.Lawful.Entry |> Kit.laws_for() |> Enum.map(&elem(&1, 0)) |> Enum.sort()

    [{kit, _extension, law} | _rest] = Kit.laws_for(KitTest.Lawful.Entry)

    assert Kit.subject(kit, law, KitTest.Lawful.Entry) ==
             "#{inspect(kit)}##{law.key}/KitTest.Lawful.Entry"

    assert_raise ExUnit.AssertionError,
                 ~r/KitTest.LawKit#titled\/KitTest.Label \(testing\/FR-1267\): no title/,
                 fn ->
                   Kit.run!(KitTest.LawKit, KitTest.LawExtension, KitTest.Label, :titled)
                 end
  end

  @tag scenario: "testing/FR-1267/S2"
  test "the kits check names a package's extension no kit covers" do
    modules = [KitTest.BareExtension, KitTest.LawExtension, KitTest.LawKit]

    assert [%{kind: :no_kit, package: :lagrange_test_kit, extension: KitTest.BareExtension}] =
             Kit.findings(modules)
  end

  @tag scenario: "testing/FR-1267/S3"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the kits check names a law without a mutant, and a requirement no spec declares", %{
    tmp_dir: dir
  } do
    assert [
             %{kind: :missing_part, kit: KitTest.MutantlessKit, law: :unproven, part: :mutant} =
               finding
           ] =
             Kit.findings([KitTest.MutantlessExtension, KitTest.MutantlessKit])

    assert finding.message =~ "KitTest.MutantlessKit: law :unproven has no mutant"

    File.mkdir_p!(Path.join(dir, "testing"))
    File.write!(Path.join(dir, "testing/spec.md"), "### Requirement: `testing/FR-1267` - kits\n")
    assert [] = Kit.findings([KitTest.LawExtension, KitTest.LawKit], specs: dir)

    File.write!(Path.join(dir, "testing/spec.md"), "### Requirement: `testing/FR-9` - other\n")

    assert [%{kind: :unknown_requirement, law: :titled, requirement: "testing/FR-1267"}] =
             Kit.findings([KitTest.LawExtension, KitTest.LawKit], specs: dir)
  end
end
