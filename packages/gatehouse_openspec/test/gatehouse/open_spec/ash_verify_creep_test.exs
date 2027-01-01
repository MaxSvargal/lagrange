defmodule Gatehouse.OpenSpec.AshVerifyCreepTest.Order do
  @moduledoc false
  use Ash.Resource, domain: Gatehouse.OpenSpec.AshVerifyCreepTest.Shop

  attributes do
    uuid_primary_key(:id)
    attribute(:number, :string)
  end

  actions do
    defaults([:read])

    action :import do
      run(fn _input, _context -> :ok end)
    end

    create :place do
      manual(fn _changeset, _context -> {:error, "closed"} end)
    end
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyCreepTest.Line do
  @moduledoc false
  use Ash.Resource, domain: Gatehouse.OpenSpec.AshVerifyCreepTest.Shop

  attributes do
    uuid_primary_key(:id)
    attribute(:sku, :string)
  end

  actions do
    update :recount do
      change(fn changeset, _context -> changeset end)
    end
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyCreepTest.Shop do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Gatehouse.OpenSpec.AshVerifyCreepTest.Order)
    resource(Gatehouse.OpenSpec.AshVerifyCreepTest.Line)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyCreepTest do
  # protects: an undeclared change or removal of a fact, a changed path under a non-goal and an undeclared escape hatch are scope creep, and a prose-only entry is a note (verification/FR-1220)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.AshVerify
  alias Gatehouse.OpenSpec.AshVerify.{Creep, Output}
  alias Gatehouse.OpenSpec.AshVerifyCreepTest.Shop
  alias Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @item "resource:Shop.Item"
  @order "resource:Gatehouse.OpenSpec.AshVerifyCreepTest.Order"
  @line "resource:Gatehouse.OpenSpec.AshVerifyCreepTest.Line"

  @facts %{
    @item => %{"data_layer" => "AshPostgres.DataLayer"},
    (@item <> "/attribute:label") => %{"type" => "Ash.Type.String", "allow_nil" => true},
    (@item <> "/attribute:sku") => %{"type" => "Ash.Type.String", "allow_nil" => true},
    (@item <> "/action:place") => %{"type" => "create"},
    (@item <> "/action:place/argument:note") => %{"type" => "Ash.Type.String"},
    (@item <> "/policies") => %{"count" => 1},
    (@item <> "/policy:1") => %{"description" => "anyone"}
  }

  defp grade(resource, actual, baseline, opts \\ []) do
    contract = %{
      "resources" => [
        Map.merge(%{"module" => "Shop.Item", "attributes" => [%{"name" => "label"}]}, resource)
      ]
    }

    evaluate(contract, actual, baseline, opts)
  end

  defp evaluate(contract, actual, baseline, opts),
    do: AshVerify.evaluate("t", contract, actual, baseline, [capabilities: %{}] ++ opts)

  defp creep({result, _code}),
    do: for(item <- result["scope_creep"], do: {item["kind"], item["criterion"]})

  defp put(facts, id, key, value), do: Map.update!(facts, id, &Map.put(&1, key, value))

  describe "a changed fact" do
    @tag scenario: "verification/FR-1220/S1"
    test "that the contract does not name is creep that shows both values" do
      actual = put(@facts, @item <> "/attribute:sku", "allow_nil", false)

      assert {result, 2} = graded = grade(%{}, actual, @facts)
      assert creep(graded) == [{"modified", @item <> "/attribute:sku"}]
      assert [%{"reason" => reason}] = result["scope_creep"]
      assert reason =~ "allow_nil true -> false"

      assert Enum.any?(Output.lines(result, 2), fn {_level, line} -> line =~ reason end)
    end

    test "is judged on the keys the baseline holds too" do
      baseline = Map.delete(@facts, @item)
      actual = put(@facts, @item <> "/attribute:sku", "primary_key", false)
      assert {_result, 0} = grade(%{}, actual, baseline)
    end

    test "is no creep when the contract names it, nor for a policy's text" do
      actual =
        @facts
        |> put(@item <> "/attribute:label", "allow_nil", false)
        |> put(@item <> "/policy:1", "description", "nobody")

      assert {_result, 0} = grade(%{}, actual, @facts)
    end

    test "covers the data layer of a resource" do
      actual = put(@facts, @item, "data_layer", "Ash.DataLayer.Ets")
      assert creep(grade(%{}, actual, @facts)) == [{"modified", @item}]
      assert {_result, 0} = grade(%{"data_layer" => "ets"}, actual, @facts)
    end
  end

  describe "a removed fact" do
    @tag scenario: "verification/FR-1220/S2"
    test "that no removal declares is creep" do
      actual =
        Map.drop(@facts, [@item <> "/action:place", @item <> "/action:place/argument:note"])

      assert {_result, 2} = graded = grade(%{}, actual, @facts)

      assert creep(graded) == [
               {"removed", @item <> "/action:place"},
               {"removed", @item <> "/action:place/argument:note"}
             ]
    end

    test "is declared by `removed:`, an entry's or the resource's `operation: removed`" do
      actual =
        Map.drop(@facts, [@item <> "/action:place", @item <> "/action:place/argument:note"])

      for declared <- [
            %{"removed" => ["action:place"]},
            %{"actions" => [%{"name" => "place", "operation" => "removed"}]}
          ],
          do: assert({_result, 0} = grade(declared, actual, @facts))

      assert {_result, 0} =
               grade(
                 %{"operation" => "removed", "attributes" => [%{"name" => "label"}]},
                 %{},
                 @facts
               )
    end

    test "is no creep when a listed module answers it as implicit" do
      gone = Map.delete(@facts, @item <> "/attribute:sku")
      assert {_result, 0} = grade(%{}, gone, @facts, implicit: [@item <> "/attribute:sku"])

      other = Map.put(@facts, "resource:Shop.Item.Version/attribute:changes", %{})
      assert {_result, 2} = grade(%{}, @facts, other)
      assert {_result, 0} = grade(%{}, @facts, other, implicit: ["resource:Shop.Item.Version"])
    end
  end

  test "another change's contract owns the change or the removal it declares" do
    contract = fn entry ->
      %{"resources" => [%{"module" => "Shop.Item", "attributes" => [entry]}]}
    end

    changed = put(@facts, @item <> "/attribute:sku", "allow_nil", false)
    gone = Map.delete(@facts, @item <> "/attribute:sku")
    named = Creep.foreign_claims([{"other", contract.(%{"name" => "sku"})}])

    removing =
      Creep.foreign_claims([{"other", contract.(%{"name" => "sku", "operation" => "removed"})}])

    removed =
      Creep.foreign_claims([
        {"other", %{"resources" => [%{"module" => "Shop.Item", "operation" => "removed"}]}}
      ])

    for {actual, foreign, code} <- [
          {changed, named, 0},
          {changed, removing, 2},
          {gone, removing, 0},
          {gone, removed, 0},
          {gone, named, 2}
        ] do
      assert {result, ^code} = grade(%{}, actual, @facts, foreign_claims: foreign)

      if code == 0,
        do: assert([%{"claimed_by" => ["other"]}] = result["scope_creep_foreign"])
    end

    assert {_result, 2} =
             grade(%{}, @facts, Map.delete(@facts, @item <> "/attribute:sku"),
               foreign_claims: removing
             )
  end

  describe "a non-goal" do
    defp paths(glob, path) do
      contract = %{
        "non_goals" => [%{"what" => "billing", "paths" => [glob]}],
        "resources" => [%{"module" => "Shop.Item", "attributes" => [%{"name" => "label"}]}]
      }

      evaluate(contract, @facts, nil, changed_paths: {:ok, ["mix.exs", path]})
    end

    @tag scenario: "verification/FR-1220/S3"
    test "whose glob matches a changed path is creep naming both" do
      assert {result, 2} = paths("lib/**/billing/*.ex", "lib/shop/billing/invoice.ex")

      assert [%{"kind" => "non_goal", "criterion" => "lib/shop/billing/invoice.ex"} = item] =
               result["scope_creep"]

      assert item["reason"] =~ "lib/**/billing/*.ex"
    end

    test "`*` stays within a segment and `**` crosses any number" do
      assert {_result, 0} = paths("lib/*/billing/*.ex", "lib/shop/billing/sub/x.ex")
      assert {_result, 2} = paths("lib/*/billing/*.ex", "lib/shop/billing/x.ex")
      assert {_result, 2} = paths("lib/**/billing/*.ex", "lib/billing/x.ex")
      assert {_result, 2} = paths("lib/**/billing/*.ex", "lib/a/b/billing/x.ex")
    end

    test "is graded from the diff since the base, and is exit 3 when none can be read",
         %{tmp_dir: tmp} do
      TreeFixture.config(tmp, ash_verify: [domains: [Shop]])

      TreeFixture.change(tmp, "add-line", %{
        "contract.yaml" => """
        non_goals:
          - paths: "lib/billing/**"
        resources:
          - module: Gatehouse.OpenSpec.AshVerifyCreepTest.Line
            attributes: [{name: sku}]
        escape_hatches:
          - at: "#{@line}/action:recount"
        """
      })

      settings = AshVerify.settings(tmp)

      assert {%{"ungradeable" => [%{"criterion" => "non_goals"}]}, 3} =
               AshVerify.grade("add-line", settings, base: "no-such-ref")

      TreeFixture.git_init(tmp)
      TreeFixture.commit(tmp, "base")
      assert {%{"scope_creep" => []}, 0} = AshVerify.grade("add-line", settings, base: "main")

      TreeFixture.git(tmp, ~w(checkout -q -b work))
      TreeFixture.put(tmp, "lib/billing/invoice.ex", "# new\n")

      for opts <- [[base: "main"], []] do
        graded =
          Gatehouse.Config.with_scoped(:base_env, :unset, fn ->
            AshVerify.grade("add-line", settings, opts)
          end)

        assert {_result, 2} = graded
        assert creep(graded) == [{"non_goal", "lib/billing/invoice.ex"}]
      end
    end
  end

  describe "an escape hatch" do
    setup do
      %{
        facts: AshVerify.state(domains: [Shop]),
        hatches: [
          escape_hatches: [
            %{at: @line <> "/action:recount", kind: "change"},
            %{at: @order <> "/action:import", kind: "manual"},
            %{at: @order <> "/action:import", kind: "preparation"}
          ]
        ]
      }
    end

    defp order(hatches \\ []) do
      %{
        "escape_hatches" => hatches,
        "resources" => [
          %{
            "module" => "Gatehouse.OpenSpec.AshVerifyCreepTest.Order",
            "attributes" => [%{"name" => "number"}]
          }
        ]
      }
    end

    @tag scenario: "verification/FR-1220/S4"
    test "on a resource the contract names must be declared", %{facts: facts, hatches: hatches} do
      assert {result, 2} = graded = evaluate(order(), facts, facts, hatches)
      assert creep(graded) == [{"escape_hatch", @order <> "/action:import"}]
      assert [%{"reason" => reason}] = result["scope_creep"]
      assert reason =~ "(manual, preparation)"

      declared = order([%{"at" => @order <> "/action:import"}])
      assert {%{"notes" => []}, 0} = evaluate(declared, facts, facts, hatches)
      assert {_result, 2} = evaluate(order(), facts, nil, hatches)
    end

    test "on a resource with a fact in the delta must be declared", %{
      facts: facts,
      hatches: hatches
    } do
      baseline = Map.delete(facts, @line <> "/attribute:sku")
      declared = order([%{"at" => @order <> "/action:import"}])

      assert creep(evaluate(declared, facts, baseline, hatches)) == [
               {"added", @line <> "/attribute:sku"},
               {"escape_hatch", @line <> "/action:recount"}
             ]
    end

    test "is read from the DSL", %{tmp_dir: tmp} do
      TreeFixture.config(tmp, ash_verify: [domains: [Shop]])

      TreeFixture.change(tmp, "add-order", %{"contract.yaml" => JSON.encode!(order())})

      assert {_result, 2} = graded = AshVerify.grade("add-order", AshVerify.settings(tmp))

      assert creep(graded) == [
               {"escape_hatch", @order <> "/action:import"},
               {"escape_hatch", @order <> "/action:place"}
             ]
    end
  end

  test "an entry nothing grades is a note and leaves the exit code" do
    contract = %{
      "non_goals" => ["the price list", %{"what" => "billing"}],
      "escape_hatches" => [
        %{"what" => "imports by hand"},
        %{"at" => @item <> "/action:gone"}
      ],
      "resources" => [%{"module" => "Shop.Item", "attributes" => [%{"name" => "label"}]}]
    }

    assert {%{"notes" => notes} = result, 0} = evaluate(contract, @facts, @facts, [])
    assert [prose, billing, by_hand, gone] = notes
    assert prose =~ "the price list"
    assert billing =~ "billing"
    assert by_hand =~ "imports by hand"
    assert gone =~ @item <> "/action:gone"
    assert {:info, "  - " <> gone} in Output.lines(result, 0)
  end
end
