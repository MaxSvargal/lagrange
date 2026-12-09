# protects: deployment/FR-2301, `lagrange-seat-fetch` runs one fetch at a time per seat clone under its bound, sweeps
# old aborted-fetch files first and removes what a failed or bounded fetch left; the entry fetches into a seat clone only
# through it
defmodule LagrangeHost.LagrangeSeatFetchTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @files Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files")
  @helper Path.join(@files, "lagrange-seat-fetch")

  @git_env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@t"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@t"}
  ]

  # A git in front of the real one: a fetch logs its start and end to STUB_LOG, with STUB_FETCH=hang it writes a
  # tmp_pack_ file and sleeps, with STUB_FETCH=slow it sleeps 1 s before the real fetch.
  @stub ~S"""
  #!/bin/sh
  for a; do [ "$a" = fetch ] && fetch=1; done
  [ -n "$fetch" ] || exec "$REAL_GIT" "$@"
  echo "start $$" >> "$STUB_LOG"
  case "$STUB_FETCH" in
    hang) : > "$STUB_CLONE/.git/objects/pack/tmp_pack_hung"; sleep 30 ;;
    slow) sleep 1 ;;
  esac
  "$REAL_GIT" "$@"
  s=$?
  echo "end $$" >> "$STUB_LOG"
  exit $s
  """

  setup %{tmp_dir: dir} do
    mirror = Path.join(dir, "mirror.git")
    seed = Path.join(dir, "seed")
    git(dir, ~w(init -q --bare --initial-branch=main #{mirror}))
    git(dir, ~w(init -q --initial-branch=main #{seed}))
    File.write!(Path.join(seed, "a.txt"), "a\n")
    git(seed, ~w(add -A))
    git(seed, ~w(commit -q -m a))
    git(seed, ["push", "-q", mirror, "main"])
    clone = Path.join(dir, "clone")
    git(dir, ~w(clone -q #{mirror} #{clone}))
    File.write!(Path.join(seed, "b.txt"), "b\n")
    git(seed, ~w(add -A))
    git(seed, ~w(commit -q -m b))
    git(seed, ["push", "-q", mirror, "main"])

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "git"), @stub)
    File.chmod!(Path.join(bin, "git"), 0o755)
    log = Path.join(dir, "log")
    File.write!(log, "")

    env =
      @git_env ++
        [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"REAL_GIT", System.find_executable("git")},
          {"STUB_LOG", log},
          {"STUB_CLONE", clone}
        ]

    {:ok, clone: clone, env: env, log: log}
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    out
  end

  defp fetch(ctx, args, extra \\ []) do
    System.cmd(@helper, args, env: ctx.env ++ extra, stderr_to_stdout: true)
  end

  defp tmp_packs(clone), do: Path.wildcard(Path.join(clone, ".git/objects/pack/tmp_pack_*"))

  defp aged!(clone, name, seconds_old) do
    path = Path.join([clone, ".git/objects/pack", name])
    File.write!(path, "g")
    File.touch!(path, System.os_time(:second) - seconds_old)
    path
  end

  @tag scenario: "deployment/FR-2301/S1"
  @tag :flock
  test "a fetch stopped at its bound leaves nothing", ctx do
    {out, status} =
      fetch(ctx, [ctx.clone, "-q", "origin"], [
        {"STUB_FETCH", "hang"},
        {"LANE_GATE_FETCH_S", "1"}
      ])

    assert status == 124, out
    assert out =~ "met its bound of 1 s"
    assert tmp_packs(ctx.clone) == []
  end

  @tag scenario: "deployment/FR-2301/S2"
  @tag :flock
  test "old garbage goes before the fetch and a young file stays", ctx do
    old = aged!(ctx.clone, "tmp_pack_old", 7 * 3600)
    young = aged!(ctx.clone, "tmp_pack_young", 60)

    assert {_, 0} = fetch(ctx, [ctx.clone, "-q", "origin"])

    refute File.exists?(old)
    assert File.exists?(young)
    assert git(ctx.clone, ~w(log -1 --format=%s origin/main)) == "b\n"
  end

  @tag scenario: "deployment/FR-2301/S3"
  @tag :flock
  test "two fetches of one clone never overlap and a no-wait call is refused while one runs",
       ctx do
    slow = [{"STUB_FETCH", "slow"}]
    first = Task.async(fn -> fetch(ctx, [ctx.clone, "-q", "origin"], slow) end)
    second = Task.async(fn -> fetch(ctx, [ctx.clone, "-q", "origin"], slow) end)

    LagrangeTestKit.Within.until(fn -> File.read!(ctx.log) =~ "start" end,
      timeout: 10_000,
      label: "the first fetch's start"
    )

    assert {_, 75} = fetch(ctx, ["--no-wait", ctx.clone, "-q", "origin"])

    assert {_, 0} = Task.await(first, 30_000)
    assert {_, 0} = Task.await(second, 30_000)

    kinds =
      ctx.log |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&hd(String.split(&1)))

    assert kinds == ["start", "end", "start", "end"]
  end

  @tag scenario: "deployment/FR-2301/S4"
  test "the entry fetches into a seat clone only through the helper" do
    entry = File.read!(Path.join(@files, "lagrange-lane-gate"))

    refute entry =~ ~r/timeout \d+ git fetch/

    raw =
      for line <- String.split(entry, "\n"),
          not String.starts_with?(String.trim_leading(line), "#"),
          line =~ ~r/git (-C \S+ )?fetch/,
          do: line

    assert raw == []
  end
end
