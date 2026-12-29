# protects: coding-loop/FR-590 a change whose slot waits add up past slot_wait_minutes since its last task commit keeps one slot_wait item naming the pool's size and holders, runs on_wait once, and closes it once the change holds a slot
defmodule Lagrange.Loop.SlotWaitItemTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, Inbox, Silences}
  alias Lagrange.Loop.Store.{Event, Loop}

  setup %{dir: dir} do
    root =
      repo!(dir, %{"c" => planned()},
        config:
          "[on_wait: \"cat >> #{dir}/on_wait.log; echo >> #{dir}/on_wait.log\", " <>
            "health: [slot_wait_minutes: 30]]"
      )

    {:ok, root: root, config: Config.load(root)}
  end

  defp loop!(root, change) do
    Ash.create!(
      Loop,
      %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
      action: :start
    )
  end

  defp event!(root, loop, kind, data) do
    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, kind: kind, data: data},
      action: :record
    )
  end

  defp waiting!(root, loop, holders) do
    event!(root, loop, "slot_waiting", %{
      "pool" => "/srv/_loop/slots/repo-1234",
      "size" => 2,
      "holders" => Enum.map(holders, &%{"loop" => &1.id, "changes" => &1.changes}),
      "changes" => loop.changes
    })
  end

  defp items(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "slot_wait"))

  defp notified(dir) do
    case File.read(Path.join(dir, "on_wait.log")) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.map(&JSON.decode!/1)
        |> Enum.filter(&(&1["kind"] == "slot_wait"))

      _ ->
        []
    end
  end

  defp tick(root, config, live, now),
    do: Silences.slot_wait(root, %{live: live, now: now}, config)

  defp minutes(at, m), do: DateTime.add(at, m * 60, :second)

  @tag scenario: "coding-loop/FR-590/S1"
  test "no item before the threshold, one after, and never a second", ctx do
    a = loop!(ctx.root, "a")
    b = loop!(ctx.root, "b")
    c = loop!(ctx.root, "c")
    wait = waiting!(ctx.root, c, [a, b])

    live = [
      %{loop: a, changes: ["a"], holds: true},
      %{loop: b, changes: ["b"], holds: true},
      %{loop: c, changes: ["c"], holds: false}
    ]

    assert tick(ctx.root, ctx.config, live, minutes(wait.inserted_at, 29)) == []
    assert items(ctx.root) == []

    tick(ctx.root, ctx.config, live, minutes(wait.inserted_at, 31))
    assert [item] = items(ctx.root)
    assert item.addressee == "orchestrator"
    assert item.change == "c"
    assert item.reason =~ "(2 slots)"
    assert item.reason =~ String.slice(a.id, 0, 8) <> " (live)"
    assert item.reason =~ String.slice(b.id, 0, 8) <> " (live)"
    assert item.reason =~ String.slice(c.id, 0, 8)
    assert [_] = notified(ctx.dir)

    tick(ctx.root, ctx.config, live, minutes(wait.inserted_at, 33))
    assert [again] = items(ctx.root)
    assert {again.id, again.seen} == {item.id, item.seen + 1}
    assert [_] = notified(ctx.dir)
  end

  @tag scenario: "coding-loop/FR-590/S2"
  test "waits add up across restarts since the last task commit", ctx do
    first = loop!(ctx.root, "c")
    waiting!(ctx.root, first, [])
    event!(ctx.root, first, "slot_taken", %{"waited_ms" => 20 * 60_000, "changes" => ["c"]})
    event!(ctx.root, first, "loop_ended", %{})
    Ash.update!(first, %{outcome: :stopped}, action: :finish)

    second = loop!(ctx.root, "c")
    wait = waiting!(ctx.root, second, [])
    live = [%{loop: second, changes: ["c"], holds: false}]

    assert ["slot_wait:c"] = tick(ctx.root, ctx.config, live, minutes(wait.inserted_at, 15))
    assert [item] = items(ctx.root)
    assert item.change == "c"
  end

  @tag scenario: "coding-loop/FR-590/S2"
  test "a task commit starts the sum again", ctx do
    first = loop!(ctx.root, "c")
    waiting!(ctx.root, first, [])
    event!(ctx.root, first, "slot_taken", %{"waited_ms" => 20 * 60_000, "changes" => ["c"]})

    Ash.create!(
      Event,
      %{
        loop_id: first.id,
        repo_root: ctx.root,
        change: "c",
        kind: "verdict",
        data: %{"verdict" => "converged"}
      },
      action: :record
    )

    Ash.update!(first, %{outcome: :stopped}, action: :finish)
    second = loop!(ctx.root, "c")
    wait = waiting!(ctx.root, second, [])
    live = [%{loop: second, changes: ["c"], holds: false}]

    assert tick(ctx.root, ctx.config, live, minutes(wait.inserted_at, 15)) == []
  end

  @tag scenario: "coding-loop/FR-590/S3"
  test "the item closes when the change takes a slot", ctx do
    c = loop!(ctx.root, "c")
    wait = waiting!(ctx.root, c, [])

    tick(
      ctx.root,
      ctx.config,
      [%{loop: c, changes: ["c"], holds: false}],
      minutes(wait.inserted_at, 31)
    )

    assert [_] = items(ctx.root)

    event!(ctx.root, c, "slot_taken", %{"waited_ms" => 31 * 60_000, "changes" => ["c"]})

    tick(
      ctx.root,
      ctx.config,
      [%{loop: c, changes: ["c"], holds: true}],
      minutes(wait.inserted_at, 32)
    )

    assert items(ctx.root) == []
  end

  test "slot_wait_minutes: nil opens no item", ctx do
    c = loop!(ctx.root, "c")
    wait = waiting!(ctx.root, c, [])
    config = put_in(ctx.config, [:health, :slot_wait_minutes], nil)

    assert tick(
             ctx.root,
             config,
             [%{loop: c, changes: ["c"], holds: false}],
             minutes(wait.inserted_at, 90)
           ) == []
  end
end
