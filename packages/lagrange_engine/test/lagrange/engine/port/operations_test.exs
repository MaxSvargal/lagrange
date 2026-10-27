defmodule Lagrange.Engine.Port.OperationsTest do
  @moduledoc """
  The port has the operations the contract gives it, and no others.

  > An operation that exists because a Studio view found it convenient belongs
  > in the view, and its presence here is how a port stops being a contract and
  > becomes an adapter.
  >
  > -- `contracts/agent-runs-port.md` § *What this port must not do*

  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Port.AgentRuns

  @callbacks [
    {:start_run, 3},
    {:thread_history, 2},
    {:latest_run, 2},
    {:latest_runs, 2},
    {:subscribe, 2},
    {:unsubscribe, 1},
    {:decode_message, 2},
    {:supply_decision, 3},
    {:cancel_run, 2},
    {:delete_thread, 2}
  ]

  @tag subject: "Lagrange.Engine.Port.AgentRuns#callbacks"
  test "the behaviour declares exactly the expected callbacks" do
    declared =
      AgentRuns.behaviour_info(:callbacks)
      |> Enum.sort()

    assert declared == Enum.sort(@callbacks),
           """
           The port's callback list changed.

           If this is a new Studio convenience, it belongs in the view.
           If it is a real operation of `007`, update `contracts/agent-runs-port.md`
           **first** -- the contract is the thing this list is a copy of.
           """
  end

  for adapter <- [Lagrange.Engine.Port.Live, Lagrange.Engine.Port.Fake] do
    @tag subject: "Lagrange.Engine.Port.AgentRuns#implemented/#{inspect(adapter)}"
    test "#{inspect(adapter)} implements every callback" do
      adapter = unquote(adapter)
      Code.ensure_loaded!(adapter)

      for {name, arity} <- @callbacks do
        assert function_exported?(adapter, name, arity),
               "#{inspect(adapter)} does not implement #{name}/#{arity}"
      end
    end
  end
end
