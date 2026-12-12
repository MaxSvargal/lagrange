defmodule Lagrange.Loop.StewardItemRulesTest do
  # protects: coding-loop/FR-2262 the steward closes `run_ended` and
  # `orphaned` items by rule; plain ExUnit because the rules read loops,
  # runs and items of the store and a steward pass over a policy file
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.{AskRules, HostActions}
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  @now ~U[2026-12-11 10:00:00Z]

  setup %{dir: dir} do
    ctx = steward_setup(dir)
    {:ok, Map.put(ctx, :loops, Path.join(dir, "loops/product"))}
  end

  defp loop!(root, change) do
    loop =
      Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main", kind: "code"},
        action: :start
      )

    Process.sleep(2)
    loop
  end

  defp ended!(root, change),
    do: root |> loop!(change) |> Ash.update!(%{outcome: :failed}, action: :finish)

  defp item!(root, kind, change, loop) do
    Inbox.open(root, %{
      kind: kind,
      addressee: "orchestrator",
      change: change,
      reason: "run #{String.slice(loop.id, 0, 8)}: its process 999999 is gone",
      key: "#{kind}:#{if kind == "orphaned", do: change <> ":", else: ""}#{loop.id}"
    })
  end

  defp row(ctx, kind) do
    [row] = for r <- AskRules.items("product", [ctx.loops]), r["kind"] == kind, do: r
    row
  end

  defp decide(ctx, kind), do: AskRules.decide(kind, row(ctx, kind), [], ctx.root)

  @tag scenario: "coding-loop/FR-2262/S1"
  test "a run_ended item stays while nothing carries it and closes once a later loop started",
       ctx do
    ended = ended!(ctx.loops, "c")
    item!(ctx.loops, "run_ended", "c", ended)

    assert decide(ctx, "run_ended") == nil

    later = loop!(ctx.loops, "c")

    assert {:close, why} = decide(ctx, "run_ended")
    assert why =~ "the watch started loop #{String.slice(later.id, 0, 8)} of c after it"
  end

  @tag scenario: "coding-loop/FR-2262/S1"
  test "a run_ended item whose run parked an ask stays for the ask; one an orphaned item carries closes",
       ctx do
    ended = ended!(ctx.loops, "c")
    item!(ctx.loops, "run_ended", "c", ended)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: ended.id, repo_root: ctx.loops, change: "c", task: "1.1", branch: "b"},
        action: :start
      )

    Ash.update!(run, %{ask: "the loop's process ended", ref: "refs/loop/x/1.1"}, action: :park)
    item!(ctx.loops, "orphaned", "c", ended)
    assert decide(ctx, "run_ended") == nil

    Ash.update!(Ash.get!(TaskRun, run.id), %{ask: "withdrawn: done"}, action: :fault)

    assert {:close, "the orphaned item of c carries it (steward rule run_ended)"} =
             decide(ctx, "run_ended")
  end

  @tag scenario: "coding-loop/FR-2262/S2"
  test "an orphaned item closes once a later loop of its change started", ctx do
    ended = ended!(ctx.loops, "c")
    item!(ctx.loops, "orphaned", "c", ended)
    assert decide(ctx, "orphaned") == nil

    loop!(ctx.loops, "c")
    assert {:close, _} = decide(ctx, "orphaned")
  end

  @tag scenario: "coding-loop/FR-2262/S3"
  test "a pass of a close entry over item rows closes the item on the host", ctx do
    ended = ended!(ctx.loops, "c")
    item = item!(ctx.loops, "run_ended", "c", ended)
    loop!(ctx.loops, "c")

    policy!(ctx, [
      [
        id: "close-run-ended",
        action: :close,
        repo: "product",
        trigger: [row: "item", kind: "run_ended"],
        limits: [rule: "run_ended"]
      ]
    ])

    row!(ctx, %{"row" => "ask", "id" => "a1", "run" => "r1", "root" => ctx.loops, "ask" => "x"})
    pass(ctx, now: @now)
    pass(ctx, now: DateTime.add(@now, 300))

    assert_received {:steward, {:close, why}, "item:" <> id} when id == item.id
    assert why =~ "the watch started loop"

    trigger = row(ctx, "run_ended")
    steward = %{root: ctx.root, opts: []}
    assert {:ok, %{result: "closed"}} = HostActions.close(trigger, why, steward)
    assert %{closed_at: %DateTime{}, data: %{"closed" => ^why}} = Ash.get!(Item, item.id)
    assert {:ok, %{result: "already applied"}} = HostActions.close(trigger, why, steward)
  end
end
