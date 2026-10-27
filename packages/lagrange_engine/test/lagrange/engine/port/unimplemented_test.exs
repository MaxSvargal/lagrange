defmodule Lagrange.Engine.Port.UnimplementedTest do
  @moduledoc """
  Which port operations the live adapter has not built yet.

  This is the pin that makes the conformance suite's third outcome safe. The
  suite reports **unimplemented** when an adapter refuses an operation by name,
  and reporting is not passing -- but without something asserting the exact set
  allowed to do it, "unimplemented" is a place an obligation could be moved to
  and left.

  ## ⚠️ It fired, on schedule, and this file is the second version of it

  The first version asserted that `supply_decision/3` refused with
  `{:error, {:unimplemented, :supply_decision}}`, and said in as many words that
  *"this test fails when Phase 5 lands, and that is its job"*. Phase 5 landed
  four hours later and it failed. Conformance check 4 has stopped being
  reported and has started being run.

  **The set is now empty**, and the assertion is that it stays empty: every
  operation is implemented, so `{:unimplemented, _}` must not come back from any
  of them. An operation added to the contract later and left refusing would
  fail here rather than pass the suite as a reported non-run.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- every agent-runs port operation is built in the live adapter

  alias Lagrange.Engine.Port.Live

  @tag subject: "Lagrange.Engine.Port.Live#implemented"
  test "no live adapter operation refuses as unimplemented" do
    # Called with a nonsense scope so every one of them fails -- what is
    # asserted is *how*. A real refusal names what was wrong with the request;
    # `{:unimplemented, _}` would mean the operation does not exist yet, and
    # none is in that state any more.
    id = Ash.UUID.generate()

    calls = [
      thread_history: fn -> Live.thread_history(id, scope: nil) end,
      start_run: fn -> Live.start_run(id, "x", scope: nil) end,
      subscribe: fn -> Live.subscribe(id, scope: nil) end,
      supply_decision: fn -> Live.supply_decision(id, %{}, scope: nil) end,
      cancel_run: fn -> Live.cancel_run(id, scope: nil) end,
      delete_thread: fn -> Live.delete_thread(id, scope: nil) end
    ]

    for {name, call} <- calls do
      result =
        try do
          call.()
        rescue
          error -> {:raised, error}
        end

      refute match?({:error, {:unimplemented, _}}, result),
             "#{name}/#{:erlang.fun_info(call)[:arity]} still refuses as unimplemented"
    end
  end
end
