defmodule Lagrange.Storage.Workspace.RepositoryGrowthTest do
  @moduledoc """
  Every write becomes a commit, so this module answers what a year of that
  costs on disk.

  ## Why a rate and not a total

  One of the checkpoint's callers is a debounced watcher, so the commit count
  is not something a person controls, and a repository without a stated
  ceiling is a disk that fills on somebody else's schedule.

  A checkpoint writes four loose objects -- blob, two trees, commit -- about
  16 KiB after block rounding, and git packs nothing below `gc.auto`'s 6700
  loose objects. So the cost is a constant RATE, read twice: over an early
  window and over a late one carrying several times the history. The first
  bounds a checkpoint; the pair catches a checkpoint whose cost grows with the
  history behind it, an O(n) write where O(1) was intended.

  ## Why `gc.auto` still matters here

  `Lagrange.Storage.Repository` pins `GIT_CONFIG_GLOBAL`, `GIT_CONFIG_SYSTEM` and
  `GIT_CONFIG_NOSYSTEM`, so the workspace runs with git's *defaults* and this
  measurement is portable. Nothing here reaches 6700 loose objects, so the
  setting is read directly rather than inferred from a size: turned off, a
  workspace past 6700 keeps every object loose forever, and no size assertion
  this module can afford would notice.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a checkpoint costs bounded disk, and git packing stays enabled

  alias Lagrange.Storage.Author
  alias Lagrange.Storage.TestGitTemplate
  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Workspace.Session

  @agent Author.agent(:coder, "run-8f04")
  @path "lib/app.ex"

  # Two equal windows with a gap between them, so the late one carries four
  # times the history of the early one. Small because the rate is a constant,
  # and a constant needs samples, not a marathon: at ~133ms a checkpoint, these
  # 75 cost about 10s.
  @window 15
  @gap 45

  # 16.23 KiB measured on APFS, 30 KiB on ext4 and overlay, where each object's
  # new fan-out directory takes a block of its own until the 256 exist: at most
  # eight blocks a checkpoint, and the reflog's growth over that. Under a default
  # ACL (the loop host's checkouts carry one) each new fan-out directory takes a
  # second block for the inherited ACL xattr: 44 KiB measured on ext4, twelve
  # blocks at most. What this guards is a checkpoint that started costing
  # megabytes, not one that costs five percent more.
  @bound_kib_per_commit 52

  # ⚠️ A ratio rather than a second absolute bound: both windows run on the
  # same host in the same run, so whatever makes a checkpoint expensive affects
  # both.
  #
  # 1.5 is wide enough that block-rounding cannot reach it and narrow enough
  # that an O(n) write cannot hide -- the late window carries 4x the history,
  # so a cost linear in history lands near 4.0.
  @flat_ratio 1.5

  setup_all {TestGitTemplate, :ensured}
  setup {TestGitTemplate, :install}

  setup do
    root = Path.join(Filesystem.root(), "growth-#{System.unique_integer([:positive])}")
    TestGitTemplate.copy!(root)
    File.mkdir_p!(Path.join(root, "lib"))
    on_exit(fn -> File.rm_rf(root) end)
    %{root: root}
  end

  describe "🔒 8.4 -- what one checkpoint costs on disk" do
    @tag subject: "Lagrange.Storage.Workspace.Session/bounded-constant-function-history-behind"
    test "is a bounded constant, not a function of the history behind it", %{root: root} do
      early = window(root, 1..@window)
      checkpoint(root, 1..@gap)
      late = window(root, 1..@window)

      assert early <= @bound_kib_per_commit, """
      A checkpoint left #{Float.round(early, 1)} KiB behind, over the
      #{@bound_kib_per_commit} KiB this module states.

      Either the commit path started writing something per-commit that it did
      not write before, or git is no longer writing what it used to. Measure it
      -- #{@window} checkpoints, `du -sk` on `.git` before and after -- decide
      whether the new cost is one the platform can carry, and write the new
      reading into `@bound_kib_per_commit` with what moved. Do not raise the
      number to make this green.
      """

      assert late <= early * @flat_ratio, """
      A checkpoint over #{@gap + @window} commits of history cost
      #{Float.round(late, 1)} KiB against #{Float.round(early, 1)} KiB over
      #{@window} -- a factor of #{Float.round(late / early, 2)}, past the
      #{@flat_ratio} this module allows.

      A checkpoint is supposed to cost the same whatever is behind it. Growing
      with the history is the failure the bound above cannot see and the one
      that fills a builder's disk on a long-running workspace: look for
      something on the commit path that reads or rewrites the whole history --
      a log appended in full, a tree walked and re-written, a `git gc` that has
      stopped running.
      """
    end
  end

  describe "🔒 8.4 -- the packing a long history depends on" do
    @tag subject: "Lagrange.Storage.Workspace.Session/disabled-platform-runs-git-under"
    test "is not disabled under the settings the platform runs git with", %{root: root} do
      File.write!(Path.join(root, @path), "defmodule App do\nend\n")
      {:ok, _sha} = Session.checkpoint(root, @agent)

      assert git_config(root, "gc.auto") in [nil, "6700"], """
      `gc.auto` is set to something other than git's default in the workspace
      the platform commits to.

      Set to `0` it turns auto-packing off, and every object every checkpoint
      writes stays loose for the life of the workspace. ⚠️ The rate test above
      would NOT notice: nothing there reaches 6700 loose objects, so it never
      observes a pack whether or not one is possible. This assertion is the only
      thing standing between a workspace that packs and one that does not.
      """
    end
  end

  # The cost of `@window` checkpoints, in KiB each, measured where the
  # repository currently stands.
  defp window(root, range) do
    before = kib(root)
    checkpoint(root, range)
    (kib(root) - before) / Enum.count(range)
  end

  defp checkpoint(root, range) do
    for n <- range do
      File.write!(
        Path.join(root, @path),
        "defmodule App do\n  @rev #{System.unique_integer([:positive])}-#{n}\nend\n"
      )

      {:ok, _sha} = Session.checkpoint(root, @agent)
    end
  end

  # `du` rather than a walk of `.git`: the bound is about disk, and a repository
  # holds sparse files and hard links a byte-sum would count wrongly.
  defp kib(root) do
    {out, 0} = System.cmd("du", ["-sk", Path.join(root, ".git")])

    out
    |> String.split()
    |> hd()
    |> String.to_integer()
  end

  # The same pinning `Repository` runs under, so this reads the configuration a
  # checkpoint sees rather than the one this developer has.
  defp git_config(root, key) do
    case System.cmd("git", ["config", "--get", key],
           cd: root,
           env: [
             {"GIT_CONFIG_GLOBAL", "/dev/null"},
             {"GIT_CONFIG_SYSTEM", "/dev/null"},
             {"GIT_CONFIG_NOSYSTEM", "1"}
           ],
           stderr_to_stdout: true
         ) do
      {value, 0} -> String.trim(value)
      {_, _} -> nil
    end
  end
end
