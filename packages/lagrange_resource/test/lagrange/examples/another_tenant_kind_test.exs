defmodule Lagrange.Examples.AnotherTenantKindTest do
  @moduledoc "`verification/FR-9117`: the another-tenant example runs as an actor that tenant policies bind."
  # protects: verification/FR-9117
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Info}

  @fx "Lagrange.Examples.AnotherTenantKindTest.Fx"

  defp ticket(name, create_policy, read \\ "defaults([:read])") do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource,
        domain: #{@fx}.Domain,
        data_layer: Ash.DataLayer.Ets,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

      ets do
        private?(true)
      end

      tenant_isolation do
        isolated?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true)
      end

      actions do
        #{read}

        create :open do
          accept([:tenant_id, :title])
        end
      end

      policies do
        bypass actor_attribute_equals(:role, :admin) do
          authorize_if(always())
        end

        policy action_type(:create) do
          authorize_if(#{create_policy})
        end

        policy action_type(:read) do
          authorize_if(expr(tenant_id == ^actor(:company_id)))
        end
      end
    end
    """
  end

  defp product(name, crossing) do
    """
    defmodule #{@fx}.#{name} do
      @behaviour Lagrange.Examples.Product
      alias Lagrange.Resource.Test.ExamplesProduct, as: P
      alias Lagrange.Resource.Test.ExamplesProduct.Clerk

      defdelegate tenant(opts), to: P
      defdelegate tenant_state(tenant, state), to: P
      defdelegate tenant_states, to: P
      defdelegate scope(tenant, actor), to: P

      def actor(kind, company) when kind in [:admin, :clerk],
        do: Ash.Seed.seed!(Clerk, %{company_id: company.id, role: kind, company_state: company.state})

      def actor_kinds, do: [:admin, :clerk]
      def member, do: :admin
      def crosses_tenants, do: #{inspect(crossing)}
    end
    """
  end

  defp suite(name, resource, product) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.#{resource}],
        product: #{@fx}.#{product},
        register: false
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "BoundSuite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      #{ticket("Ticket", "Lagrange.Resource.Test.ExamplesProduct.ClerkOfRow")}
      #{ticket("LooseTicket", "actor_attribute_equals(:role, :clerk)")}

      #{ticket("BlindTicket", "Lagrange.Resource.Test.ExamplesProduct.ClerkOfRow", """
      read :read do
        primary?(true)
        filter(expr(title == "never written"))
      end
      """)}
      #{product("AdminProduct", [:admin])}
      #{product("CrossingProduct", [:admin, :clerk])}
      #{suite("BoundSuite", "Ticket", "AdminProduct")}
      #{suite("LooseSuite", "LooseTicket", "AdminProduct")}
      #{suite("BlindSuite", "BlindTicket", "AdminProduct")}
      #{suite("CrossingSuite", "Ticket", "CrossingProduct")}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp companion(suite, resource, action),
    do:
      Module.concat([
        fx(suite),
        "#{@fx}.#{resource}" |> String.replace(".", ""),
        Macro.camelize("#{action}")
      ])

  # Each example runs in a process of its own, as each test does: the ETS
  # tables of the product's tenants are private to their process. The rows
  # it leaves are read back in that process.
  defp run(companion, name) do
    fn ->
      result =
        try do
          Domain.run(companion, name, %{})
        rescue
          error in ExUnit.AssertionError -> {:failed, error.message}
        end

      {resource, _action} = Info.subject(companion)
      {result, Ash.read!(resource, authorize?: false)}
    end
    |> Task.async()
    |> Task.await(60_000)
  end

  @tag scenario: "verification/FR-9117/S1"
  test "a crossing member hands the example to a bound kind" do
    companion = companion("BoundSuite", "Ticket", :open)
    names = Enum.map(Info.examples(companion), & &1.name)

    assert :another_tenant in names
    assert {:ok, [_written]} = run(companion, :generated)
    assert {:ok, []} = run(companion, :another_tenant)
  end

  @tag scenario: "verification/FR-9117/S2"
  test "the bound kind still catches a missing tenant check" do
    companion = companion("LooseSuite", "LooseTicket", :open)
    assert :another_tenant in Enum.map(Info.examples(companion), & &1.name)

    assert {{:failed, message}, [row]} = run(companion, :another_tenant)
    assert message =~ "another_tenant"
    assert message =~ "expected outcome :forbidden"
    assert message =~ row.id
  end

  # guards: another tenant's empty read passes when the read finds nothing for anyone.
  @tag subject: "verification/FR-9117/an-empty-read-the-own-member-shares-fails"
  test "another tenant's empty read fails when the row's own member finds nothing either" do
    companion = companion("BlindSuite", "BlindTicket", :read)
    assert {:ok, _rows} = run(companion, :generated)

    assert {{:failed, message}, _rows} = run(companion, :another_tenant)
    assert message =~ "the same read as the row's own member found no seeded row"
  end

  @tag subject: "verification/FR-9117/an-empty-read-the-own-member-does-not-share-passes"
  test "another tenant's empty read passes when the row's own member finds the row" do
    assert {:ok, _rows} = run(companion("BoundSuite", "Ticket", :read), :another_tenant)
  end

  @tag scenario: "verification/FR-9117/S3"
  test "no bound kind is reported" do
    suite = fx("CrossingSuite")

    for action <- [:open, :read] do
      companion = companion("CrossingSuite", "Ticket", action)
      refute :another_tenant in Enum.map(Info.examples(companion), & &1.name), "#{action}"

      key = Info.key({fx("Ticket"), action}, :another_tenant)
      assert [reason] = for({^key, reason} <- suite.__lagrange_skipped__(), do: reason)
      assert reason =~ "every actor kind crosses tenants"
    end
  end
end
