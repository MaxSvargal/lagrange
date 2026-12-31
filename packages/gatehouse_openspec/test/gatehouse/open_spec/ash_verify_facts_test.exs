defmodule Gatehouse.OpenSpec.AshVerifyFactsTest.Note do
  @moduledoc false
  use Ash.Resource, data_layer: :embedded

  attributes do
    attribute(:text, :string, public?: true)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyFactsTest.Line do
  @moduledoc false
  use Ash.Resource, data_layer: :embedded

  attributes do
    attribute(:sku, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:note, Gatehouse.OpenSpec.AshVerifyFactsTest.Note)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyFactsTest.Reason do
  @moduledoc false
  use Ash.Resource, data_layer: :embedded

  attributes do
    attribute(:code, :string, public?: true)
    attribute(:line, Gatehouse.OpenSpec.AshVerifyFactsTest.Line)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyFactsTest.Order do
  @moduledoc false
  use Ash.Resource,
    domain: Gatehouse.OpenSpec.AshVerifyFactsTest.Shop,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshStateMachine]

  state_machine do
    initial_states([:draft])
    default_initial_state(:draft)

    transitions do
      transition(:approve, from: :draft, to: :approved)
      transition(:close, from: [:draft, :approved], to: :closed)
      transition(:reopen, from: :closed, to: :draft)
      transition(:reopen, from: :closed, to: :approved)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:number, :string, allow_nil?: false)
    attribute(:total, :decimal, constraints: [min: 0, max: Decimal.new("100.50")])
    attribute(:lines, {:array, Gatehouse.OpenSpec.AshVerifyFactsTest.Line})
    attribute(:returned_lines, {:array, Gatehouse.OpenSpec.AshVerifyFactsTest.Line})
  end

  relationships do
    belongs_to(:parent, __MODULE__)
  end

  identities do
    identity(:one_number, [:number],
      nils_distinct?: false,
      where: expr(not is_nil(number)),
      pre_check_with: Gatehouse.OpenSpec.AshVerifyFactsTest.Shop
    )
  end

  actions do
    defaults([:read])

    create :place do
      primary?(true)
      upsert?(true)
      upsert_identity(:one_number)
      accept([:number])
    end

    update :approve do
      accept([])
      argument(:reason, Gatehouse.OpenSpec.AshVerifyFactsTest.Reason)
      argument(:copies, :integer, constraints: [min: 1, max: 5])
    end

    update :close do
      manual(fn changeset, _context -> {:ok, changeset.data} end)
    end

    update(:reopen)
  end

  policies do
    policy always() do
      description("anyone reads")
      authorize_if(always())
    end

    policy always() do
      authorize_if(always())
    end
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyFactsTest.Import do
  @moduledoc false
  use Ash.Resource, domain: Gatehouse.OpenSpec.AshVerifyFactsTest.Shop

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string)
  end

  changes do
    change(fn changeset, _context -> changeset end, on: [:create])
  end

  validations do
    validate(fn _changeset, _context -> :ok end, on: [:update])
  end

  calculations do
    calculate(:label, :string, fn records, _context -> Enum.map(records, & &1.name) end)
    calculate(:copy, :string, expr(name))
  end

  actions do
    read :read do
      modify_query(fn _query, data_layer_query -> {:ok, data_layer_query} end)
      prepare(fn query, _context -> query end)
    end

    create(:load)
    create(:copy)

    update :rename do
      manual(fn changeset, _context -> {:ok, changeset.data} end)
    end

    update :fix do
      skip_global_validations?(true)
      change(set_attribute(:name, "fixed"))
    end

    destroy(:drop)

    action :sweep do
      run(fn _input, _context -> :ok end)
    end
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyFactsTest.Shop do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Gatehouse.OpenSpec.AshVerifyFactsTest.Order)
    resource(Gatehouse.OpenSpec.AshVerifyFactsTest.Import)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyFactsTest do
  # protects: the facts hold relationships, state machines, policies and the embedded resources a type reaches (verification/FR-1218)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.{AshVerify, AshVerify.EscapeHatches, AshVerify.Facts}
  alias Gatehouse.OpenSpec.AshVerifyFactsTest.{Import, Line, Note, Order, Reason, Shop}

  @order "resource:Gatehouse.OpenSpec.AshVerifyFactsTest.Order"

  setup_all do
    %{facts: Facts.state([Shop])}
  end

  @tag scenario: "verification/FR-1218/S1"
  test "the state machine and each transition are facts", %{facts: facts} do
    assert facts[@order <> "/state_machine"] == %{
             "attribute" => "state",
             "initial_states" => ["draft"],
             "states" => ["approved", "closed", "draft"]
           }

    assert facts[@order <> "/transition:approve:draft"] == %{"to" => ["approved"]}
    assert facts[@order <> "/transition:close:approved+draft"] == %{"to" => ["closed"]}
    assert facts[@order <> "/transition:reopen:closed"] == %{"to" => ["approved", "draft"]}
    refute Map.has_key?(facts, "resource:#{inspect(Line)}/state_machine")
  end

  @tag scenario: "verification/FR-1218/S2"
  test "an embedded resource is read once, through an array, a nested type or an argument",
       %{facts: facts} do
    assert Facts.resources([Shop]) |> Enum.sort() ==
             Enum.sort([
               {Shop, Order},
               {Shop, Import},
               {Shop, Line},
               {Shop, Note},
               {Shop, Reason}
             ])

    assert %{"type" => "Ash.Type.String", "primary_key" => true} =
             facts["resource:#{inspect(Line)}/attribute:sku"]

    assert Map.has_key?(facts, "resource:#{inspect(Note)}/attribute:text")
    assert Map.has_key?(facts, "resource:#{inspect(Reason)}/attribute:code")
    assert facts["resource:#{inspect(Line)}"] == %{"data_layer" => "embedded"}
  end

  @tag scenario: "verification/FR-1218/S3"
  test "each policy is a fact beside the count", %{facts: facts} do
    assert facts[@order <> "/policy:1"] == %{"description" => "anyone reads"}
    assert facts[@order <> "/policy:2"] == %{"description" => nil}
    assert facts[@order <> "/policies"] == %{"count" => 2}
  end

  test "a baseline written before these facts makes none of them creep", %{facts: facts} do
    old =
      Map.reject(facts, fn {id, _} ->
        id =~ ~r"/(relationship:|transition:|policy:|state_machine)" or not (id =~ "/")
      end)

    contract = %{
      "resources" => [%{"module" => inspect(Line), "attributes" => [%{"name" => "sku"}]}]
    }

    {result, 0} = AshVerify.evaluate("t", contract, facts, old, capabilities: %{})

    assert result["scope_creep"] == []

    assert result["scope_creep_vocabulary"]
           |> Enum.map(& &1["kind"])
           |> Enum.uniq()
           |> Enum.sort() ==
             ["relationship", "state_machine", "transition"]
  end

  test "the wider properties of a resource, attribute, argument, identity, action and relationship",
       %{facts: facts} do
    assert facts[@order] == %{"data_layer" => "Ash.DataLayer.Ets"}
    assert %{"min" => "0", "max" => "100.5"} = facts[@order <> "/attribute:total"]

    assert %{"min" => nil, "max" => nil, "primary_key" => false} =
             facts[@order <> "/attribute:number"]

    assert %{"min" => "1", "max" => "5"} = facts[@order <> "/action:approve/argument:copies"]

    assert facts[@order <> "/identity:one_number"] == %{
             "keys" => ["number"],
             "nils_distinct" => false,
             "where" => "not is_nil(number)"
           }

    assert %{
             "primary" => true,
             "manual" => false,
             "upsert" => true,
             "upsert_identity" => "one_number"
           } = facts[@order <> "/action:place"]

    assert %{"primary" => false, "manual" => true, "upsert" => false, "upsert_identity" => nil} =
             facts[@order <> "/action:close"]

    assert facts[@order <> "/relationship:parent"] == %{
             "type" => "belongs_to",
             "destination" => inspect(Order),
             "source_attribute" => "parent_id",
             "destination_attribute" => "id"
           }
  end

  test "every hatch is listed, a resource-level step at each action it applies to" do
    import = "resource:#{inspect(Import)}"

    assert EscapeHatches.list([Import]) == [
             %{at: import <> "/action:copy", kind: "change"},
             %{at: import <> "/action:load", kind: "change"},
             %{at: import <> "/action:read", kind: "modify_query"},
             %{at: import <> "/action:read", kind: "preparation"},
             %{at: import <> "/action:rename", kind: "manual"},
             %{at: import <> "/action:rename", kind: "validation"},
             %{at: import <> "/action:sweep", kind: "run"},
             %{at: import <> "/calculation:label", kind: "calculation"}
           ]
  end
end
