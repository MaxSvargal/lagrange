defmodule Lagrange.Examples.ReadBackTest do
  @moduledoc """
  `verification/FR-1235` read_back against a data layer that writes only the
  columns a changeset changes: each draw meets the row as built, a field a
  change of the action sets from the input is named not decided, and a value
  lost at write time still fails.
  """
  # protects: verification/FR-1235
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Resource.Test.DataCase, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Examples.{Domain, Info}

  @fx "Lagrange.Examples.ReadBackTest.Fx"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Suite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.AllLeft do
        use Ash.Resource.Change

        def change(changeset, _opts, _context),
          do: Ash.Changeset.change_attribute(changeset, :left, Ash.Changeset.get_attribute(changeset, :bought))
      end

      defmodule #{@fx}.LoseLeft do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          Ash.Changeset.before_action(changeset, &Ash.Changeset.force_change_attribute(&1, :left, 0))
        end
      end

      defmodule #{@fx}.Grant do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: AshPostgres.DataLayer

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

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:bought, :integer, allow_nil?: false, public?: true, constraints: [min: 1, max: 1000])
          attribute(:left, :integer, allow_nil?: false, public?: true, constraints: [min: 0, max: 1000])
          attribute(:state, :atom, allow_nil?: false, public?: true, default: :open,
            constraints: [one_of: [:open, :closed]])
        end

        actions do
          defaults([:read])

          update :set_state do
            require_atomic?(false)
            accept([:state])
          end

          create :grant_all do
            accept([:tenant_id, :bought, :left])
            change(#{@fx}.AllLeft)
          end

          create :grant_lost do
            accept([:tenant_id, :bought, :left])
            change(#{@fx}.LoseLeft)
          end
        end
      end

      defmodule #{@fx}.Product do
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
          Ash.Seed.seed!(#{@fx}.Grant, Map.merge(%{bought: 10, left: 10, state: :open}, attributes))
        end
      end

      defmodule #{@fx}.Suite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          resources: [#{@fx}.Grant],
          product: #{@fx}.Product,
          derive: [:read_back],
          register: false
      end
      """)
    end

    :ok
  end

  defp companion(action),
    do:
      Module.concat([
        "#{@fx}.Suite",
        "#{@fx}.Grant" |> String.replace(".", ""),
        Macro.camelize("#{action}")
      ])

  # Each example runs in a process of its own, as each test does; a failure comes back as
  # `{:failed, message}`.
  defp read_back(action) do
    fn ->
      try do
        Domain.run(companion(action), :read_back, %{})
      rescue
        error in ExUnit.AssertionError -> {:failed, error.message}
      end
    end
    |> Task.async()
    |> Task.await(60_000)
  end

  @tag subject: "verification/FR-1235/each-read-back-draw-meets-the-row-as-built"
  test "an update's draws each meet the row as built, not as the last draw left it" do
    assert :read_back in Enum.map(Info.examples(companion(:set_state)), & &1.name)
    assert read_back(:set_state) == :ok
  end

  @tag subject: "verification/FR-1235/a-field-a-change-sets-is-not-decided"
  test "a field a change sets whatever the input is named not decided, the rest compared" do
    printed = capture_io(fn -> assert read_back(:grant_all) == :ok end)
    key = Info.key({Module.concat([@fx, "Grant"]), :grant_all}, :read_back)

    assert printed =~
             "#{key}: not decided, a change of the action sets [:left] whatever the input"
  end

  @tag subject: "verification/FR-1235/a-value-lost-at-write-time-fails"
  test "a value the write loses after the changes ran fails naming the field" do
    assert {:failed, message} = read_back(:grant_lost)
    assert message =~ "the row read back differs: :left"
  end
end
