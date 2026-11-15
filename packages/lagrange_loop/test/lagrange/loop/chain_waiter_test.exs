defmodule Lagrange.Loop.ChainWaiterTest do
  # protects: coding-loop/FR-439 one verdict waiter per batch chain wakes the
  # orchestrator only on a red no rule handles, an ask outside the policy, or
  # once when the whole chain is green.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Steward.ChainWaiter

  @now ~U[2026-11-14 10:00:00Z]

  setup %{dir: dir} do
    ctx = steward_setup(dir)
    {:ok, Map.put(ctx, :waiters, Path.join(dir, "steward/waiters"))}
  end

  defp verdict!(ctx, batch, run, status, failed \\ []) do
    row!(ctx, %{
      "row" => "verdict",
      "id" => "prepush:#{batch}:#{run}",
      "run" => "prepush:#{batch}:#{run}",
      "gate" => "prepush",
      "batch" => batch,
      "status" => status,
      "failed" => failed,
      "commit" => String.duplicate("a", 40)
    })
  end

  # A stubbed rule table of `act-on-every-red-verdict-at-once`: a rerun for
  # a `load` failure, nothing for any other.
  defp rules(row) do
    if "load" in (row["failed"] || []), do: {:handled, "rerun-load"}, else: :unhandled
  end

  defp feed(ctx, extra \\ []) do
    test = self()

    ChainWaiter.feed(
      [
        waiters: ctx.waiters,
        stream: ctx.stream,
        repo: "product",
        rules: &rules/1,
        wake: &send(test, {:wake, &1}),
        now: @now,
        steward: [
          root: ctx.root,
          stream: ctx.stream,
          policy: ctx.policy,
          log: ctx.log,
          state: ctx.state,
          actions: Lagrange.Loop.Test.StewardFake,
          test: test,
          now: @now
        ]
      ] ++ extra
    )
  end

  defp wakes do
    receive do
      {:wake, w} -> [w | wakes()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-439/S1"
  test "a chain of three batches wakes once, when the third goes green", ctx do
    policy!(ctx, [])
    chain = ChainWaiter.open(ctx.waiters, "product", ["b1", "b2", "b3"])

    verdict!(ctx, "b1", "r1", "green")
    feed(ctx)
    verdict!(ctx, "b2", "r1", "red", ["load"])
    feed(ctx)
    verdict!(ctx, "b2", "r2", "green")
    feed(ctx)
    assert wakes() == []

    verdict!(ctx, "b3", "r1", "green")
    feed(ctx)
    feed(ctx)

    assert [%{chain: ^chain, kind: "green", batch: "b3"}] = wakes()
    assert [%{"chain" => ^chain, "ended" => true}] = ChainWaiter.list(ctx.waiters)
  end

  @tag scenario: "coding-loop/FR-439/S2"
  test "a red no rule handles wakes at once and the waiter stays open", ctx do
    policy!(ctx, [])
    chain = ChainWaiter.open(ctx.waiters, "product", ["b1", "b2"])

    verdict!(ctx, "b1", "r1", "red", ["test/a_test.exs:12"])
    feed(ctx)

    assert [%{chain: ^chain, kind: "red", batch: "b1", text: text}] = wakes()
    assert text =~ "b1" and text =~ "test/a_test.exs:12"
    assert [%{"chain" => ^chain, "ended" => false}] = ChainWaiter.list(ctx.waiters)

    feed(ctx)
    assert wakes() == []
  end

  @tag scenario: "coding-loop/FR-439/S3"
  test "an ask the policy answers wakes no one and is a decision-log row", ctx do
    policy!(ctx, [
      [
        id: "overflow-continue",
        action: :answer,
        repo: "product",
        trigger: [row: "ask"],
        limits: [answer: "continue"]
      ]
    ])

    ChainWaiter.open(ctx.waiters, "product", ["b1"])
    row!(ctx, %{"row" => "ask", "id" => "ask:run-1:1", "run" => "run-1", "shape" => "overflow"})
    feed(ctx)

    assert wakes() == []
    assert_received {:steward, {:answer, "continue"}, "ask:run-1:1"}
    assert Enum.any?(log_rows(ctx.log), &(&1["what"] =~ "result answer"))
  end

  test "an ask outside the policy wakes the orchestrator", ctx do
    policy!(ctx, [])
    chain = ChainWaiter.open(ctx.waiters, "product", ["b1"])
    row!(ctx, %{"row" => "ask", "id" => "ask:run-2:1", "run" => "run-2", "shape" => "scope"})
    feed(ctx)

    assert [%{chain: ^chain, kind: "ask"}] = wakes()
    refute_received {:steward, :answer, _}
  end

  @tag scenario: "coding-loop/FR-439/S4"
  test "a batch added to a chain joins its waiter", ctx do
    chain = ChainWaiter.open(ctx.waiters, "product", ["b1"])
    assert ChainWaiter.join(ctx.waiters, chain, "b2") == :ok
    assert ChainWaiter.open(ctx.waiters, "product", ["b1"]) == chain

    assert [%{"chain" => ^chain, "batches" => ["b1", "b2"]}] = ChainWaiter.list(ctx.waiters)
  end
end
