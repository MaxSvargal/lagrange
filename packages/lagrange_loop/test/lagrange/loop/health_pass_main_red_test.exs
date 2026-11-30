defmodule Lagrange.Loop.HealthPassMainRedTest do
  # protects: coding-loop/FR-1968 a red record of main is one `main-red:REPO`
  # alert of the health pass, opened once, kept while red and resolved by the
  # next green record (coding-loop/FR-1617).
  use Lagrange.Loop.Case, async: false

  alias Gatehouse.OpenSpec.Land.{Main, Store}
  alias Lagrange.Loop.{HealthPass, Inbox}

  setup %{dir: dir} do
    root = repo!(dir, %{})
    {:ok, root: root, repo: HealthPass.repository(root), log: Path.join(dir, "decisions.tsv")}
  end

  defp prove!(root, state, steps \\ []) do
    Main.write(Store.dir(root), %{
      "sha" => "abc123def4567890",
      "state" => state,
      "steps" => steps,
      "tests" => [],
      "log" => "/tmp/prove.log"
    })
  end

  defp pass(ctx), do: HealthPass.run(ctx.root, log: ctx.log, units: nil, main: ctx.root)

  defp key(ctx), do: "alert:main-red:" <> ctx.repo

  test "two red proves open one alert and a green prove resolves it", ctx do
    assert prove!(ctx.root, "red", ["package_surface"]) == :opened
    first = pass(ctx)
    assert key(ctx) in first.opened

    [item] = for i <- Inbox.rows(ctx.repo), i.key == key(ctx), do: i
    assert item.reason =~ "main abc123def456 red at package_surface"
    assert item.evidence == "/tmp/prove.log"

    assert prove!(ctx.root, "red", ["package_surface"]) == :kept
    second = pass(ctx)
    refute key(ctx) in second.opened
    assert length(for i <- Inbox.rows(ctx.repo), i.key == key(ctx), do: i) == 1

    assert prove!(ctx.root, "green") == :closed
    third = pass(ctx)
    assert key(ctx) in third.resolved
    assert for(i <- Inbox.rows(ctx.repo), i.key == key(ctx), do: i) == []
  end

  # protects: coding-loop/FR-1969 the culprit a red record names is one
  # `fixforward:REPO:BRANCH` item, resolved with the record's next green.
  test "a named culprit opens its fix-forward item beside main-red", ctx do
    Main.write(Store.dir(ctx.root), %{
      "sha" => "abc123def4567890",
      "state" => "red",
      "steps" => ["test"],
      "tests" => ["t1"],
      "log" => "/tmp/prove.log",
      "culprit" => %{"branch" => "lane/b2", "merge" => "m2"}
    })

    fix = "alert:fixforward:#{ctx.repo}:lane/b2"
    first = pass(ctx)
    assert fix in first.opened and key(ctx) in first.opened

    [item] = for i <- Inbox.rows(ctx.repo), i.key == fix, do: i
    assert item.reason =~ "lane/b2 reds main abc123def456 at test, tests t1"
    assert item.evidence == "/tmp/prove.log"

    prove!(ctx.root, "red", ["test"])
    assert Main.read(Store.dir(ctx.root))["culprit"]["branch"] == "lane/b2"
    refute fix in pass(ctx).opened

    prove!(ctx.root, "green")
    assert Main.read(Store.dir(ctx.root))["culprit"] == nil
    assert fix in pass(ctx).resolved
  end

  test "no record and a checkout with no git directory find nothing", ctx do
    assert HealthPass.MainRed.findings(ctx.root) == []
    assert HealthPass.MainRed.findings(Path.join(ctx.dir, "nowhere")) == []
    assert HealthPass.MainRed.findings(nil) == []
  end
end
