defmodule Lagrange.Engine.StageLeasesTest do
  @moduledoc "The node's lease keeper (`agents/FR-244`) lives through a tick the database refuses."
  # Sync: shared_sandbox -- the keeper is a process of its own that reaches the database through the shared sandbox connection.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.StageLeases

  setup do
    registry = :"stage_leases_test_#{System.unique_integer([:positive])}"
    start_supervised!({Registry, keys: :unique, name: registry})
    holder = "fake/#{System.unique_integer([:positive])}"
    %{registry: registry, holder: holder}
  end

  @tag capture_log: true
  @tag subject: "Lagrange.Engine.StageLeases/tick-database-refuses-skipped-keeper"
  test "a tick the database refuses is skipped, and the keeper lives", ctx do
    keeper =
      start_supervised!(
        {StageLeases, holder: ctx.holder, registry: ctx.registry, renew_ms: 3_600_000, name: nil},
        restart: :temporary
      )

    {:ok, _owner} = Registry.register(ctx.registry, "not-a-uuid", nil)

    assert :ok = StageLeases.tick_now(keeper)
    assert Process.alive?(keeper)
  end
end
