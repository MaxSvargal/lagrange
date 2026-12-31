defmodule Gatehouse.OpenSpec.AshVerifyImplicitTest.Tenancy.AddTenant do
  @moduledoc false
  use Spark.Dsl.Transformer

  @impl true
  def before?(_transformer), do: true

  @impl true
  def transform(dsl), do: Ash.Resource.Builder.add_new_attribute(dsl, :tenant_id, :uuid)
end

defmodule Gatehouse.OpenSpec.AshVerifyImplicitTest.Tenancy do
  @moduledoc false
  use Spark.Dsl.Extension,
    transformers: [Gatehouse.OpenSpec.AshVerifyImplicitTest.Tenancy.AddTenant]
end

defmodule Gatehouse.OpenSpec.AshVerifyImplicitTest.Item do
  @moduledoc false
  use Ash.Resource,
    domain: Gatehouse.OpenSpec.AshVerifyImplicitTest.Shop,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshStateMachine, Gatehouse.OpenSpec.AshVerifyImplicitTest.Tenancy]

  state_machine do
    initial_states([:draft])
    default_initial_state(:draft)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:label, :string)
    timestamps()
  end

  relationships do
    belongs_to(:parent, __MODULE__)
    has_many(:children, __MODULE__, destination_attribute: :parent_id)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyImplicitTest.Item.Version do
  @moduledoc false
  use Ash.Resource,
    domain: Gatehouse.OpenSpec.AshVerifyImplicitTest.Shop,
    extensions: [Gatehouse.OpenSpec.AshVerifyImplicitTest.Tenancy]

  attributes do
    uuid_primary_key(:id)
    attribute(:changes, :map)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyImplicitTest.Shop do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Gatehouse.OpenSpec.AshVerifyImplicitTest.Item)
    resource(Gatehouse.OpenSpec.AshVerifyImplicitTest.Item.Version)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyImplicitTest.Tenant do
  @moduledoc false
  @behaviour Gatehouse.OpenSpec.AshVerify.Implicit

  @impl true
  def implicit(resource, facts) do
    if Map.has_key?(facts, "resource:#{inspect(resource)}/attribute:tenant_id"),
      do: ["attribute:tenant_id"],
      else: []
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyImplicitTest.Versions do
  @moduledoc false
  @behaviour Gatehouse.OpenSpec.AshVerify.Implicit

  @impl true
  def implicit(resource, _facts), do: ["resource:#{inspect(resource)}.Version"]
end

defmodule Gatehouse.OpenSpec.AshVerifyImplicitTest do
  # protects: a fact a product's extension adds is no creep once a listed module answers it, and a contract that names it is still graded (verification/FR-1219)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.AshVerify
  alias Gatehouse.OpenSpec.AshVerify.{Facts, Implicit}
  alias Gatehouse.OpenSpec.AshVerifyImplicitTest.{Item, Shop, Tenant, Versions}
  alias Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @item "resource:Gatehouse.OpenSpec.AshVerifyImplicitTest.Item"

  setup_all do
    %{facts: AshVerify.state(domains: [Shop])}
  end

  defp grade(tmp, attributes, baseline, settings) do
    TreeFixture.config(tmp, ash_verify: [domains: [Shop]] ++ settings)

    TreeFixture.change(tmp, "add-item", %{
      "contract.yaml" => """
      version: 1
      resources:
        - module: #{inspect(Item)}
          attributes: #{attributes}
      """,
      ".baseline.json" => JSON.encode!(baseline)
    })

    AshVerify.grade("add-item", AshVerify.settings(tmp))
  end

  defp creep(result), do: Enum.map(result["scope_creep"], & &1["criterion"])

  @tag scenario: "verification/FR-1219/S1"
  test "an attribute an extension adds is creep until a listed module answers it",
       %{tmp_dir: tmp, facts: facts} do
    baseline = Map.reject(facts, fn {id, _} -> String.ends_with?(id, "/attribute:tenant_id") end)

    assert {result, 2} = grade(tmp, "[{name: label}]", baseline, [])
    assert (@item <> "/attribute:tenant_id") in creep(result)
    assert result["implicit"] == []

    assert {result, 0} = grade(tmp, "[{name: label}]", baseline, implicit: [Tenant])
    assert creep(result) == []

    assert result["implicit"] ==
             [@item <> ".Version/attribute:tenant_id", @item <> "/attribute:tenant_id"]
  end

  @tag scenario: "verification/FR-1219/S2"
  test "an implicit fact the contract declares is graded", %{tmp_dir: tmp, facts: facts} do
    assert {%{"remaining_work" => [work]}, 1} =
             grade(tmp, ~s([{name: tenant_id, type: ":string"}]), facts, implicit: [Tenant])

    assert work["criterion"] == @item <> "/attribute:tenant_id"
  end

  @tag scenario: "verification/FR-1219/S3"
  test "a resource answered whole is not creep", %{tmp_dir: tmp, facts: facts} do
    baseline = Map.reject(facts, fn {id, _} -> String.starts_with?(id, @item <> ".Version") end)

    assert {result, 2} = grade(tmp, "[{name: label}]", baseline, [])
    assert (@item <> ".Version/attribute:changes") in creep(result)

    assert {result, 0} = grade(tmp, "[{name: label}]", baseline, implicit: [Versions])
    assert creep(result) == []
  end

  test "Implicit.Ash answers what Ash adds and nothing a person wrote", %{facts: facts} do
    assert Enum.sort(Implicit.ids([Implicit.Ash], Facts.resources([Shop]), facts)) ==
             Enum.sort(
               for(
                 name <- ~w(id inserted_at parent_id state updated_at),
                 do: "#{@item}/attribute:#{name}"
               ) ++ [@item <> ".Version/attribute:id"]
             )
  end
end
