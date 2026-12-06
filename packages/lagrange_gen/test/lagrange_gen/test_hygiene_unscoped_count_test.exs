defmodule LagrangeGen.TestHygieneUnscopedCountTest do
  use ExUnit.Case, async: true

  @tag scenario: "testing/FR-913/S1"
  test "a count over a bare resource is a hit naming the kit's scoped count" do
    source =
      Enum.join(
        [
          "assert Repo.aggre" <> "gate(Run, :count) == 1",
          "assert Ash.cou" <> "nt!(Run) == 1",
          ~s|MyApp.Repo.query!("SELECT cou| <> ~s|nt(*) FROM runs")|
        ],
        "\n"
      )

    assert [
             %{line: 1, rule: :unscoped_count, instead: instead},
             %{line: 2, rule: :unscoped_count},
             %{line: 3, rule: :unscoped_count}
           ] = LagrangeGen.TestHygiene.findings(source, [:unscoped_count])

    assert instead =~ "own_count/3"
  end

  @tag scenario: "testing/FR-913/S2"
  test "a count scoped by tenant, scope, actor or written_here is not a hit" do
    source = """
    test "counts" do
      assert Ash.count!(Run, tenant: org) == 1
      assert Repo.aggregate(Run, :count, scope: scope) == 1
      assert Ash.count!(
               Run,
               filter: expr(state == ^state(open) and fragment(written_here()))
             ) == 1
      Repo.query!("SELECT count(*) FROM runs WHERE org_id = $1", [org])
    end
    """

    assert [] == LagrangeGen.TestHygiene.findings(source, [:unscoped_count])
  end
end
