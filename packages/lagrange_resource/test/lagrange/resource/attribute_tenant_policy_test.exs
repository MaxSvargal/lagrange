defmodule Lagrange.Resource.AttributeTenantPolicyTest do
  @moduledoc """
  `platform/FR-248`: a resource on attribute multitenancy carries the derived
  row-level security policy on its multitenancy attribute without a
  `tenant_content` declaration, `isolated?(false)` opts out, and a
  `tenant_content` key naming another attribute fails the build.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Changes.SetTenantSetting
  alias Lagrange.Resource.Preparations.SetTenantSetting, as: PrepareTenantSetting
  alias Lagrange.Resource.RowLevelSecurity
  alias Lagrange.Resource.Test.Compile

  @by_check """
  tenant_isolation do
    isolated?(:by_check)
    reason("attribute multitenancy filters every read to the scope's tenant")
  end
  """

  @not_isolated """
  tenant_isolation do
    isolated?(false)
    reason("a test fixture shared by every tenant")
  end
  """

  @multitenancy """
  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
  """

  @tag scenario: "platform/FR-248/S1"
  test "attribute multitenancy without tenant content carries the policy on its attribute" do
    assert {:ok, module} = compile(@by_check <> @multitenancy)

    assert Lagrange.Resource.Info.tenant_content_key(module) == :error

    assert [%{up: up, down: down}] = policy(module)

    assert up ==
             ~s{CREATE POLICY lagrange_tenant ON "attribute_tenant_fixtures" AS RESTRICTIVE } <>
               ~s{USING ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid) } <>
               ~s{WITH CHECK ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)}

    assert down == ~s{DROP POLICY IF EXISTS lagrange_tenant ON "attribute_tenant_fixtures"}

    base = RowLevelSecurity.base_statement()

    assert [%{up: base_up}] =
             module
             |> AshPostgres.DataLayer.Info.custom_statements()
             |> Enum.filter(&(&1.name == base))

    assert base_up =~
             ~s{CREATE POLICY lagrange_tenant_base ON "attribute_tenant_fixtures" USING (}

    assert Enum.any?(Ash.Resource.Info.changes(module), &(&1.change == {SetTenantSetting, []}))

    assert Enum.any?(
             Ash.Resource.Info.preparations(module),
             &(&1.preparation == {PrepareTenantSetting, []})
           )
  end

  @tag scenario: "platform/FR-248/S3"
  test "isolated?(false) on attribute multitenancy derives no policy" do
    assert {:ok, module} = compile(@not_isolated <> @multitenancy)

    assert policy(module) == []
    refute Enum.any?(Ash.Resource.Info.changes(module), &(&1.change == {SetTenantSetting, []}))
  end

  @tag subject: "platform/FR-248/S3/tenant-content-still-derives"
  test "isolated?(false) with a tenant_content key still derives the policy from the key" do
    assert {:ok, module} =
             compile(
               @not_isolated <>
                 @multitenancy <>
                 """
                 tenant_content do
                   key(:tenant_id)
                   kept("a test fixture keeps its rows")
                 end
                 """
             )

    assert [%{up: up}] = policy(module)
    assert up =~ ~s{USING ("tenant_id" = }
  end

  @tag scenario: "platform/FR-248/S4"
  test "a tenant_content key and a multitenancy attribute that differ fail the build, naming both" do
    module = Compile.unique(__MODULE__)

    assert {:error, %Spark.Error.DslError{} = error} =
             compile(
               @by_check <>
                 @multitenancy <>
                 """
                 tenant_content do
                   key(:owner_ref)
                   kept("a test fixture keeps its rows")
                 end
                 """,
               module
             )

    message = Exception.message(error)
    assert message =~ inspect(module)
    assert message =~ ":owner_ref"
    assert message =~ ":tenant_id"
  end

  @opted_out """
  row_level_security do
    derive?(false)
    reason("the product keeps its own tenant_isolation policy on tenant_id")
  end
  """

  @tag scenario: "platform/FR-248/S6"
  test "a resource opts out with a reason, and the declaration without one fails the build" do
    assert {:ok, module} = compile(@by_check <> @multitenancy <> @opted_out)
    refute_derived(module)

    reasonless = Compile.unique(__MODULE__)

    assert {:error, %Spark.Error.DslError{} = error} =
             compile(
               @by_check <>
                 @multitenancy <>
                 """
                 row_level_security do
                   derive?(false)
                 end
                 """,
               reasonless
             )

    message = Exception.message(error)
    assert message =~ inspect(reasonless)
    assert message =~ "reason"
  end

  @tag subject: "platform/FR-248/S6/blank-reason-fails"
  test "a blank reason fails the build like a missing one" do
    module = Compile.unique(__MODULE__)

    assert {:error, %Spark.Error.DslError{} = error} =
             compile(
               @by_check <>
                 @multitenancy <>
                 """
                 row_level_security do
                   derive?(false)
                   reason("  ")
                 end
                 """,
               module
             )

    assert Exception.message(error) =~ inspect(module)
  end

  @tag subject: "platform/FR-248/S6/tenant-content-opts-out-too"
  test "the resource opt-out drops a policy derived from a tenant_content key too" do
    assert {:ok, module} =
             compile(
               @by_check <>
                 @multitenancy <>
                 @opted_out <>
                 """
                 tenant_content do
                   key(:tenant_id)
                   kept("a test fixture keeps its rows")
                 end
                 """
             )

    refute_derived(module)
  end

  @tag subject: "platform/FR-248/S5/compiled-without-the-policy"
  test "with the product opt-out key set, attribute multitenancy derives nothing" do
    LagrangeTestKit.Config.with_config(:lagrange_resource, tenant_policy_from_multitenancy: false)

    assert {:ok, module} = compile(@by_check <> @multitenancy)
    refute_derived(module)
  end

  @tag subject: "platform/FR-248/S5/tenant-content-keeps-its-policy"
  test "with the product opt-out key set, a tenant_content key still derives the policy" do
    LagrangeTestKit.Config.with_config(:lagrange_resource, tenant_policy_from_multitenancy: false)

    assert {:ok, module} =
             compile(
               @by_check <>
                 @multitenancy <>
                 """
                 tenant_content do
                   key(:tenant_id)
                   kept("a test fixture keeps its rows")
                 end
                 """
             )

    assert [_policy] = policy(module)
  end

  defp refute_derived(module) do
    assert module
           |> AshPostgres.DataLayer.Info.custom_statements()
           |> Enum.filter(&(Atom.to_string(&1.name) =~ "lagrange_tenant")) == []

    refute Enum.any?(Ash.Resource.Info.changes(module), &(&1.change == {SetTenantSetting, []}))

    refute Enum.any?(
             Ash.Resource.Info.preparations(module),
             &(&1.preparation == {PrepareTenantSetting, []})
           )
  end

  defp policy(module) do
    statement = RowLevelSecurity.statement()

    module
    |> AshPostgres.DataLayer.Info.custom_statements()
    |> Enum.filter(&(&1.name == statement))
  end

  defp compile(body, module \\ Compile.unique(__MODULE__)) do
    source = """
    defmodule #{inspect(module)} do
      use Ash.Resource,
        domain: nil,
        validate_domain_inclusion?: false,
        data_layer: AshPostgres.DataLayer,
        extensions: [Lagrange.Resource]

      postgres do
        table("attribute_tenant_fixtures")
        repo(Lagrange.Resource.TestRepo)
      end

      attributes do
        uuid_v7_primary_key(:id)
        attribute :tenant_id, :uuid, allow_nil?: false, public?: true
        attribute :owner_ref, :string, allow_nil?: false, public?: true
      end

      actions do
        defaults([:read, :destroy, create: [], update: []])
      end

      #{body}
    end
    """

    Compile.compile(source, module)
  end
end
