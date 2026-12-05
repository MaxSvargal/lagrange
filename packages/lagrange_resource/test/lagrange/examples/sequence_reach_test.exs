defmodule Lagrange.Examples.SequenceReachTest do
  @moduledoc "`verification/FR-1238`: every declared state is reachable and no undeclared move succeeds."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.Sequence

  @fx "Lagrange.Examples.SequenceReachTest.Fx"

  defp paper(name, transitions, post, extra \\ "") do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource,
        domain: #{@fx}.Domain,
        data_layer: Ash.DataLayer.Ets,
        extensions: [AshStateMachine, Lagrange.Resource.Verification]

      ets do
        private?(true)
      end

      state_machine do
        initial_states([:draft])
        default_initial_state(:draft)
        #{extra}

        transitions do
          #{transitions}
        end
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      end

      actions do
        defaults([:read, create: [:tenant_id]])

        update :approve do
          change(transition_state(:approved))
        end

        update :post do
          require_atomic?(false)
          #{post}
        end
      end

      verification do
        outcomes(:approve, [:ok, {:invalid, :state}])
        outcomes(:post, [:ok, {:invalid, :state}])
      end
    end
    """
  end

  @shortcut "change(after_action(fn _changeset, paper, _context -> {:ok, Ash.Seed.update!(paper, %{state: :posted})} end))"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Domain"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      #{paper("Sound", "transition(:approve, from: :draft, to: :approved)\ntransition(:post, from: :approved, to: :posted)", "change(transition_state(:posted))")}
      #{paper("Stranded", "transition(:approve, from: :draft, to: :approved)\ntransition(:post, from: :approved, to: :posted)", "change(transition_state(:posted))", "extra_states([:archived])")}
      #{paper("Shortcut", "transition(:approve, from: :draft, to: :approved)\ntransition(:post, from: :approved, to: :posted)", @shortcut)}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])
  defp context, do: %{file: __ENV__.file, line: __ENV__.line}

  @tag subject: "verification/FR-1238/a-reachable-machine-passes"
  test "a machine whose every state is reachable passes" do
    assert :ok =
             Sequence.resource(fx("Sound"), context(),
               product: Lagrange.Resource.Test.ExamplesProduct
             )
  end

  @tag scenario: "verification/FR-1238/S1"
  test "an unreachable state fails by name" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        Sequence.resource(fx("Stranded"), context(),
          product: Lagrange.Resource.Test.ExamplesProduct
        )
      end

    assert error.message =~ ":archived declared, yet unreachable"
  end

  @tag scenario: "verification/FR-1238/S2"
  test "an action that moves the row between unlinked states fails naming the pair" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        Sequence.resource(fx("Shortcut"), context(),
          product: Lagrange.Resource.Test.ExamplesProduct
        )
      end

    assert error.message =~ "from :draft to :posted"
  end
end
