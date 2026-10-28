defmodule Lagrange.Resource.StateGuardTest do
  @moduledoc """
  `agents/FR-262`: a `RequireState` guard and the transitions declared for its
  action name the same states, or the resource does not compile. A wildcard
  from-state means every state the machine declares; a guard the verifier
  cannot read fails with the guard's own message.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Resource.Test.Compile

  @guard Lagrange.Resource.Changes.RequireState
  @states [:a, :b, :c]

  @tag subject: "Lagrange.Resource.Verifiers.StateGuard/guard-names-from-states"
  property "a resource compiles exactly when its guard names its transition's from-states" do
    check all(from <- states(), guard <- states(), max_runs: 40) do
      module = Compile.unique(__MODULE__)
      result = Compile.compile(one_transition(module, inspect(from), state(guard)), module)

      if MapSet.new(List.wrap(from)) == MapSet.new(List.wrap(guard)) do
        assert {:ok, ^module} = result
      else
        assert {:error, %Spark.Error.DslError{} = error} = result
        message = Exception.message(error)
        assert message =~ ":move"
        for state <- List.wrap(from) ++ List.wrap(guard), do: assert(message =~ inspect(state))
      end
    end
  end

  @tag subject: "Lagrange.Resource.Verifiers.StateGuard/allowed-cases-compile"
  test "an unguarded transition, a guarded non-transition and a shared action compile" do
    module = Compile.unique(__MODULE__)
    assert {:ok, ^module} = Compile.compile(the_allowed_cases(module), module)
  end

  @tag subject: "Lagrange.Resource.Verifiers.StateGuard/wildcard"
  test "a wildcard transition agrees only with a guard naming every declared state" do
    module = Compile.unique(__MODULE__)
    source = one_transition(module, ":*", state([:z, :c, :b, :a]))
    assert {:ok, ^module} = Compile.compile(source, module)

    module = Compile.unique(__MODULE__)
    source = one_transition(module, ":*", state([:a, :b, :c]))
    assert {:error, %Spark.Error.DslError{} = error} = Compile.compile(source, module)
    assert Exception.message(error) =~ "transitions for :move"
    assert Exception.message(error) =~ ":z"
  end

  for {label, guard} <- [
        {"no options", inspect(@guard)},
        {"a nil state", "{#{inspect(@guard)}, state: nil}"},
        {"a list of strings", ~s({#{inspect(@guard)}, state: ["a"]})}
      ] do
    @tag subject: "Lagrange.Resource.Verifiers.StateGuard/unreadable/#{label}"
    test "a guard with #{label} fails the build with the guard's own message" do
      module = Compile.unique(__MODULE__)

      assert {:error, %Spark.Error.DslError{} = error} =
               Compile.compile(one_transition(module, ":a", unquote(guard)), module)

      message = Exception.message(error)
      assert message =~ ":move"
      assert message =~ "RequireState"
      refute message =~ "transitions for"
    end
  end

  defp states do
    @states
    |> StreamData.member_of()
    |> StreamData.list_of(min_length: 1, max_length: 3)
    |> StreamData.map(&Enum.uniq/1)
    |> StreamData.bind(fn
      [one] -> StreamData.member_of([one, [one]])
      many -> StreamData.constant(many)
    end)
  end

  defp state(states), do: "{#{inspect(@guard)}, state: #{inspect(states)}}"

  defp one_transition(module, from, guard) do
    """
    defmodule #{inspect(module)} do
      use Ash.Resource, domain: nil, extensions: [AshStateMachine, Lagrange.Resource]

      state_machine do
        initial_states(#{inspect(@states)})
        default_initial_state(:a)

        transitions do
          transition(:move, from: #{from}, to: :z)
        end
      end

      attributes do
        uuid_primary_key(:id)
      end

      actions do
        defaults([:read])

        update :move do
          require_atomic?(false)
          change(transition_state(:z))
          change(#{guard})
        end
      end
    end
    """
  end

  defp the_allowed_cases(module) do
    """
    defmodule #{inspect(module)} do
      use Ash.Resource, domain: nil, extensions: [AshStateMachine, Lagrange.Resource]

      state_machine do
        initial_states(#{inspect(@states)})
        default_initial_state(:a)

        transitions do
          transition(:open_up, from: :a, to: :b)
          transition(:finish, from: :a, to: :z)
          transition(:finish, from: :b, to: :z)
        end
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:note, :string, public?: true)
      end

      actions do
        defaults([:read])

        update :open_up do
          change(transition_state(:b))
        end

        update :annotate do
          require_atomic?(false)
          accept([:note])
          change(#{state(:a)})
        end

        update :finish do
          require_atomic?(false)
          change(transition_state(:z))
          change(#{state([:b, :a])})
        end
      end
    end
    """
  end
end
