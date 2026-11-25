defmodule Lagrange.Resource.KitMutantsTest do
  @moduledoc """
  `verification/FR-1240`: each law of the resource kit passes on a fixture
  declaration and fails on the fixture after its mutant's edit; a law that
  misses its mutant is named with its kit and the mutant.
  """
  # protects: verification/FR-1240
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Resource.Test.DataCase, async: false

  alias Lagrange.Resource.TestKit.Kit
  alias LagrangeTestKit.Mutants

  @moduletag timeout: 300_000

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Asleep do
    @moduledoc false
    @behaviour LagrangeTestKit.Kit

    @impl true
    def extensions, do: Kit.extensions()
    @impl true
    def verifiers(extension), do: Kit.verifiers(extension)
    @impl true
    def generators(extension), do: Kit.generators(extension)
    @impl true
    def facts(resource), do: Kit.facts(resource)
    @impl true
    def custom(resource), do: Kit.custom(resource)
    @impl true
    def ceiling, do: Kit.ceiling()

    @impl true
    def laws(extension) do
      for %{key: :access_refusals} = law <- Kit.laws(extension),
          do: %{law | run: fn _resource -> :ok end}
    end
  end

  defmodule Forms do
    @moduledoc false
    def rounded(invoice), do: "Total #{Decimal.round(invoice.total, 2)}\n"
    def unrounded(invoice), do: "Total #{invoice.total}\n"
  end

  defmodule Printed do
    @moduledoc false
    defmacro __using__(render: render) do
      quote do
        use Ash.Resource,
          domain: Lagrange.Resource.KitMutantsTest.Domain,
          data_layer: Ash.DataLayer.Ets,
          extensions: [Lagrange.Resource.Verification]

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:total, :decimal, public?: true)
        end

        verification do
          state(:issued, total: Decimal.new("10.005"))

          golden(:invoice,
            render: {Lagrange.Resource.KitMutantsTest.Forms, unquote(render)},
            state: :issued
          )
        end
      end
    end
  end

  # One form twice: the mutant's render drops the rounding its golden file holds.
  defmodule Sound do
    @moduledoc false
    use Printed, render: :rounded
  end

  defmodule Mutant do
    @moduledoc false
    use Printed, render: :unrounded
  end

  @ticket """
  defmodule FIXTURE do
    use Ash.Resource,
      domain: Lagrange.Resource.KitMutantsTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [Lagrange.Resource.Verification]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:code, :string, public?: true)

      attribute(:status, :atom,
        allow_nil?: false,
        default: :open,
        public?: true,
        constraints: [one_of: [:open, :closed]]
      )
    end

    actions do
      defaults([:read, create: [:tenant_id, :code]])

      update :close do
        require_atomic?(false)
        accept([])
        validate(attribute_equals(:status, :open))
        change(set_attribute(:status, :closed))
      end

      update :rename do
        require_atomic?(false)
        accept([:code])
      end
    end

    policies do
      policy action_type([:read, :create]) do
        authorize_if(always())
      end

      policy action(:close) do
        authorize_if(always())
      end

      policy action(:rename) do
        authorize_if(actor_attribute_equals(:role, :clerk))
      end
    end

    verification do
      outcomes(:close, [:ok, {:invalid, :status}])
      outcomes(:rename, [:ok, :forbidden])
      transition(:close, from: [:open])
    end
  end
  """

  @typed """
  defmodule FIXTUREOpaque do
    use Ash.Type
    def storage_type(_constraints), do: :string
    def cast_input(value, _constraints), do: {:ok, value}
    def cast_stored(value, _constraints), do: {:ok, value}
    def dump_to_native(value, _constraints), do: {:ok, value}
  end

  """

  @machine """
  defmodule FIXTURE do
    use Ash.Resource,
      domain: Lagrange.Resource.KitMutantsTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [AshStateMachine, Lagrange.Resource.Verification]

    ets do
      private?(true)
    end

    state_machine do
      state_attribute(:status)
      initial_states([:open])
      default_initial_state(:open)

      transitions do
        transition(:close, from: :open, to: :closed)
        transition(:void, from: [:open, :closed], to: :void)
      end
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, create: [:tenant_id]])

      update :close do
        require_atomic?(false)
        accept([])
        change(transition_state(:closed))
      end

      update :void do
        require_atomic?(false)
        accept([])
        change(transition_state(:void))
      end
    end

    verification do
      outcomes(:close, [:ok, {:invalid, :status}])
      outcomes(:void, [:ok, {:invalid, :status}])
    end
  end
  """

  @guarded """
  defmodule FIXTURE do
    use Ash.Resource,
      domain: Lagrange.Resource.KitMutantsTest.Domain,
      data_layer: AshPostgres.DataLayer,
      extensions: [Lagrange.Resource.Verification]

    postgres do
      table("kit_tickets")
      repo(Lagrange.Resource.TestRepo)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:status, :atom, public?: true, constraints: [one_of: [:open, :closed]])
    end

    actions do
      defaults([:read])

      update :close do
        require_atomic?(false)
        accept([])
        change({Lagrange.Resource.Changes.RequireState, state: :open})
        change(set_attribute(:status, :closed))
      end
    end

    verification do
      transition(:close, from: [:open])
    end
  end
  """

  @tenanted """
  defmodule FIXTURE do
    use Ash.Resource,
      domain: Lagrange.Resource.KitMutantsTest.Domain,
      data_layer: AshPostgres.DataLayer,
      extensions: [Lagrange.Resource.Verification]

    postgres do
      table("kit_tickets")
      repo(Lagrange.Resource.TestRepo)
    end

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
      global?(false)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :string, public?: true)
      attribute(:status, :string, public?: true)
    end

    actions do
      defaults(create: [:status], update: [:status])

      read :read do
        primary?(true)
        multitenancy(:enforce)
      end
    end
  end
  """

  @coded """
  defmodule FIXTURE do
    use Ash.Resource,
      domain: Lagrange.Resource.KitMutantsTest.Domain,
      data_layer: AshPostgres.DataLayer,
      extensions: [Lagrange.Resource.Verification]

    postgres do
      table("kit_codes")
      repo(Lagrange.Resource.TestRepo)
    end

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :string, allow_nil?: false, public?: true)
      attribute(:code, :string, allow_nil?: false, public?: true)
      attribute(:amount, :decimal, allow_nil?: false, public?: true)
    end

    identities do
      identity(:unique_code, [:code])
    end

    actions do
      defaults([:read])
    end
  end
  """

  @posted """
  defmodule FIXTURE do
    use Ash.Resource,
      domain: Lagrange.Resource.KitMutantsTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource.Verification]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:quantity, :integer, allow_nil?: false, public?: true, constraints: [min: 1, max: 100])
      attribute(:seen, :integer, public?: true, writable?: false)
    end

    actions do
      defaults([:read])

      update :post do
        require_atomic?(false)
        accept([])

        change(fn changeset, _context ->
          Ash.Changeset.before_action(changeset, fn changeset ->
            posted = __MODULE__ |> Ash.read!(authorize?: false) |> Enum.filter(& &1.seen)
            Ash.Changeset.force_change_attribute(changeset, :seen, 0 * length(posted))
          end)
        end)
      end

      update :transfer do
        require_atomic?(false)
        accept([])
        argument(:to, :uuid, allow_nil?: false)

        change(fn changeset, _context ->
          Ash.Changeset.before_action(changeset, fn changeset ->
            other = Ash.get!(__MODULE__, changeset.arguments.to, authorize?: false)
            Ash.Seed.update!(other, %{quantity: other.quantity + 1})
            left = changeset.data.quantity - 1
            Ash.Changeset.force_change_attribute(changeset, :quantity, left)
          end)
        end)
      end
    end

    verification do
      commutes([:post])
      conserves(:quantity, over: [:transfer])
    end
  end
  """

  @proofs %{
    commutes: {@posted, {"0 * length(posted)", "length(posted)"}},
    conserves: {@posted, {"data.quantity - 1", "data.quantity - 2"}},
    golden: {__MODULE__.Sound, __MODULE__.Mutant},
    identity: {@coded, {"table(\"kit_codes\")", "table(\"kit_codes_loose\")"}},
    round_trip: {@coded, {"table(\"kit_codes\")", "table(\"kit_codes_loose\")"}},
    base_example: {@typed <> @ticket, {":code, :string", ":code, FIXTUREOpaque"}},
    access_refusals:
      {@ticket, {"authorize_if(actor_attribute_equals(:role, :clerk))", "authorize_if(always())"}},
    transition_refusals: {@ticket, {"validate(attribute_equals(:status, :open))", ""}},
    outcome_property:
      {@ticket, {"outcomes(:close, [:ok, {:invalid, :status}])", "outcomes(:close, [:ok])"}},
    sequence:
      {@machine, {"change(transition_state(:closed))", "change(set_attribute(:status, :void))"}},
    transition_race:
      {@guarded, {"change({Lagrange.Resource.Changes.RequireState, state: :open})", ""}},
    tenant_required: {@tenanted, {"global?(false)", "global?(true)"}},
    tenant_isolation: {@tenanted, {"multitenancy(:enforce)", "multitenancy(:bypass)"}}
  }

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      :examples_product => Lagrange.Resource.Test.ExamplesProduct
    })
  end

  @tag scenario: "verification/FR-1240/S1"
  @tag subject: "verification/FR-1240/S1/each-law-kills-its-mutant"
  test "each law of the resource kit passes on its fixture and fails on its mutant" do
    assert Mutants.prove(Kit, @proofs) == []
  end

  @tag scenario: "verification/FR-1240/S2"
  @tag subject: "verification/FR-1240/S2/a-law-that-misses-its-mutant"
  test "a law whose body always passes is named with its kit, key and mutant" do
    assert [line] = Mutants.prove(Asleep, @proofs)
    assert line =~ inspect(Asleep)
    assert line =~ "law :access_refusals"
    assert line =~ "passes on its mutant"
    assert line =~ "policy"
  end

  @tag subject: "verification/FR-1240/an-unproven-law"
  test "a law with no proof, and an edit the fixture does not hold, are named" do
    assert [unproven] = Mutants.prove(Asleep, %{})
    assert unproven =~ "no proof"

    assert [gone] = Mutants.prove(Asleep, %{access_refusals: {@ticket, {"no such text", ""}}})
    assert gone =~ "no such text"
  end
end
