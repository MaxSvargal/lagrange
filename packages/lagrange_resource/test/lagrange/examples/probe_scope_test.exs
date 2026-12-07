defmodule Lagrange.Examples.ProbeScopeTest do
  @moduledoc "`verification/FR-9116`: the member-refused check runs in the product's scope."
  # protects: verification/FR-9116
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Info}

  @fx "Lagrange.Examples.ProbeScopeTest.Fx"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Suite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.DeskScope do
        defstruct [:company, :actor]

        defimpl Ash.Scope.ToOpts do
          def get_actor(%{actor: actor}), do: {:ok, actor}
          def get_tenant(%{company: %{id: id}}), do: {:ok, id}
          def get_context(_scope), do: {:ok, %{shared: %{desk: "front"}}}
          def get_tracer(_scope), do: :error
          def get_authorize?(_scope), do: :error
        end
      end

      defmodule #{@fx}.Desk do
        defstruct [:id, state: :active]

        defimpl Ash.ToTenant do
          def to_tenant(%{id: id}, _resource), do: id
        end
      end

      defmodule #{@fx}.AtDesk do
        use Ash.Policy.SimpleCheck

        def describe(_opts), do: "the actor works at a desk"

        def match?(_actor, %{subject: %{context: context}}, _opts),
          do: is_binary(get_in(context, [:shared, :desk]))

        def match?(_actor, _context, _opts), do: false
      end

      defmodule #{@fx}.Ticket do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: Ash.DataLayer.Ets,
          authorizers: [Ash.Policy.Authorizer]

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read])

          create :open do
            accept([:tenant_id])
          end

          create :close_all do
            accept([:tenant_id])
          end
        end

        policies do
          policy action(:open) do
            authorize_if(#{@fx}.AtDesk)
          end

          policy action(:close_all) do
            forbid_if(always())
          end

          policy action_type(:read) do
            authorize_if(always())
          end
        end
      end

      defmodule #{@fx}.DeskProduct do
        @behaviour Lagrange.Examples.Product
        alias Lagrange.Resource.Test.ExamplesProduct, as: P
        defdelegate tenant(opts), to: P
        defdelegate actor(kind, tenant), to: P
        defdelegate tenant_state(tenant, state), to: P
        defdelegate actor_kinds, to: P
        defdelegate tenant_states, to: P
        defdelegate member, to: P
        def probe_tenant, do: %#{@fx}.Desk{id: Ash.UUID.generate()}

        def scope(company, actor), do: %#{@fx}.DeskScope{company: company, actor: actor}
      end

      defmodule #{@fx}.Suite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          resources: [#{@fx}.Ticket],
          product: #{@fx}.DeskProduct,
          register: false
      end
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp skipped(action) do
    key = Info.key({fx("Ticket"), action})
    for {^key, reason} <- fx("Suite").__lagrange_skipped__(), do: reason
  end

  @tag scenario: "verification/FR-9116/S1"
  test "a policy that reads the product's scope admits the member" do
    assert skipped(:open) == []
    companion = Module.concat([fx("Suite"), "#{@fx}.Ticket" |> String.replace(".", ""), "Open"])

    assert fn -> Domain.run(companion, :generated, %{}) end |> Task.async() |> Task.await() ==
             :ok
  end

  @tag scenario: "verification/FR-9116/S2"
  test "a policy that refuses every actor is still named" do
    assert [reason] = skipped(:close_all)
    assert reason =~ "a member is refused"
  end
end
