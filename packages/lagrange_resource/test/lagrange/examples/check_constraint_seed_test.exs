defmodule Lagrange.Examples.CheckConstraintSeedTest do
  @moduledoc "`verification/FR-9112`: a row a derived example needs meets the database's checks."
  # protects: verification/FR-9112
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Resource.Test.DataCase, async: false

  alias Lagrange.Examples.{Domain, Info}

  @fx "Lagrange.Examples.CheckConstraintSeedTest.Fx"

  defp suite(name, product) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.Grant],
        product: #{product},
        derive: [:constraints, :read_back],
        register: false
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "GrantSuite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.DrawOne do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          left = Ash.Changeset.get_data(changeset, :left)
          Ash.Changeset.change_attribute(changeset, :left, left - 1)
        end
      end

      defmodule #{@fx}.Grant do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: AshPostgres.DataLayer,
          extensions: [AshStateMachine]

        postgres do
          table("kit_grants")
          repo(Lagrange.Resource.TestRepo)

          check_constraints do
            check_constraint(:left, "left_within_bought",
              check: ~s("left" >= 0 AND "left" <= bought),
              message: "must stay between 0 and the credits bought"
            )
          end
        end

        state_machine do
          initial_states([:open])
          default_initial_state(:open)

          transitions do
            transition(:close, from: :open, to: :closed)
          end
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:bought, :integer, allow_nil?: false, public?: true)
          attribute(:left, :integer, allow_nil?: false, public?: true)
          attribute(:state, :atom, allow_nil?: false, public?: true, default: :open,
            constraints: [one_of: [:open, :closed]])
        end

        actions do
          defaults([:read])

          update :draw do
            require_atomic?(false)
            change(#{@fx}.DrawOne)
          end

          update :close do
            require_atomic?(false)
            change(transition_state(:closed))
          end
        end
      end

      defmodule #{@fx}.GrantProduct do
        @behaviour Lagrange.Examples.Product
        alias Lagrange.Resource.Test.ExamplesProduct, as: P
        defdelegate tenant(opts), to: P
        defdelegate actor(kind, tenant), to: P
        defdelegate tenant_state(tenant, state), to: P
        defdelegate actor_kinds, to: P
        defdelegate tenant_states, to: P
        defdelegate member, to: P
        defdelegate scope(tenant, actor), to: P
        defdelegate probe_tenant, to: P

        def seeds, do: [#{@fx}.Grant]

        def seed(#{@fx}.Grant, attributes, _tenant) do
          bought = Map.get(attributes, :bought, 10)
          Ash.Seed.seed!(#{@fx}.Grant, Map.merge(%{bought: bought, left: bought}, attributes))
        end
      end

      #{suite("GrantSuite", "#{@fx}.GrantProduct")}
      #{suite("BareSuite", "Lagrange.Resource.Test.ExamplesProduct")}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp companion(suite, action),
    do:
      Module.concat([
        fx(suite),
        "#{@fx}.Grant" |> String.replace(".", ""),
        Macro.camelize("#{action}")
      ])

  defp names(companion), do: Enum.map(Info.examples(companion), & &1.name)

  # Each example runs in a process of its own, as each test does: the ETS
  # tables of the product's tenants are private to their process.
  defp run(companion, name),
    do: fn -> Domain.run(companion, name, %{}) end |> Task.async() |> Task.await(60_000)

  @tag scenario: "verification/FR-9112/S1"
  test "a product's seed meets the check" do
    companion = companion("GrantSuite", :draw)

    assert :generated in names(companion)
    assert length(names(companion)) > 1
    for name <- names(companion), do: assert(run(companion, name) == :ok, inspect(name))
  end

  @tag scenario: "verification/FR-9112/S2"
  test "a check no builder answers is unbuildable, not failed" do
    suite = fx("BareSuite")
    key = Info.key({fx("Grant"), :draw})

    assert {^key, reason} = List.keyfind(suite.__lagrange_unbuildable__(), key, 0)
    assert reason =~ "left_within_bought"
    assert reason =~ inspect(fx("Grant"))
    refute Code.ensure_loaded?(companion("BareSuite", :draw))
    refute Enum.any?(suite.__lagrange_keys__(), &String.starts_with?(&1, key))

    for companion <- suite.__lagrange_suites__(), name <- names(companion) do
      assert run(companion, name) == :ok, inspect({companion, name})
    end
  end

  @tag scenario: "verification/FR-9112/S3"
  test "the example's own value survives the product's seed" do
    companion = companion("GrantSuite", :close)

    assert :from_closed in names(companion)
    assert run(companion, :from_closed) == :ok
    rows = Ash.read!(fx("Grant"), authorize?: false)
    assert rows != []
    assert Enum.all?(rows, &(&1.state == :closed)), inspect(rows)
  end
end
