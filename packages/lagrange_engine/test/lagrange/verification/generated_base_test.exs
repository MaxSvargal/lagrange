defmodule Lagrange.Verification.GeneratedBaseTest do
  @moduledoc "`verification/FR-059`: a base example is built when none is written."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Examples.{Domain, Formatter, Info, Runner}

  @fx "Lagrange.Verification.GeneratedBaseTest.Fx"

  defp resource(name, verification) do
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
        attribute(:body, :string, allow_nil?: false, public?: true)
      end

      actions do
        create :write do
          accept([:tenant_id, :body])
        end

        create :seal do
          accept([:tenant_id, :body])
          argument(:token, #{@fx}.Opaque, allow_nil?: false)
        end

        destroy(:purge)
      end

      policies do
        policy action(:purge) do
          forbid_if(always())
        end

        bypass action_type(:create) do
          authorize_if(#{@fx}.ClaimsScopeTenant)
        end

        policy always() do
          authorize_if(expr(tenant_id == ^context(:tenant_id)))
        end
      end

      #{verification}
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Suite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Opaque do
        use Ash.Type

        def storage_type(_constraints), do: :string
        def cast_input(value, _constraints), do: {:ok, value}
        def cast_stored(value, _constraints), do: {:ok, value}
        def dump_to_native(value, _constraints), do: {:ok, value}
      end

      defmodule #{@fx}.ClaimsScopeTenant do
        use Ash.Policy.SimpleCheck

        def describe(_opts), do: "the row claims the scope's tenant"

        def match?(_actor, %{changeset: changeset}, _opts) do
          Lagrange.Scope.Checks.scope_tenant(changeset) ==
            {:ok, Ash.Changeset.get_attribute(changeset, :tenant_id)}
        end
      end

      #{resource("Note", "")}
      #{resource("Memo", "verification do\n outcomes(:write, [:ok])\n end")}

      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          resource(#{@fx}.Note)
          resource(#{@fx}.Memo)
        end
      end

      defmodule #{@fx}.Suite do
        use Lagrange.Examples.Domain, domain: #{@fx}.Domain, register: false
      end

      defmodule #{@fx}.MemoWrite do
        use Lagrange.Examples, for: {#{@fx}.Memo, :write}, register: false

        example :writes do
          input tenant_id: {:given, :tenant, :id}, body: "written by hand"
        end
      end
      """)
    end

    %{
      note: Module.concat([@fx, "Note"]),
      memo: Module.concat([@fx, "Memo"]),
      suite: Module.concat([@fx, "Suite"])
    }
  end

  defp companion(suite, resource, action) do
    Module.concat([suite, resource |> Module.split() |> Enum.join(), Macro.camelize("#{action}")])
  end

  defp tests(suite),
    do: for(module <- suite.__lagrange_suites__(), test <- module.__ex_unit__().tests, do: test)

  defp keys(suite), do: Enum.map(tests(suite), & &1.tags[:subject])

  defp run_test!(suite, key) do
    test = Enum.find(tests(suite), &(&1.tags[:subject] == key))
    assert test, "the suite holds a test tagged subject: #{key}"
    apply(test.module, test.name, [%{module: test.module, test: test.name}])
  end

  @tag scenario: "verification/FR-059/S1"
  @tag subject: "verification/FR-059/S1/a-resource-with-no-companion-gets-derived"
  test "a resource with no companion gets a base and an other-tenant example, and both pass",
       %{note: note, suite: suite} do
    companion = companion(suite, note, :write)
    key = Info.key({note, :write})

    assert "#{key}/generated" in keys(suite)
    assert "#{key}/another_tenant" in keys(suite)
    assert %{outcome: :forbidden, actor: :other_tenant} = Info.example(companion, :another_tenant)

    assert :ok = Runner.run(companion, :generated, %{})
    assert :ok = Runner.run(companion, :another_tenant, %{})
    run_test!(suite, "#{key}/generated")
    run_test!(suite, "#{key}/another_tenant")
  end

  @tag scenario: "verification/FR-059/S2"
  @tag subject: "verification/FR-059/S2/a-written-companion-wins"
  test "a written companion's inputs are the derived examples' base, not generated ones",
       %{memo: memo, suite: suite} do
    companion = Module.concat([@fx, "MemoWrite"])
    refute Enum.any?(keys(suite), &String.starts_with?(&1, Info.key({memo, :write})))

    assert %{values: %{input: input}} = Info.example(companion, :another_tenant)
    assert Map.new(input).body == "written by hand"
    assert :ok = Runner.run(companion, :writes, %{})
    assert :ok = Runner.run(companion, :another_tenant, %{})
  end

  @tag scenario: "verification/FR-059/S3"
  @tag subject: "verification/FR-059/S3/an-unbuildable-base-is-named"
  test "an argument with no generator names the resource, the action and the argument",
       %{note: note, suite: suite} do
    key = Info.key({note, :seal})

    assert {^key, reason} = List.keyfind(suite.__lagrange_unbuildable__(), key, 0)
    assert reason =~ ":token"
    refute Enum.any?(keys(suite), &String.starts_with?(&1, key))

    assert Formatter.unbuildable(suite.__lagrange_unbuildable__()) =~ "#{key}: argument :token"

    purge = Info.key({note, :purge})
    assert {^purge, refused} = List.keyfind(suite.__lagrange_skipped__(), purge, 0)
    assert refused =~ "a member is refused"
    # No access matrix pins the refusal, so the base still runs and fails naming the policy
    # (finding 8 of the kit's verification), not a green skip.
    assert refused =~ "pins no `refuse` for the member"
    assert "#{purge}/generated" in keys(suite)
    assert Formatter.skipped(suite.__lagrange_skipped__()) =~ "#{purge}: a member is refused"

    assert Domain.run(companion(suite, note, :write), :another_tenant, %{}) == :ok
  end
end
