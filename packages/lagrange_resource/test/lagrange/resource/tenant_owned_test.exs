defmodule Lagrange.Resource.TenantOwnedTest do
  @moduledoc """
  `platform/FR-054`: a resource adopts its tenant plumbing by naming
  `Lagrange.Resource.TenantOwned`, keeps every element it writes itself, and is
  still graded by the tenant isolation verifier.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.Compile
  alias Lagrange.Resource.TenantOwned.Transformers.AddTenancy

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Adopted do
    @moduledoc false
    use Ash.Resource,
      domain: Lagrange.Resource.TenantOwnedTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [
        Lagrange.Resource,
        Lagrange.Resource.TenantOwned,
        Lagrange.Resource.OperatorAccess
      ]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
    end

    actions do
      defaults([:read, :destroy, create: [:tenant_id], update: []])
    end

    policies do
      policy action_type(:create) do
        authorize_if(always())
      end
    end
  end

  defmodule HandWritten do
    @moduledoc false
    use Ash.Resource,
      domain: Lagrange.Resource.TenantOwnedTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)

      attribute :tenant_id, :uuid do
        allow_nil?(false)
        public?(true)
      end
    end

    actions do
      defaults([:read, :destroy, create: [:tenant_id], update: []])
    end

    policies do
      policy action_type(:create) do
        authorize_if(always())
      end

      policy action_type(:read) do
        authorize_if(expr(tenant_id == ^context(:tenant_id)))
      end

      policy action_type(:update) do
        authorize_if(expr(tenant_id == ^context(:tenant_id)))
      end

      policy action_type(:destroy) do
        authorize_if(expr(tenant_id == ^context(:tenant_id)))
      end
    end

    tenant_isolation do
      isolated?(true)
    end

    tenant_content do
      key(:tenant_id)
    end

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
    end
  end

  defmodule DropsTheTenantPolicies do
    @moduledoc false
    defmodule Transformer do
      @moduledoc false
      use Spark.Dsl.Transformer

      def after?(AddTenancy), do: true
      def after?(_), do: false

      def transform(dsl) do
        {:ok,
         Spark.Dsl.Transformer.remove_entity(dsl, [:policies], fn policy ->
           Enum.any?(policy.policies, &(&1.check_module == Ash.Policy.Check.Expression))
         end)}
      end
    end

    use Spark.Dsl.Extension, transformers: [Transformer]
  end

  defmodule TransformsTwice do
    @moduledoc false
    defmodule Transformer do
      @moduledoc false
      use Spark.Dsl.Transformer

      def after?(AddTenancy), do: true
      def after?(_), do: false

      def transform(dsl), do: AddTenancy.transform(dsl)
    end

    use Spark.Dsl.Extension, transformers: [Transformer]
  end

  defp shape(resource) do
    for policy <- Ash.Policy.Info.policies(resource) do
      {policy.bypass?, policy.condition, Enum.map(policy.policies, &{&1.type, &1.check})}
    end
  end

  defp tenant_attribute(resource),
    do: resource |> Ash.Resource.Info.attribute(:tenant_id) |> Map.delete(:__spark_metadata__)

  defp types(%{condition: [{Ash.Policy.Check.ActionType, opts}]}), do: opts[:type]

  defp compile(body, extensions \\ "Lagrange.Resource, Lagrange.Resource.TenantOwned") do
    module = Compile.unique(__MODULE__)

    source = """
    defmodule #{inspect(module)} do
      use Ash.Resource,
        domain: nil,
        validate_domain_inclusion?: false,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [#{extensions}]

      postgres do
        table("tenant_owned_fixtures")
        repo(Lagrange.Resource.TestRepo)
      end

      attributes do
        uuid_v7_primary_key(:id)
      end

      actions do
        defaults([:read, :destroy, create: [], update: []])
      end

      #{body}
    end
    """

    Compile.compile(source, module)
  end

  @tag scenario: "platform/FR-054/S1"
  test "naming the extension gives the resource its tenant plumbing, as if hand-written" do
    assert shape(Adopted) == shape(HandWritten)

    assert tenant_attribute(Adopted) == tenant_attribute(HandWritten)

    assert Ash.Resource.Info.multitenancy_strategy(Adopted) == :attribute
    assert Ash.Resource.Info.multitenancy_attribute(Adopted) == :tenant_id
    assert Lagrange.Resource.Info.tenant_isolation_isolated?(Adopted) == true
    assert Lagrange.Resource.Info.tenant_content_key(Adopted) == {:ok, :tenant_id}

    assert {:ok, module} = compile("")

    assert [%{fields: [:tenant_id, :id]}] = AshPostgres.DataLayer.Info.custom_indexes(module)
  end

  @tag subject: "platform/FR-054/a-caller-reads-and-changes-only-its-own"
  test "a caller reads and changes only its own tenant's rows" do
    [mine, theirs] = [Ash.UUID.generate(), Ash.UUID.generate()]

    for tenant <- [mine, theirs] do
      Adopted
      |> Ash.Changeset.for_create(:create, %{tenant_id: tenant}, tenant: tenant)
      |> Ash.create!(authorize?: false)
    end

    assert [%{tenant_id: ^mine} = row] =
             Ash.read!(Adopted, tenant: mine, context: %{tenant_id: mine})

    assert [] == Ash.read!(Adopted, tenant: theirs, context: %{tenant_id: mine})

    assert {:error, %Ash.Error.Forbidden{}} =
             row
             |> Ash.Changeset.for_update(:update, %{}, context: %{tenant_id: theirs})
             |> Ash.update()

    assert :ok = Ash.destroy(row, context: %{tenant_id: mine})
  end

  @tag scenario: "platform/FR-054/S2"
  test "what the resource writes itself wins over the injected element" do
    assert {:ok, module} =
             compile("""
             policies do
               policy action_type(:read) do
                 authorize_if(expr(tenant_id == ^context(:tenant_id)))
                 authorize_if(actor_attribute_equals(:support?, true))
               end
             end

             multitenancy do
               strategy(:attribute)
               attribute(:tenant_id)
               global?(true)
             end

             tenant_content do
               key(:tenant_id)
               kept("a test fixture keeps its rows")
             end
             """)

    assert [%{policies: [_, _]} = read, update, destroy] = Ash.Policy.Info.policies(module)
    assert Enum.map([read, update, destroy], &types/1) == [[:read], [:update], [:destroy]]
    assert Ash.Resource.Info.multitenancy_global?(module)

    assert {:ok, "a test fixture keeps its rows"} =
             Lagrange.Resource.Info.tenant_content_kept(module)
  end

  @tag subject: "platform/FR-054/running-the-transformer-a-second-time-adds"
  test "running the transformer a second time adds nothing" do
    {:ok, once} = compile("")

    {:ok, twice} =
      compile("", "Lagrange.Resource, Lagrange.Resource.TenantOwned, #{inspect(TransformsTwice)}")

    assert shape(once) == shape(twice)
    assert Ash.Resource.Info.attributes(once) == Ash.Resource.Info.attributes(twice)

    assert AshPostgres.DataLayer.Info.custom_indexes(once) ==
             AshPostgres.DataLayer.Info.custom_indexes(twice)
  end

  @tag scenario: "platform/FR-054/S3"
  test "with the extension's policies dropped, the isolation verifier fails the build" do
    assert {:error, error} =
             compile(
               "",
               "Lagrange.Resource, Lagrange.Resource.TenantOwned, #{inspect(DropsTheTenantPolicies)}"
             )

    assert Exception.message(error) =~ "isolated?(true)"
  end

  @tag scenario: "platform/FR-054/S4"
  test "the extension without Lagrange.Resource beside it is refused" do
    assert {:error, error} = compile("", "Lagrange.Resource.TenantOwned")
    assert Exception.message(error) =~ "Lagrange.Resource"
  end
end
