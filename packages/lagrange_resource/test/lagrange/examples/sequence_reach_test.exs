defmodule Lagrange.Examples.SequenceReachTest.Fx do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Examples.SequenceReachTest.Fx.Shelved)
    resource(Lagrange.Examples.SequenceReachTest.Fx.Skipping)
  end
end

defmodule Lagrange.Examples.SequenceReachTest.Fx.Shelved do
  @moduledoc "A machine that declares `:archived` and no transition into it."
  use Ash.Resource,
    domain: Lagrange.Examples.SequenceReachTest.Fx,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshStateMachine, Lagrange.Resource.Verification]

  ets do
    private?(true)
  end

  state_machine do
    initial_states([:draft])
    default_initial_state(:draft)
    extra_states([:archived])

    transitions do
      transition(:approve, from: :draft, to: :approved)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
  end

  actions do
    defaults([:read, create: [:tenant_id]])

    update :approve do
      change(transition_state(:approved))
    end
  end

  verification do
    outcomes(:approve, [:ok, {:invalid, :state}])
  end
end

defmodule Lagrange.Examples.SequenceReachTest.Fx.Skipping do
  @moduledoc "A machine whose `:approve` declares `:approved` and stores `:posted`."
  use Ash.Resource,
    domain: Lagrange.Examples.SequenceReachTest.Fx,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshStateMachine, Lagrange.Resource.Verification]

  ets do
    private?(true)
  end

  state_machine do
    initial_states([:draft])
    default_initial_state(:draft)

    transitions do
      transition(:approve, from: :draft, to: :approved)
      transition(:post, from: :approved, to: :posted)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
  end

  actions do
    defaults([:read, create: [:tenant_id]])

    update :approve do
      require_atomic?(false)
      change(set_attribute(:state, :posted))
    end

    update :post do
      change(transition_state(:posted))
    end
  end

  verification do
    outcomes(:approve, [:ok, {:invalid, :state}])
    outcomes(:post, [:ok, {:invalid, :state}])
  end
end

defmodule Lagrange.Examples.SequenceReachTest do
  @moduledoc "`verification/FR-1238`: every declared state reached, every stored move declared."
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Sequence
  alias Lagrange.Examples.SequenceReachTest.Fx.{Shelved, Skipping}
  alias Lagrange.Resource.Test.Shop

  @tag subject: "verification/FR-1238/S1"
  test "a declared state no transition reaches fails before any draw" do
    assert %{draft: {:draft, []}, approved: {:draft, [:approve]}} == Sequence.walk(Shelved)

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Sequence.resource(Shelved, %{}, product: Shop.Product)
      end

    assert error.message =~ ":archived unreachable"
    assert error.message =~ "Shelved/sequence"
  end

  @tag subject: "verification/FR-1238/S2"
  test "a step that stores a state pair the table does not link fails naming it" do
    assert {:state, [:draft], _declared, edges} = Sequence.machine(Skipping)
    refute {:approve, :draft, :posted} in edges

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Sequence.resource(Skipping, %{}, product: Shop.Product)
      end

    assert error.message =~ "from :draft to :posted"
    assert error.message =~ "the transition table does not link"
  end
end
