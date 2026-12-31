defmodule Gatehouse.OpenSpec.AshVerifyVocabularyTest.Order do
  @moduledoc false
  use Ash.Resource,
    domain: Gatehouse.OpenSpec.AshVerifyVocabularyTest.Shop,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshStateMachine]

  state_machine do
    initial_states([:draft])
    default_initial_state(:draft)

    transitions do
      transition(:close, from: [:draft, :approved], to: :closed)
      transition(:reopen, from: :closed, to: :approved)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:number, :string, allow_nil?: false)
    attribute(:legacy_code, :string)
    attribute(:total, :decimal, constraints: [min: 0, max: Decimal.new("100.50")])
  end

  relationships do
    belongs_to(:parent, __MODULE__)
  end

  identities do
    identity(:one_number, [:number],
      nils_distinct?: false,
      where: expr(not is_nil(number)),
      pre_check_with: Gatehouse.OpenSpec.AshVerifyVocabularyTest.Shop
    )
  end

  actions do
    defaults([:read])

    create :place do
      primary?(true)
      upsert?(true)
      upsert_identity(:one_number)
    end

    update :close do
      argument(:copies, :integer, constraints: [min: 1])
      manual(fn changeset, _context -> {:ok, changeset.data} end)
    end

    update(:reopen)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyVocabularyTest.Shop do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Gatehouse.OpenSpec.AshVerifyVocabularyTest.Order)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyVocabularyTest do
  # protects: a contract in a product's wider vocabulary is graded key by key, and no key is accepted without a claim (verification/FR-1217)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.AshVerify
  alias Gatehouse.OpenSpec.AshVerifyVocabularyTest.Shop

  @order "resource:Gatehouse.OpenSpec.AshVerifyVocabularyTest.Order"

  @wide """
  version: 1
  non_goals:
    - "the price list stays as it is"
    - what: "billing"
      paths: ["lib/billing/**"]
      note: "a later change"
  escape_hatches:
    - what: "closes by hand"
      why: "the data layer has no such call"
      at: "resource:Gatehouse.OpenSpec.AshVerifyVocabularyTest.Order/action:close"
  resources:
    - module: Gatehouse.OpenSpec.AshVerifyVocabularyTest.Order
      why: "orders close"
      data_layer: ets
      removed: ["attribute:old_code", "action:close/argument:force", "transition:close:draft"]
      attributes:
        - {name: id, primary_key?: true}
        - {name: number, primary_key?: false, reason: "typed by a person"}
        - {name: total, type: ":decimal", constraints: {min: 0.0, max: 100.5}}
      identities:
        - {name: one_number, keys: [number], nils_distinct?: false, where: "expr(not is_nil( number ))"}
      relationships:
        - name: parent
          type: belongs_to
          destination: Gatehouse.OpenSpec.AshVerifyVocabularyTest.Order
          source_attribute: parent_id
          destination_attribute: ":id"
          note: "the order it splits"
      state_machine:
        attribute: state
        initial_states: draft
        states: [draft, closed, approved]
        transitions:
          - {action: close, from: [draft, approved], to: closed, note: "final"}
          - {action: ":reopen", from: ":closed", to: [approved]}
      actions:
        - {name: place, primary?: true, upsert?: true, upsert_identity: one_number, manual?: false}
        - name: close
          note: "by hand"
          manual?: true
          upsert?: false
          arguments:
            - {name: copies, type: ":integer", constraints: {min: 1}, what: "slips"}
  scenarios:
    - {id: fixture-shop/FR-1/S1, test: contract/order_test.exs, note: "one path"}
  """

  setup_all do
    %{facts: AshVerify.state(domains: [Shop])}
  end

  defp grade(contract, facts) do
    contract = if is_binary(contract), do: YamlElixir.read_from_string!(contract), else: contract

    AshVerify.evaluate("t", contract, facts, facts,
      capabilities: %{},
      changed_paths: {:ok, []},
      scenario_verdicts: %{"fixture-shop/FR-1/S1" => :passed}
    )
  end

  defp resource(keys),
    do: %{
      "resources" => [
        Map.put(keys, "module", "Gatehouse.OpenSpec.AshVerifyVocabularyTest.Order")
      ]
    }

  defp work({result, 1}), do: Map.new(result["remaining_work"], &{&1["criterion"], &1["reason"]})

  @tag scenario: "verification/FR-1217/S1"
  test "a contract in the wider vocabulary grades 0 with no ungraded key", %{facts: facts} do
    {result, code} = grade(@wide, facts)

    assert result["ungraded_keys"] == []
    assert result["remaining_work"] == []
    assert code == 0

    for id <- ~w(/state_machine /transition:close:approved+draft /transition:reopen:closed
                 /relationship:parent /attribute:old_code),
        do: assert((@order <> id) in result["satisfied"])

    assert @order in result["satisfied"]
  end

  @tag scenario: "verification/FR-1217/S2"
  test "a declared removal the DSL still holds is remaining work", %{facts: facts} do
    contract =
      resource(%{"removed" => ["attribute:legacy_code", "transition:close:draft+approved"]})

    assert work(grade(contract, facts)) == %{
             (@order <> "/attribute:legacy_code") => "should be absent, but is still declared",
             (@order <> "/transition:close:approved+draft") =>
               "should be absent, but is still declared"
           }
  end

  @tag scenario: "verification/FR-1217/S3"
  test "a declared transition the DSL lacks is remaining work", %{facts: facts} do
    contract =
      resource(%{
        "state_machine" => %{
          "transitions" => [%{"action" => "approve", "from" => "draft", "to" => "approved"}]
        }
      })

    assert work(grade(contract, facts)) == %{
             (@order <> "/transition:approve:draft") => "not declared in the DSL"
           }
  end

  test "each new key that does not match the DSL is remaining work", %{facts: facts} do
    for {id, keys} <- [
          {"", %{"data_layer" => "postgres"}},
          {"", %{"data_layer" => "simple"}},
          {"/state_machine", %{"state_machine" => %{"attribute" => "status"}}},
          {"/state_machine", %{"state_machine" => %{"states" => ["draft", "closed"]}}},
          {"/state_machine", %{"state_machine" => %{"initial_states" => ["closed"]}}},
          {"/transition:reopen:closed",
           %{
             "state_machine" => %{
               "transitions" => [%{"action" => "reopen", "from" => "closed", "to" => "draft"}]
             }
           }},
          {"/relationship:parent", named("relationships", "parent", "type", "has_one")},
          {"/relationship:parent",
           named("relationships", "parent", "destination", "Other.Order")},
          {"/relationship:parent", named("relationships", "parent", "source_attribute", "id")},
          {"/relationship:parent",
           named("relationships", "parent", "destination_attribute", "number")},
          {"/attribute:id", named("attributes", "id", "primary_key?", false)},
          {"/attribute:total", named("attributes", "total", "constraints", %{"min" => 1})},
          {"/attribute:total", named("attributes", "total", "constraints", %{"max" => 100})},
          {"/attribute:total", named("attributes", "total", "constraints", %{"min" => nil})},
          {"/identity:one_number", named("identities", "one_number", "nils_distinct?", true)},
          {"/identity:one_number", named("identities", "one_number", "where", "is_nil(number)")},
          {"/action:place", named("actions", "place", "primary?", false)},
          {"/action:place", named("actions", "place", "upsert?", false)},
          {"/action:place", named("actions", "place", "upsert_identity", "other")},
          {"/action:close", named("actions", "close", "manual?", false)},
          {"/action:close/argument:copies",
           named("actions", "close", "arguments", [
             %{"name" => "copies", "constraints" => %{"min" => 2}}
           ])}
        ] do
      assert {keys, [@order <> id]} == {keys, Map.keys(work(grade(resource(keys), facts)))}
    end
  end

  test "a shape nothing grades is ungraded, not satisfied", %{facts: facts} do
    for {keys, label} <- [
          {%{"removed" => ["legacy_code"]}, "removed"},
          {%{"removed" => ["calculation:total"]}, "removed"},
          {%{"removed" => [%{"attribute" => "legacy_code"}]}, "removed"},
          {%{"state_machine" => "draft to closed"}, "state_machine"},
          {%{"state_machine" => %{"transitions" => [%{"to" => "closed"}]}}, "transitions"},
          {%{"state_machine" => %{"transitions" => ["close"]}}, "transitions"},
          {%{"relationships" => [%{"type" => "belongs_to"}]}, "relationships"},
          {%{"relationships" => ["parent"]}, "relationships"}
        ] do
      keys = Map.put(keys, "attributes", [%{"name" => "number"}])
      {result, code} = grade(resource(keys), facts)
      assert {keys, 3} == {keys, code}
      assert [ungraded] = result["ungraded_keys"]
      assert ungraded =~ label
    end

    for {key, value} <- [{"non_goals", [1]}, {"escape_hatches", ["closes by hand"]}] do
      contract = Map.put(resource(%{"attributes" => [%{"name" => "number"}]}), key, value)
      assert {%{"ungraded_keys" => ["contract: " <> ^key <> _]}, 3} = grade(contract, facts)
    end
  end

  defp named(list, name, key, value), do: %{list => [%{"name" => name, key => value}]}
end
