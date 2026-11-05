defmodule Gatehouse.OpenSpec.AshVerifyClaimsTest do
  # protects: each contract key mix gatehouse.openspec.ash_verify grades is compared, not dropped, and a key outside the vocabulary or a module the DSL lacks is exit 3 (verification/FR-1070)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.AshVerify

  @resource "Shop.Catalog.Item"

  defp actual(overrides \\ %{}) do
    Map.merge(
      %{
        "resource:#{@resource}/attribute:label" => %{
          "type" => "Ash.Type.String",
          "allow_nil" => true,
          "public" => true
        },
        "resource:#{@resource}/multitenancy" => %{"strategy" => "nil"}
      },
      overrides
    )
  end

  defp resource(fields),
    do: %{"version" => 1, "resources" => [Map.put(fields, "module", @resource)]}

  defp contract(attributes), do: resource(%{"attributes" => attributes})

  defp code(contract, actual), do: contract |> evaluate(actual) |> elem(1)
  defp result(contract, actual), do: contract |> evaluate(actual) |> elem(0)

  defp evaluate(contract, actual),
    do: AshVerify.evaluate("t", contract, actual, actual, capabilities: %{})

  defp labelled(overrides) do
    base = %{
      "type" => "Ash.Type.String",
      "allow_nil" => true,
      "public" => true,
      "default" => "nil",
      "constraints" => %{}
    }

    actual(%{"resource:#{@resource}/attribute:label" => Map.merge(base, overrides)})
  end

  describe "multitenancy" do
    test "strategy none matches a resource with none; another strategy is remaining work" do
      assert code(resource(%{"multitenancy" => %{"strategy" => "none"}}), actual()) == 0
      assert code(resource(%{"multitenancy" => %{"strategy" => "attribute"}}), actual()) == 1
    end

    test "the tenant attribute is graded, not just the strategy" do
      contract =
        resource(%{"multitenancy" => %{"strategy" => "attribute", "attribute" => "tenant_id"}})

      tenant =
        &actual(%{
          "resource:#{@resource}/multitenancy" => %{"strategy" => ":attribute", "attribute" => &1}
        })

      assert code(contract, tenant.(":tenant_id")) == 0
      assert code(contract, tenant.(":org_id")) == 1
    end
  end

  describe "actions and arguments" do
    defp with_argument(type, allow_nil \\ true) do
      actual(%{
        "resource:#{@resource}/action:open" => %{"type" => "create", "arguments" => ["seed"]},
        "resource:#{@resource}/action:open/argument:seed" => %{
          "type" => type,
          "allow_nil" => allow_nil
        }
      })
    end

    defp argument(fields),
      do:
        resource(%{
          "actions" => [%{"name" => "open", "arguments" => [Map.put(fields, "name", "seed")]}]
        })

    test "a declared action and argument that exist; an argument the action lacks" do
      assert code(argument(%{}), with_argument("Ash.Type.String")) == 0

      absent =
        resource(%{"actions" => [%{"name" => "open", "arguments" => [%{"name" => "absent"}]}]})

      assert code(absent, with_argument("Ash.Type.String")) == 1
    end

    test "a short type name resolves through Ash, compared by its last segment exactly" do
      assert code(argument(%{"type" => ":uuid"}), with_argument("Ash.Type.UUID")) == 0
      assert code(argument(%{"type" => ":string"}), with_argument("Ash.Type.String")) == 0
      assert code(argument(%{"type" => ":date"}), with_argument("Ash.Type.DateTime")) == 1
    end

    test "an argument's allow_nil? is graded" do
      assert code(argument(%{"allow_nil?" => false}), with_argument("Ash.Type.String", false)) ==
               0

      assert code(argument(%{"allow_nil?" => false}), with_argument("Ash.Type.String", true)) == 1
    end

    test "accept is graded as the whole set a write takes" do
      contract =
        resource(%{
          "actions" => [%{"name" => "hold", "type" => "update", "accept" => ["b", "a"]}]
        })

      holding =
        &actual(%{
          "resource:#{@resource}/action:hold" => %{
            "type" => "update",
            "arguments" => [],
            "accept" => &1
          }
        })

      assert code(contract, holding.(["a", "b"])) == 0
      assert code(contract, holding.(["a"])) == 1
      assert code(contract, holding.(["a", "b", "c"])) == 1
      assert code(contract, holding.(nil)) == 1
    end
  end

  describe "attribute fields" do
    test "public? is graded both ways" do
      assert code(contract([%{"name" => "label", "public?" => true}]), labelled(%{})) == 0

      assert code(
               contract([%{"name" => "label", "public?" => true}]),
               labelled(%{"public" => false})
             ) == 1

      assert code(contract([%{"name" => "label", "public?" => false}]), labelled(%{})) == 1
    end

    test "a default through its inspected form, an atom in the one spelling YAML has" do
      assert code(
               contract([%{"name" => "label", "default" => false}]),
               labelled(%{"default" => "false"})
             ) == 0

      assert code(
               contract([%{"name" => "label", "default" => false}]),
               labelled(%{"default" => "true"})
             ) == 1

      assert code(contract([%{"name" => "label", "default" => false}]), labelled(%{})) == 1

      assert code(
               contract([%{"name" => "label", "default" => ":pending"}]),
               labelled(%{"default" => ":pending"})
             ) == 0

      assert code(
               contract([%{"name" => "label", "default" => ":pending"}]),
               labelled(%{"default" => "\"pending\""})
             ) == 1
    end

    test "one_of holds while each value it names is accepted, in any order" do
      contract = contract([%{"name" => "label", "constraints" => %{"one_of" => [":b", ":a"]}}])
      one_of = &labelled(%{"constraints" => %{"one_of" => &1}})

      assert code(contract, one_of.("[:a, :b]")) == 0
      assert code(contract, one_of.("[:a, :b, :c]")) == 0
      assert code(contract, one_of.("[:a]")) == 1
      assert code(contract, labelled(%{})) == 1
    end

    test "a constraint the contract did not name is not forbidden; a regex by its source" do
      contract = contract([%{"name" => "label", "constraints" => %{"one_of" => [":a"]}}])

      assert code(
               contract,
               labelled(%{"constraints" => %{"one_of" => "[:a]", "max_length" => "20"}})
             ) == 0

      regex = contract([%{"name" => "label", "constraints" => %{"match" => "^[A-Z_]*$"}}])
      assert code(regex, labelled(%{"constraints" => %{"match" => "^[A-Z_]*$"}})) == 0
      assert code(regex, labelled(%{"constraints" => %{"match" => "^[a-z]+$"}})) == 1
    end
  end

  describe "identities" do
    test "graded on the set of keys; one declared removed must be gone" do
      contract =
        resource(%{"identities" => [%{"name" => "one_per_path", "keys" => ["set_id", "path"]}]})

      identity = &actual(%{"resource:#{@resource}/identity:one_per_path" => %{"keys" => &1}})

      assert code(contract, identity.(["path", "set_id"])) == 0
      assert code(contract, identity.(["set_id"])) == 1
      assert code(contract, actual()) == 1

      removed =
        resource(%{"identities" => [%{"name" => "one_per_path", "operation" => "removed"}]})

      assert code(removed, actual()) == 0
      assert code(removed, identity.(["path"])) == 1
    end
  end

  describe "array types" do
    @strings %{":array" => nil, ":string" => nil}
    @maps %{":array" => nil, ":map" => nil}

    defp styles(declared, type) do
      contract = contract([%{"name" => "styles", "type" => declared}])
      code(contract, actual(%{"resource:#{@resource}/attribute:styles" => %{"type" => type}}))
    end

    test "an array matches an array of the same element type only" do
      assert styles(@strings, "{:array, Ash.Type.String}") == 0
      assert styles(@maps, "{:array, Ash.Type.Map}") == 0
      assert styles(@strings, "Ash.Type.String") == 1
      assert styles(@strings, "{:array, Ash.Type.Map}") == 1
      assert styles(":string", "{:array, Ash.Type.String}") == 1
    end
  end

  describe "policies" do
    test "a minimum is met by that many policies, not by none or by no block" do
      policies = &actual(%{"resource:#{@resource}/policies" => %{"count" => &1}})

      assert code(resource(%{"policies" => %{"minimum" => 1}}), policies.(4)) == 0
      assert code(resource(%{"policies" => %{"minimum" => 1}}), policies.(0)) == 1
      assert code(resource(%{"policies" => %{"minimum" => 1}}), actual()) == 1
      assert code(resource(%{"policies" => nil}), policies.(0)) == 3
    end
  end

  describe "keys outside the graded vocabulary" do
    test "a populated one is exit 3, an empty one asserts nothing" do
      contract = Map.put(contract([%{"name" => "label"}]), "invariants", [%{"rule" => "x"}])
      assert code(contract, actual()) == 3
      assert result(contract, actual())["ungraded_keys"] == ["contract: invariants"]

      assert code(Map.put(contract([%{"name" => "label"}]), "invariants", []), actual()) == 0
    end

    test "it is named at every level, with the near graded key" do
      contract =
        resource(%{
          "attribtues" => [%{"name" => "label"}],
          "multitenancy" => %{"strategy" => "none", "atribute" => "tenant_id"},
          "attributes" => [%{"name" => "label", "description" => "the label"}],
          "identities" => [%{"name" => "one", "kyes" => ["path"]}],
          "actions" => [
            %{
              "name" => "open",
              "escape_hatch" => "none",
              "arguments" => [%{"name" => "seed", "alow_nil?" => true}]
            }
          ],
          "policies" => [%{"description" => "a member of the tenant"}]
        })

      assert result(contract, actual())["ungraded_keys"] == [
               "#{@resource} identity one: kyes (did you mean `keys`?)",
               "#{@resource} multitenancy: atribute (did you mean `attribute`?)",
               "#{@resource}.label: description",
               "#{@resource}.open(seed): alow_nil? (did you mean `allow_nil?`?)",
               "#{@resource}.open: escape_hatch",
               "#{@resource}: attribtues (did you mean `attributes`?)",
               "#{@resource}: policies"
             ]
    end

    test "the graded vocabulary and the inert keys pass through" do
      contract = %{
        "version" => 1,
        "status" => "approved",
        "level" => "product",
        "requires" => [],
        "resources" => [
          %{
            "module" => @resource,
            "domain" => "Shop.Catalog",
            "operation" => "modified",
            "multitenancy" => %{"strategy" => "none", "reason" => "documented"},
            "attributes" => [
              %{
                "name" => "label",
                "operation" => "added",
                "type" => ":string",
                "allow_nil?" => true
              }
            ]
          }
        ],
        "scenarios" => [
          %{
            "id" => "fixture-c/FR-1/S1",
            "statement" => "prose",
            "test" => "contract/x_test.exs",
            "app" => "shop"
          }
        ]
      }

      assert result(contract, actual())["ungraded_keys"] == []
    end
  end

  describe "a module the DSL does not hold" do
    test "is exit 3 unless declared added or removed" do
      typo = %{
        "version" => 1,
        "resources" => [
          %{"module" => "Shop.Catalog.Itme", "attributes" => [%{"name" => "label"}]}
        ]
      }

      assert code(typo, actual()) == 3
      assert result(typo, actual())["unknown_resources"] == ["Shop.Catalog.Itme"]

      added = put_in(typo, ["resources", Access.at(0), "operation"], "added")
      assert result(added, actual())["unknown_resources"] == []
      assert code(added, actual()) == 1

      removed = put_in(typo, ["resources", Access.at(0), "operation"], "removed")
      assert code(removed, actual()) == 0
    end
  end
end
