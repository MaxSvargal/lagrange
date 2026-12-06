defmodule Lagrange.Loop.WorktreeSweepTest do
  # protects: deployment/FR-1622 the sweep drops only the _build and deps of a
  # worktree quiet for 3 h with no process or live run inside, never its source,
  # a base clone or the train queue; coding-loop/FR-1659 the health pass alerts
  # on a path under its disk floor.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, WorktreeSweep}

  @now 1_800_000_000
  @old @now - 4 * 3600

  defp worktree!(root, name, at) do
    dir = Path.join(root, name)
    git = Path.join([root, ".gitdirs", name])
    File.mkdir_p!(git)
    for f <- ["index", "HEAD"], do: File.write!(Path.join(git, f), "x")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "lib/a.ex"), "source")
    File.write!(Path.join(dir, ".git"), "gitdir: #{git}\n")

    for cache <- ["_build", "deps"] do
      File.mkdir_p!(Path.join([dir, cache, "x"]))
      File.write!(Path.join([dir, cache, "x", "f"]), "cache")
    end

    for path <- [
          Path.join(git, "index"),
          Path.join(git, "HEAD"),
          Path.join(dir, "lib"),
          Path.join(dir, ".git"),
          dir
        ],
        do: File.touch!(path, at)

    dir
  end

  defp cached?(dir),
    do: File.exists?(Path.join(dir, "_build")) or File.exists?(Path.join(dir, "deps"))

  @tag scenario: "deployment/FR-1622/S1"
  test "a quiet worktree loses only its _build and deps; a busy, held, recent or kept one keeps them",
       %{dir: dir} do
    root = Path.join(dir, "lanes")
    quiet = worktree!(root, "quiet-1128", @old)
    recent = worktree!(root, "recent-1128", @now - 600)
    busy = worktree!(root, "busy-1128", @old)
    held = worktree!(root, "held-1128", @old)
    base = worktree!(root, "lagrange-base", @old)
    trainq = worktree!(root, "trainq", @old)
    logged = worktree!(root, "logged-1128", @old)
    File.write!(Path.join(root, "logged-1128.log"), "line")
    File.touch!(Path.join(root, "logged-1128.log"), @now - 60)

    result =
      WorktreeSweep.run([root],
        now: @now,
        busy: [Path.join(busy, "lib")],
        held: [held]
      )

    assert result.swept == [quiet]
    refute cached?(quiet)
    assert File.read!(Path.join(quiet, "lib/a.ex")) == "source"
    assert File.exists?(Path.join(quiet, ".git"))

    kept = Map.new(result.kept)
    assert kept[recent] =~ "touched within 3 h"
    assert kept[busy] =~ "process"
    assert kept[held] =~ "live run"
    assert kept[logged] =~ "lane log"
    for d <- [recent, busy, held, base, trainq, logged], do: assert(cached?(d), d)
    refute Map.has_key?(kept, base) or Map.has_key?(kept, trainq)
  end

  @tag scenario: "deployment/FR-1622/S2"
  test "a dry run drops nothing and a linked cache is removed as a link, its target kept",
       %{dir: dir} do
    root = Path.join(dir, "trains")
    wt = worktree!(root, "train70", @old)
    shared = Path.join(dir, "shared_deps")
    File.mkdir_p!(shared)
    File.write!(Path.join(shared, "keep"), "x")
    File.rm_rf!(Path.join(wt, "deps"))
    File.ln_s!(shared, Path.join(wt, "deps"))
    File.touch!(wt, @old)

    assert %{swept: [^wt]} = WorktreeSweep.run([root], now: @now, busy: [], dry_run: true)
    assert cached?(wt)

    assert %{swept: [^wt]} = WorktreeSweep.run([root], now: @now, busy: [])
    refute cached?(wt)
    assert File.read!(Path.join(shared, "keep")) == "x"
  end

  @tag scenario: "deployment/FR-1622/S3"
  test "a tree under REPO/KIND/TREE is swept when quiet and kept when busy; a deeper one is left",
       %{dir: dir} do
    root = Path.join(dir, "worktrees")
    quiet = worktree!(Path.join(root, "lagrange/train"), "t-quiet", @old)
    busy = worktree!(Path.join(root, "lagrange/train"), "t-busy", @old)
    direct = worktree!(root, "direct", @old)
    deep = worktree!(Path.join(root, "a/b/c"), "too-deep", @old)
    queued = worktree!(Path.join(root, "trainq"), "q-1", @old)

    result = WorktreeSweep.run([root], now: @now, busy: [Path.join(busy, "lib")])

    assert Enum.sort(result.swept) == Enum.sort([quiet, direct])
    assert [{^busy, why}] = result.kept
    assert why =~ "process"
    refute cached?(quiet)
    refute cached?(direct)
    assert cached?(busy)
    assert cached?(deep)
    assert cached?(queued)
  end

  @tag scenario: "coding-loop/FR-1659/S1"
  test "the health pass alerts on a path under its disk floor and not on one above it",
       %{dir: dir} do
    df = fn
      "/low" -> {:ok, 3 * 1_048_576 * 1024, 100 * 1_048_576 * 1024}
      "/high" -> {:ok, 50, 100}
      _ -> :error
    end

    findings =
      HealthPass.findings(
        log: Path.join(dir, "none.tsv"),
        units: nil,
        disk: ["/low", "/high", "/gone"],
        df: df
      )

    keys = Enum.map(findings, & &1.key)
    assert "disk:/low" in keys
    refute "disk:/high" in keys or "disk:/gone" in keys
    assert Enum.find(findings, &(&1.key == "disk:/low")).cause =~ "3.0% free"
  end

  @tag scenario: "coding-loop/FR-1908/S1"
  test "the disk floor of the limits moves the alert from 10% to 20% free", %{dir: dir} do
    df = fn "/half" -> {:ok, 15, 100} end

    pass =
      &HealthPass.findings(
        log: Path.join(dir, "none.tsv"),
        units: nil,
        disk: ["/half"],
        df: df,
        limits: &1
      )

    assert [] == for(f <- pass.([]), f.key == "disk:/half", do: f)

    assert [%{cause: cause}] =
             for(f <- pass.(disk_free_percent: 20), f.key == "disk:/half", do: f)

    assert cause =~ "15.0% free"
    assert cause =~ "floor of 20%"
  end
end
