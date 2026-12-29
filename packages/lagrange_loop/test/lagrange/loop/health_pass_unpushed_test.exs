# protects: coding-loop/FR-1507 unpushed landings of the last day are one item that names the setting and the count, and the next pushed landing closes it
defmodule Lagrange.Loop.HealthPassUnpushedTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, Inbox}
  alias Lagrange.Loop.Store.{Event, Setting}

  setup %{dir: dir} do
    root = repo!(Path.join(dir, "loop"), %{})
    origin = Path.join(dir, "origin.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(root, ["remote", "add", "origin", origin])
    git!(root, ["push", "-q", "-u", "origin", "main"])
    {:ok, root: root}
  end

  defp landing!(root, change, kind, pushed) do
    git!(root, ["commit", "-q", "--allow-empty", "-m", change])
    merge = git!(root, ["rev-parse", "HEAD"])
    data = %{"merge" => merge, "pushed" => pushed}
    attrs = %{repo_root: root, change: change, kind: kind, data: data}
    Ash.create!(Event, attrs, action: :record)
    merge
  end

  defp pass(ctx, opts \\ []) do
    opts = [log: Path.join(ctx.dir, "decisions.tsv"), units: nil, config: []] ++ opts
    refute "health-check:unpushed" in Enum.map(HealthPass.run(ctx.root, opts).findings, & &1.key)
    items(ctx.root)
  end

  defp items(root), do: for(i <- Inbox.items(root), i.kind == "unpushed", do: i)

  test "one item names the setting and the count until a landing is pushed", ctx do
    landing!(ctx.root, "one", "task_landed", false)
    merge = landing!(ctx.root, "two", "landed", false)

    assert [%{id: id}] = pass(ctx)
    assert [%{id: ^id, addressee: "orchestrator", reason: reason}] = pass(ctx)
    assert reason =~ merge
    assert reason =~ "unpushed landings of the last day: 2"
    assert reason =~ "set `push: true` in the host profile"

    landing!(ctx.root, "three", "landed", true)
    assert pass(ctx) == []
  end

  test "a push by hand closes the item", ctx do
    landing!(ctx.root, "one", "landed", false)
    assert [_] = pass(ctx)
    git!(ctx.root, ["push", "-q", "origin", "main"])
    assert pass(ctx) == []
  end

  test "a landing older than a day opens nothing", ctx do
    landing!(ctx.root, "one", "landed", false)
    assert pass(ctx, now: DateTime.add(DateTime.utc_now(), 2, :day)) == []
  end

  test "each watched repository has its own item", ctx do
    other = repo!(Path.join(ctx.dir, "other"), %{})
    landing!(other, "far", "landed", false)

    Ash.create!(
      Setting,
      %{key: "watch_tick:" <> other, value: DateTime.to_iso8601(DateTime.utc_now())},
      action: :put
    )

    assert pass(ctx) == []
    assert [%{reason: reason}] = items(other)
    assert reason =~ "origin, which #{other} does not have yet"
  end
end
