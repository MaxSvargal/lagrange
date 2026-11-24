defmodule Lagrange.Resource.TransitionsKitTest do
  @moduledoc "`testing/FR-1012`: the transitions kit ships in `lagrange_resource`'s `test_kit/`."
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.{Compile, Transitions}

  defp guarded(module) do
    """
    defmodule #{inspect(module)} do
      use Ash.Resource, domain: nil, extensions: [AshStateMachine, Lagrange.Resource]

      state_machine do
        initial_states([:a, :b])
        default_initial_state(:a)

        transitions do
          transition(:move, from: :a, to: :z)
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
          change({Lagrange.Resource.Changes.RequireState, state: :a})
        end
      end
    end
    """
  end

  @tag scenario: "testing/FR-1012/S1"
  test "the kit is compiled from test_kit/, which the package ships, and derives a race per guard" do
    source = Transitions.module_info(:compile)[:source] |> List.to_string()

    assert String.ends_with?(
             source,
             "/lagrange_resource/test_kit/lagrange/test_kit/transitions.ex"
           )

    project = Mix.Project.config()
    assert "test_kit" in project[:package][:files]
    assert "test_kit" in project[:elixirc_paths]

    module = Compile.unique(__MODULE__)
    assert {:ok, ^module} = Compile.compile(guarded(module), module)
    assert Transitions.guarded(module) == [move: [:a]]
  end
end
