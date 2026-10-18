defmodule Axonn.Resource.TenantIsolationTest do
  @moduledoc """
  `agents/declare-tenant-isolation-once`: a resource that adopts
  `Axonn.Resource` states whether it is tenant-isolated, and the verifier
  grades the policies it ends up with. A form it cannot read is named, not
  passed and not failed.
  """
  use ExUnit.Case, async: true

  alias Axonn.Resource.TenantIsolation
  alias Axonn.Resource.Test.Compile

  defmodule Run do
    @moduledoc false
    use Ash.Resource, domain: nil

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, public?: true)
    end
  end

  defmodule RuntimeTenantCheck do
    @moduledoc false
    use Ash.Policy.SimpleCheck

    @impl true
    def describe(_opts), do: "the record's tenant matches the caller's, decided at runtime"

    @impl true
    def match?(_actor, %{subject: %{context: context}}, _opts),
      do: is_map(context) and not is_nil(Map.get(context, :tenant_id))

    def match?(_actor, _context, _opts), do: false
  end

  defmodule InjectsATenantFilter do
    @moduledoc false
    defmodule Transformer do
      @moduledoc false
      use Spark.Dsl.Transformer

      require Ash.Expr

      alias Spark.Dsl.Transformer, as: T

      @tenant_from_scope {:_context, :tenant_id}

      def before?(_), do: true

      def transform(dsl) do
        {:ok, check} =
          T.build_entity(Ash.Policy.Authorizer, [:policies, :policy], :authorize_if,
            check:
              {Ash.Policy.Check.Expression,
               [expr: Ash.Expr.expr(tenant_id == ^@tenant_from_scope)]}
          )

        {:ok, policy} =
          T.build_entity(Ash.Policy.Authorizer, [:policies], :policy,
            condition: [{Ash.Policy.Check.ActionType, [type: [:read]]}],
            policies: [check]
          )

        {:ok, T.add_entity(dsl, [:policies], policy)}
      end
    end

    use Spark.Dsl.Extension, transformers: [Transformer]
  end

  @carries "expr(tenant_id == ^context(:tenant_id))"
  @by_actor "expr(tenant_id == ^actor(:tenant_id))"

  @fixtures %{
    carries_it: {"isolated?(true)", :tenant_id, @carries},
    through_a_relationship:
      {"isolated?(true)", :run, "expr(run.tenant_id == ^context(:tenant_id))"},
    without_any_restriction: {"isolated?(true)", :tenant_id, "always()"},
    no_declaration: {nil, :tenant_id, "actor_present()"},
    not_isolated_with_a_reason:
      {~s{isolated?(false)\nreason("scoped by its owner")}, :tenant_id, "actor_present()"},
    not_isolated_without_a_reason: {"isolated?(false)", :tenant_id, "actor_present()"},
    not_isolated_with_a_blank_reason:
      {~s{isolated?(false); reason("   ")}, :tenant_id, "actor_present()"},
    by_a_runtime_check: {"isolated?(true)", :tenant_id, inspect(RuntimeTenantCheck)},
    against_the_actor: {"isolated?(true)", :tenant_id, @by_actor},
    checked_with_a_reason:
      {~s{isolated?(:by_check)\nreason("RuntimeTenantCheck compares tenants")}, :tenant_id,
       inspect(RuntimeTenantCheck)},
    checked_without_a_reason: {"isolated?(:by_check)", :tenant_id, inspect(RuntimeTenantCheck)},
    on_a_tenant_ref: {"isolated?(true)", :tenant_ref, "expr(tenant_ref == ^context(:tenant_id))"}
  }

  defp compile(name, adopt? \\ true) do
    module = Compile.unique(__MODULE__)
    Compile.compile(source(module, Map.fetch!(@fixtures, name), adopt?), module)
  end

  defp source(module, {declaration, column, check}, adopt?) do
    extensions = if adopt?, do: ",\n  extensions: [Axonn.Resource]", else: ""

    declaration =
      if adopt? and declaration, do: "tenant_isolation do\n#{declaration}\nend", else: ""

    column =
      case column do
        :run -> "end\nrelationships do\nbelongs_to :run, #{inspect(Run)}, attribute_type: :uuid"
        name -> "attribute(#{inspect(name)}, :uuid, public?: true)"
      end

    """
    defmodule #{inspect(module)} do
      use Ash.Resource, domain: nil, authorizers: [Ash.Policy.Authorizer]#{extensions}
      #{declaration}
      attributes do
        uuid_primary_key(:id)
        #{column}
      end

      policies do
        policy action_type(:read) do
          authorize_if(#{check})
        end
      end
    end
    """
  end

  defp refused(name) do
    assert {:error, %Spark.Error.DslError{} = error} = compile(name)
    Exception.message(error)
  end

  @tag subject: "agents/declare-tenant-isolation-once/fixtures"
  test "every fixture compiles as a plain Ash.Resource, so a refusal is the verifier's" do
    for name <- Map.keys(@fixtures) do
      assert {:ok, module} = compile(name, false), "#{name}"
      assert Ash.Resource.Info.resource?(module)
    end
  end

  @tag scenario: "agents/declare-tenant-isolation-once/S1"
  test "declaring isolation while carrying no tenant restriction fails the build" do
    message = refused(:without_any_restriction)
    assert message =~ "tenant_isolation"
    assert message =~ "isolated?"
  end

  @tag scenario: "agents/declare-tenant-isolation-once/S2"
  test "a tenant_id with no declaration at all fails the build" do
    message = refused(:no_declaration)
    assert message =~ "tenant_id"
    assert message =~ "tenant_isolation"
  end

  @tag scenario: "agents/declare-tenant-isolation-once/S3"
  test "not isolated with a reason, or isolated directly or through a relationship, compiles" do
    for name <- [:not_isolated_with_a_reason, :carries_it, :through_a_relationship] do
      assert {:ok, _module} = compile(name), "#{name}"
    end
  end

  @tag scenario: "agents/declare-tenant-isolation-once/S4"
  test "an absent or blank reason fails the build, naming the reason" do
    assert refused(:not_isolated_without_a_reason) =~ "reason"
    assert refused(:not_isolated_with_a_blank_reason) =~ "reason"
  end

  @tag scenario: "agents/declare-tenant-isolation-once/S5"
  test "isolation spelled against the actor compiles and is named, not recognised" do
    assert {:ok, module} = compile(:against_the_actor)
    assert {:other_spelling, [finding | _]} = TenantIsolation.classify(module)
    assert finding.form =~ "actor(:tenant_id)"

    description = TenantIsolation.describe(module)
    assert description =~ inspect(module)
    assert description =~ "actor(:tenant_id)"
    assert description =~ "context(:tenant_id)"
  end

  @tag subject: "agents/declare-tenant-isolation-once/unreadable"
  test "isolation by a runtime check compiles and is named as unreadable" do
    assert {:ok, module} = compile(:by_a_runtime_check)
    assert {:unreadable, [finding | _]} = TenantIsolation.classify(module)
    assert finding.form =~ "RuntimeTenantCheck"

    description = TenantIsolation.describe(module)
    assert description =~ inspect(module)
    assert description =~ "RuntimeTenantCheck"
  end

  @tag subject: "agents/declare-tenant-isolation-once/by-check"
  test "isolated?(:by_check) needs a reason, and the classifier is not consulted" do
    assert {:ok, module} = compile(:checked_with_a_reason)
    assert Axonn.Resource.Info.tenant_isolation_isolated?(module) == :by_check
    assert {:unreadable, _} = TenantIsolation.classify(module)

    assert refused(:checked_without_a_reason) =~ "isolated?(:by_check)` needs a `reason`"
  end

  @tag subject: "agents/declare-tenant-isolation-once/tenant-ref"
  test "tenant_ref == ^context(:tenant_id) is recognised isolation" do
    assert {:ok, module} = compile(:on_a_tenant_ref)

    assert {:recognised, [%{form: "tenant_ref == ^context(:tenant_id)"}]} =
             TenantIsolation.classify(module)
  end

  @tag subject: "agents/declare-tenant-isolation-once/injected"
  test "the verifier grades injected policies: a tenant filter passes, a bypass alone does not" do
    {module, source} = injected(inspect(InjectsATenantFilter))
    refute source =~ "authorize_if"
    assert {:ok, ^module} = Compile.compile(source, module)

    {module, source} = injected("Axonn.Resource.OperatorAccess")
    assert {:error, error} = Compile.compile(source, module)
    assert Exception.message(error) =~ "tenant"
  end

  defp injected(extension) do
    module = Compile.unique(__MODULE__)

    {module,
     """
     defmodule #{inspect(module)} do
       use Ash.Resource,
         domain: nil,
         validate_domain_inclusion?: false,
         authorizers: [Ash.Policy.Authorizer],
         extensions: [Axonn.Resource, #{extension}]

       attributes do
         uuid_primary_key(:id)
         attribute(:tenant_id, :uuid, public?: true)
       end

       actions do
         defaults([:read])
       end

       tenant_isolation do
         isolated?(true)
       end
     end
     """}
  end
end
