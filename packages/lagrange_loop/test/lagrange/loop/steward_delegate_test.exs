defmodule Lagrange.Loop.StewardDelegateTest do
  # protects: coding-loop/FR-10468 an open `delegate` ledger entry answers the asks
  # of its shape as a policy answer entry, and a closed one answers nothing.
  use Lagrange.Loop.Case, async: false

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Store.LedgerEntry

  @now ~U[2026-12-20 02:00:00Z]
  @shape "harness fault: deps N is another account's"

  setup %{dir: dir}, do: {:ok, steward_setup(dir)}

  defp delegate!(ctx, state) do
    Ash.create!(
      LedgerEntry,
      %{
        repo_root: ctx.root,
        kind: "delegate",
        key: @shape,
        state: state,
        text: "merge main and run it again",
        person: "orchestrator"
      },
      action: :write
    )
  end

  defp ask!(ctx, id, shape),
    do: row!(ctx, %{"row" => "ask", "id" => id, "run" => "run-" <> id, "shape" => shape})

  @tag scenario: "coding-loop/FR-10468/S1"
  test "a delegated shape is answered by the steward; another shape is not", ctx do
    policy!(ctx, [])
    delegate!(ctx, "open")
    ask = ask!(ctx, "ask:a1", @shape)
    ask!(ctx, "ask:a2", "blocked: which currency does it post?")

    key = "delegate:#{@shape}|ask:a1"
    assert [{^key, "answer done"}] = pass(ctx, now: @now)
    assert_received {:steward, {:answer, "merge main and run it again"}, ^ask}
    refute_received {:steward, {:answer, _}, "ask:a2"}
  end

  @tag scenario: "coding-loop/FR-10468/S1"
  test "a done delegate answers nothing", ctx do
    policy!(ctx, [])
    delegate!(ctx, "done")
    ask!(ctx, "ask:a1", @shape)

    assert [] = pass(ctx, now: @now)
    refute_received {:steward, {:answer, _}, _}
  end
end
