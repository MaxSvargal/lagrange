defmodule Lagrange.Resource.TestIsolationDeclaredTest do
  @moduledoc "`testing/FR-1467`: the isolation proof excepts what a resource declares it cannot prove."
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.Isolation

  defmodule RuntimeTenantCheck do
    @moduledoc false
    use Ash.Policy.SimpleCheck

    @impl true
    def describe(_opts), do: "the record's tenant matches the caller's, decided at runtime"

    @impl true
    def match?(_actor, _context, _opts), do: false
  end

  defmodule ByCheck do
    @moduledoc false
    use Ash.Resource,
      domain: nil,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [Lagrange.Resource]

    tenant_isolation do
      isolated?(:by_check)
      reason("its policy compares tenants and the proof cannot seed it")
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, public?: true)
    end

    actions do
      defaults([:read, :destroy, update: []])
    end

    policies do
      policy always() do
        authorize_if(expr(tenant_id == ^context(:tenant_id)))
      end
    end
  end

  defmodule ByRuntimeCheck do
    @moduledoc false
    use Ash.Resource,
      domain: nil,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [Lagrange.Resource]

    tenant_isolation do
      isolated?(:by_check)
      reason("RuntimeTenantCheck compares tenants")
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, public?: true)
    end

    actions do
      defaults([:read])
    end

    policies do
      policy always() do
        authorize_if(Lagrange.Resource.TestIsolationDeclaredTest.RuntimeTenantCheck)
      end
    end
  end

  defmodule Undeclared do
    @moduledoc false
    use Ash.Resource,
      domain: nil,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [Lagrange.Resource]

    tenant_isolation do
      isolated?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, public?: true)
    end

    policies do
      policy always() do
        authorize_if(expr(tenant_id == ^context(:tenant_id)))
      end
    end
  end

  defmodule Declared do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(Lagrange.Resource.TestIsolationDeclaredTest.ByCheck)
      resource(Lagrange.Resource.TestIsolationDeclaredTest.ByRuntimeCheck)
    end
  end

  defmodule WithUndeclared do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(Lagrange.Resource.TestIsolationDeclaredTest.ByCheck)
      resource(Lagrange.Resource.TestIsolationDeclaredTest.ByRuntimeCheck)
      resource(Lagrange.Resource.TestIsolationDeclaredTest.Undeclared)
    end
  end

  defp resources(cases), do: cases |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

  @tag scenario: "testing/FR-1467/S1"
  test "a declared owner check needs no glue entry, and a glue entry changes nothing" do
    assert {:recognised, _} = Lagrange.Resource.TenantIsolation.classify(ByCheck)
    assert Isolation.cases(Declared) != []

    for except <- [[], [{ByCheck, "the glue's own reason"}]] do
      assert Isolation.generated_cases(Declared, except) == []
      assert Isolation.uncovered([Declared], except) == []
    end

    refute ByCheck in resources(Isolation.generated_cases(WithUndeclared, []))
  end

  @tag scenario: "testing/FR-1467/S2"
  test "an undeclared resource with no seedable primary read still needs a case" do
    assert Isolation.uncovered([WithUndeclared], []) == [Undeclared]
  end
end
