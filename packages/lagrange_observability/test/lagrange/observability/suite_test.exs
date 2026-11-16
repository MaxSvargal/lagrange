defmodule Lagrange.Observability.SuiteTest do
  @moduledoc """
  `observability/FR-005`: in a suite the node runs no rollup reporter and no
  queue-depth poller of its own; a test that needs one starts it.
  """
  use ExUnit.Case, async: true
  # guards: a node-global process that reaches the repo on a timer reads outside every
  # test's sandbox, an OwnershipError per flush or poll; the suite rows keep them off

  @tag subject: "Lagrange.Observability.Supervisor/suite-starts-no-pollers"
  test "the node's observability supervisor starts no timed reader in a suite" do
    started =
      for {id, _pid, _type, modules} <-
            Supervisor.which_children(Lagrange.Observability.Supervisor),
          entry <- [id | List.wrap(modules)],
          do: entry

    refute Lagrange.Observability.RollupReporter in started
    refute Lagrange.Observability.QueueDepth in started
    refute :telemetry_poller in started
  end
end
