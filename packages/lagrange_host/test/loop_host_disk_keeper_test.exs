defmodule LagrangeHost.LoopHostDiskKeeperTest do
  # protects: deployment/FR-1682 the hourly disk keeper empties the apt cache,
  # prunes the build cache and dangling images of every container engine, skips a
  # socket no engine answers, removes old core dumps and old logs and keeps new
  # ones, prints the MiB each step deleted, takes a path that vanishes mid-walk as
  # no failure, goes on past a failed step, and the loop_host role installs it with an
  # hourly timer; no /tmp sweep removes a mix lock dir or an entry a live process
  # holds; deployment/FR-2300 the log pass stays within three levels and out of
  # checkouts and build trees; coding-loop/FR-1908 the health service passes the
  # role's disk floor; deployment/FR-9183 under the floor a pass reclaims dead
  # worktrees, quiet build caches, aborted git writes and stale mix scratch, and
  # fails while still under it, and walks no checkout, seat or database cluster;
  # coding-loop/FR-10191 it keeps a deps cache a build link points into;
  # deployment/FR-9393 a pass ends at its wall inside a large entry or log directory, the next
  # one goes on from there, after a kill too, and no test keeps state in the host's directory;
  # deployment/FR-9183 an ended lane's build caches go at the next pass, those of a running,
  # held or unfinished lane and the commits of any stay.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @moduletag :flock
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @keeper Path.join(@role, "files/lagrange-disk-keeper")

  @bins %{
    "apt-get" => ~S|#!/bin/sh
echo "apt-get $*" >> "$STUB_LOG"
|,
    "docker" => ~S|#!/bin/sh
echo "docker $* on $DOCKER_HOST" >> "$STUB_LOG"
if [ "$1" = info ]; then
  [ -n "$STUB_DOCKER_DEAD" ] && [ "$DOCKER_HOST" = "unix://$LAGRANGE_DISK_KEEPER_RUN/docker.sock" ] && exit 1
  exit 0
fi
[ -n "$STUB_DOCKER_FAILS" ] && exit 1
if [ "$1" = builder ]; then printf 'Total:\t1.5MB\n'; else echo 'Total reclaimed space: 1.2MB'; fi
|,
    "df" => ~S|#!/bin/sh
echo "Filesystem 1M-blocks Used Available Capacity Mounted"
echo "/dev/x 1000 900 100 90% /"
|
  }

  defp days_ago(path, days) do
    stamp = DateTime.utc_now() |> DateTime.add(-days * 86_400) |> Calendar.strftime("%Y%m%d%H%M")
    {_, 0} = System.cmd("touch", ["-t", stamp, path])
  end

  defp file!(dir, name, days) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "x")
    days_ago(path, days)
    path
  end

  # A run directory with the system engine's socket and one rootless one; a unix
  # socket path must stay short, so it lives under the host's temp dir.
  defp run_dir! do
    run = Path.join(System.tmp_dir!(), "dk#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(run, "user/1000"))
    on_exit(fn -> File.rm_rf!(run) end)

    for sock <- [Path.join(run, "docker.sock"), Path.join(run, "user/1000/docker.sock")] do
      {:ok, _} = :gen_tcp.listen(0, [:binary, ifaddr: {:local, String.to_charlist(sock)}])
    end

    run
  end

  defp bins!(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    bin
  end

  # A live process whose cwd is `path`, ended when the test ends.
  defp hold!(path) do
    port =
      Port.open({:spawn_executable, System.find_executable("sleep")}, [
        :binary,
        cd: path,
        args: ["300"]
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", [to_string(pid)]) end)
  end

  defp keep!(dir, env \\ [], args \\ [], pid \\ nil) do
    bin = bins!(dir)

    log = Path.join(dir, "log")
    File.touch!(log)
    cores = Path.join(dir, "cores")
    File.mkdir_p!(cores)

    {command, first} =
      if pid, do: {"sh", ["-c", ~S(echo $$ > "$0"; exec "$@"), pid, @keeper]}, else: {@keeper, []}

    System.cmd(
      command,
      first ++ ["--logs", Path.join(dir, "logs"), "--logs", Path.join(dir, "missing")] ++ args,
      env:
        [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"STUB_LOG", log},
          {"LAGRANGE_DISK_KEEPER_RUN", run_dir!()},
          {"LAGRANGE_DISK_KEEPER_CORES", cores},
          {"LAGRANGE_DISK_KEEPER_STATE", Path.join(dir, "state")},
          {"LAGRANGE_WALK_LOCK", Path.join(dir, "walk.lock")}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  @tag scenario: "deployment/FR-1682/S1"
  test "one pass empties the apt cache, prunes each engine, and drops old cores and logs only",
       %{tmp_dir: dir} do
    old_log = file!(dir, "logs/a/old.log", 20)
    File.write!(old_log, :binary.copy("x", 3 * 1_048_576 + 1))
    days_ago(old_log, 20)
    new_log = file!(dir, "logs/new.log", 2)
    old_text = file!(dir, "logs/old.md", 20)
    old_core = file!(dir, "cores/core.1", 5)
    new_core = file!(dir, "cores/core.2", 1)

    {out, 0} = keep!(dir)

    refute File.exists?(old_log)
    refute File.exists?(old_core)
    for kept <- [new_log, old_text, new_core], do: assert(File.exists?(kept), kept)

    log = File.read!(Path.join(dir, "log"))
    assert log =~ "apt-get clean"
    assert log =~ ~r|docker builder prune --force on unix://\S+/docker.sock\n|
    assert log =~ ~r|docker image prune --force on unix://\S+/user/1000/docker.sock\n|
    assert length(Regex.scan(~r/docker builder prune/, log)) == 2
    refute log =~ ~r/volume|container|--all/

    for step <- ["apt cache", "core dumps in"],
        do: assert(out =~ ~r/freed \d+ MiB: #{Regex.escape(step)}/, out)

    assert out =~ "freed 3 MiB: logs in #{dir}/logs\n", out
    assert length(Regex.scan(~r/freed 2 MiB: container cache of /, out)) == 2, out

    assert out =~ "free 100 MiB of 1000 MiB on /"
  end

  @tag scenario: "deployment/FR-1682/S2"
  test "a failed step is a journal warning, the others still run, and the pass exits 1",
       %{tmp_dir: dir} do
    old_log = file!(dir, "logs/old.log", 20)

    {out, 1} = keep!(dir, [{"STUB_DOCKER_FAILS", "1"}])

    assert out =~ ~r/<4>lagrange-disk-keeper: container cache of \S+ failed/
    refute File.exists?(old_log)
    refute File.read!(Path.join(dir, "log")) =~ "image prune"
  end

  @tag scenario: "deployment/FR-1682/S7"
  @tag timeout: 300_000
  test "directories removed while the keeper walks are no failure and nothing it frees is negative",
       %{tmp_dir: dir} do
    churn = Path.join(dir, "lanes")
    old_log = file!(dir, "logs/old.log", 20)
    for i <- 1..200, do: file!(churn, "w#{i}/deep/new.log", 1)

    stop = :atomics.new(1, [])
    churner = Task.async(fn -> churn!(churn, stop, 0) end)
    {out, status} = keep!(dir, [], List.flatten(List.duplicate(["--logs", churn], 200)))
    :atomics.put(stop, 1, 1)
    assert Task.await(churner, 10_000) > 0

    assert status == 0, out
    refute out =~ "lagrange-disk-keeper:", out
    refute out =~ "No such file", out
    refute out =~ "freed -", out
    refute File.exists?(old_log)
  end

  # Removes and recreates the walked worktrees until told to stop, at most 100_000 rounds.
  defp churn!(root, stop, n) do
    if n < 100_000 and :atomics.get(stop, 1) == 0 do
      w = Path.join(root, "w#{rem(n, 200) + 1}")
      File.rm_rf!(w)
      File.mkdir_p!(Path.join(w, "deep/deeper"))
      churn!(root, stop, n + 1)
    else
      n
    end
  end

  @tag scenario: "deployment/FR-2300/S1"
  test "the log pass removes old logs near the top and never walks a checkout or a build tree",
       %{tmp_dir: dir} do
    lanes = Path.join(dir, "logs")
    gone = for f <- ["old.log", "tmp/lane/old.log", "x/y/old.log"], do: file!(lanes, f, 20)

    kept =
      for f <- [
            "wt/old.log",
            "wt/a/old.log",
            "wt/deps/x/old.log",
            "wt/a/b/c/d/e/old.log",
            "x/y/z/old.log",
            "x/y/z/w/old.log",
            "x/node_modules/old.log",
            "x/_build/old.log",
            "x/deps/old.log"
          ],
          do: file!(lanes, f, 20)

    new_log = file!(lanes, "new.log", 1)
    File.write!(Path.join(lanes, "wt/.git"), "gitdir: /elsewhere\n")
    locked = Path.join(lanes, "wt/locked")
    File.mkdir_p!(locked)
    File.chmod!(locked, 0)
    on_exit(fn -> File.chmod(locked, 0o755) end)

    {out, 0} = keep!(dir)

    refute out =~ "lagrange-disk-keeper:", out
    refute out =~ "Permission denied", out
    for f <- gone, do: refute(File.exists?(f), f)
    for f <- [new_log | kept], do: assert(File.exists?(f), f)
  end

  @tag scenario: "deployment/FR-1682/S6"
  test "a socket no engine answers is skipped, not a failure, and a live engine is still pruned",
       %{tmp_dir: dir} do
    {out, 0} = keep!(dir, [{"STUB_DOCKER_DEAD", "1"}])

    assert out =~ ~r|skipped: no engine at \S+/dk\d+/docker.sock\n|, out
    refute out =~ "lagrange-disk-keeper:", out

    log = File.read!(Path.join(dir, "log"))
    refute log =~ ~r|prune --force on unix://\S+/dk\d+/docker.sock\n|
    assert log =~ ~r|docker image prune --force on unix://\S+/user/1000/docker.sock\n|
  end

  @tag scenario: "deployment/FR-1682/S4"
  @tag :systemd_tmpfiles
  test "a held mix lock dir and an entry a live process holds survive the age rule of /tmp",
       %{tmp_dir: dir} do
    tmp = Path.join(dir, "t")
    lock = file!(tmp, "mix_lock_user1001/abc/lock_0", 5)
    held = file!(tmp, "held-x/f", 5)
    gone = file!(tmp, "old-y/f", 5)

    for d <- ["mix_lock_user1001/abc", "mix_lock_user1001", "held-x", "old-y"],
        do: days_ago(Path.join(tmp, d), 5)

    hold!(Path.join(tmp, "held-x"))
    conf = Path.join(dir, "held/lagrange-held-tmp.conf")

    {out, 0} = keep!(dir, [{"LAGRANGE_DISK_KEEPER_TMP", tmp}], ["--held", conf])
    assert File.read!(conf) == "x #{tmp}/held-x\n", out

    keep = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))
    keep = keep["lagrange_loop_scratch_tmp_keep"]
    lines = for k <- keep, do: "x " <> String.replace_prefix(k, "/tmp", tmp)
    rules = Path.join(dir, "tmp.conf")
    File.write!(rules, Enum.join(["d #{tmp} - - - m:3d" | lines], "\n") <> "\n")

    {out, 0} = System.cmd("systemd-tmpfiles", ["--clean", rules, conf], stderr_to_stdout: true)

    assert File.exists?(lock), out
    assert File.exists?(held), out
    refute File.exists?(gone), out
  end

  @tag scenario: "deployment/FR-1682/S5"
  test "the scratch sweep keeps an old entry of its own a live process holds", %{tmp_dir: dir} do
    bin = bins!(dir)
    tmp = Path.join(dir, "t")
    home = Path.join(dir, "home")
    File.mkdir_p!(home)
    held = Path.join(tmp, "gl-held")
    old = Path.join(tmp, "gl-old")

    for d <- [held, old] do
      File.mkdir_p!(d)
      days_ago(d, 2)
    end

    hold!(held)

    {out, 0} =
      System.cmd(Path.join(@role, "files/lagrange-scratch"), ["--age-minutes", "1440"],
        env: [
          {"HOME", home},
          {"LAGRANGE_SCRATCH_TMP", tmp},
          {"STUB_LOG", Path.join(dir, "log")},
          {"PATH", bin <> ":" <> System.get_env("PATH")}
        ],
        stderr_to_stdout: true
      )

    assert File.dir?(held), out
    refute File.exists?(old), out
  end

  # Every file and directory under `path` set `days` old.
  defp age!(path, days) do
    stamp = DateTime.utc_now() |> DateTime.add(-days * 86_400) |> Calendar.strftime("%Y%m%d%H%M")
    {_, 0} = System.cmd("find", [path, "-exec", "touch", "-h", "-t", stamp, "{}", "+"])
  end

  # A home and a /tmp under the floor's reach: what the reclaim removes and what it keeps.
  defp reclaim_tree!(dir) do
    home = Path.join(dir, "home/u")
    tmp = Path.join(dir, "t")

    gone =
      for f <- [
            "proj/_build/dev/x.beam",
            "proj/deps/d/mix.exs",
            "lanes/dead/lib/a.ex",
            "lanes/dead/.git",
            "repo/.git/objects/pack/tmp_pack_ab",
            ".cache/lagrange-mix/r/deps-old/d/x"
          ],
          do: file!(home, f, 0)

    kept =
      for f <- [
            "proj/mix.exs",
            "proj/lib/a.ex",
            "fresh/mix.exs",
            "fresh/_build/x.beam",
            "held/mix.exs",
            "held/_build/x.beam",
            "nomix/_build/x",
            "loops/_loop/warm/abc/mix.exs",
            "loops/_loop/warm/abc/deps/x",
            ".hidden/p/mix.exs",
            ".hidden/p/_build/x",
            "lanes/nest/.git",
            "lanes/nest/sim/.git/HEAD",
            "lanes/young/.git",
            "lanes/live/.git",
            "gitdirs/live/HEAD",
            "repo/.git/objects/pack/pack-1.pack"
          ],
          do: file!(home, f, 0)

    for wt <- ["dead", "nest", "young"],
        do: File.write!(Path.join(home, "lanes/#{wt}/.git"), "gitdir: #{home}/gone/#{wt}\n")

    File.write!(Path.join(home, "lanes/live/.git"), "gitdir: ../../gitdirs/live\n")
    File.touch!(Path.join(home, ".cache/lagrange-mix/r/deps-old.lock"))
    old_tmp = file!(tmp, "lagrange-mix.old/index", 0)
    new_tmp = file!(tmp, "lagrange-mix.new/index", 0)

    age!(Path.join(dir, "home"), 10)
    age!(tmp, 5)
    age!(Path.join(home, "lanes/young"), 3)

    for f <- ["fresh/_build/x.beam", "repo/.git/objects/pack/tmp_pack_new"],
        do: file!(home, f, 0)

    file!(tmp, "lagrange-mix.new/index", 0)
    hold!(Path.join(home, "held"))

    gone =
      Enum.map(gone, fn f ->
        if String.contains?(f, ["/_build/", "/deps/d/"]),
          do: Regex.replace(~r{/(_build|deps)/.*}, f, "/\\1"),
          else: f
      end)

    {home, tmp, [Path.join(home, "lanes/dead"), old_tmp | gone],
     [new_tmp, Path.join(home, "repo/.git/objects/pack/tmp_pack_new") | kept]}
  end

  @tag scenario: "deployment/FR-9183/S1"
  test "under the floor the keeper reclaims dead worktrees, quiet build caches, aborted git writes and stale mix scratch, then alerts",
       %{tmp_dir: dir} do
    {home, tmp, gone, kept} = reclaim_tree!(dir)

    {out, 1} =
      keep!(dir, [{"LAGRANGE_DISK_KEEPER_TMP", tmp}], ["--floor", "25", "--home", home])

    for f <- gone, do: refute(File.exists?(f), "#{f} remains\n#{out}")
    for f <- kept, do: assert(File.exists?(f), "#{f} is gone\n#{out}")
    assert out =~ ~r/freed \d+ MiB: reclaim in #{Regex.escape(home)}\n/, out
    assert out =~ "removed #{home}/lanes/dead\n", out
    assert out =~ "<3>lagrange-disk-keeper: free 10% of /, under the floor of 25%\n", out
    refute out =~ "lagrange-disk-keeper: reclaim", out
  end

  # RESHER slots on 178 on 2026-12-19: the pass removed a deps cache that 33 to 99 build links of each slot named.
  @tag scenario: "coding-loop/FR-10191/S1"
  test "under the floor a quiet deps cache a _build link points into is kept", %{tmp_dir: dir} do
    home = Path.join(dir, "home/u")
    tmp = Path.join(dir, "t")
    File.mkdir_p!(tmp)
    linked = Path.join(home, ".cache/lagrange-mix/r/deps-linked")
    loose = Path.join(home, ".cache/lagrange-mix/r/deps-loose")
    file!(linked, "deps/d/priv/x", 0)
    file!(loose, "deps/d/priv/x", 0)
    link = Path.join(home, "slots/1/_build/test/lib/d/priv")
    File.mkdir_p!(Path.dirname(link))
    File.ln_s!(Path.join(linked, "deps/d/priv"), link)
    age!(Path.join(dir, "home"), 10)

    {out, _} = keep!(dir, [{"LAGRANGE_DISK_KEEPER_TMP", tmp}], ["--floor", "25", "--home", home])

    assert File.exists?(Path.join(link, "x")), out
    refute File.exists?(loose), out
  end

  # Seats of 130 and 178 on 2026-12-27: Mix links relative to the build, the pass read absolute links only, and 141
  # dead links on 130 failed each cold compile of the seat.
  @tag scenario: "coding-loop/FR-10191/S1"
  test "under the floor a deps cache a relative _build link points into is kept", %{tmp_dir: dir} do
    home = Path.join(dir, "home/u")
    tmp = Path.join(dir, "t")
    File.mkdir_p!(tmp)
    file!(home, ".cache/lagrange-mix/r/deps-linked/deps/d/include/x", 0)
    loose = file!(home, ".cache/lagrange-mix/r/deps-loose/deps/d/include/x", 0)
    link = Path.join(home, "lane-gate/s/_build/test/lib/d/include")
    File.mkdir_p!(Path.dirname(link))

    File.ln_s!(
      "../../../../../../.cache/lagrange-mix/r/deps-linked/deps/d/include",
      link
    )

    age!(Path.join(dir, "home"), 10)

    {out, _} = keep!(dir, [{"LAGRANGE_DISK_KEEPER_TMP", tmp}], ["--floor", "25", "--home", home])

    assert File.exists?(Path.join(link, "x")), out
    refute File.exists?(loose), out
  end

  @tag scenario: "deployment/FR-9183/S3"
  test "the reclaim walks no checkout, seat, worktree or database cluster, only their build caches",
       %{tmp_dir: dir} do
    home = Path.join(dir, "home/u")
    tmp = Path.join(dir, "t")
    File.mkdir_p!(tmp)
    checkouts = ["loops/repo", "lane-gate/demo-1", "lanes/live"]
    for c <- ["loops/repo", "lane-gate/demo-1"], do: file!(home, "#{c}/.git/HEAD", 0)
    file!(home, "lanes/live/.git", 0)
    File.write!(Path.join(home, "lanes/live/.git"), "gitdir: #{home}/loops/repo/.git\n")
    file!(home, "pg/PG_VERSION", 0)
    dead = Path.dirname(file!(home, "loops/repo/.claude/worktrees/w/.git", 0))
    File.write!(Path.join(dead, ".git"), "gitdir: #{home}/gone\n")

    deep = for d <- ["pg/base" | Enum.map(checkouts, &"#{&1}/a/b/c")], do: Path.join(home, d)
    near = for c <- checkouts, p <- ["", "packages/p"], do: Path.join([home, c, p])

    for d <- deep ++ near do
      file!(d, "mix.exs", 0)
      file!(d, "_build/dev/x", 0)
    end

    age!(Path.join(dir, "home"), 10)

    {out, _} = keep!(dir, [{"LAGRANGE_DISK_KEEPER_TMP", tmp}], ["--floor", "25", "--home", home])

    for d <- deep,
        do: assert(File.exists?(Path.join(d, "_build/dev/x")), "#{d} was walked\n#{out}")

    for d <- near,
        do: refute(File.exists?(Path.join(d, "_build")), "#{d} keeps its cache\n#{out}")

    refute File.exists?(dead), out
    assert File.exists?(Path.join(home, "lanes/live/mix.exs")), out
  end

  @tag scenario: "deployment/FR-9183/S4"
  test "every pass removes an ended lane's build caches, however new, and nothing of another lane",
       %{tmp_dir: dir} do
    lanes = Path.join(System.tmp_dir!(), "dkl#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(lanes) end)
    reports = Path.join(dir, "reports")
    cgroups = Path.join(dir, "cgroup")

    markers = %{
      "done" => "done-READY aaa\ndone-DONE bbb\ntext after it",
      "landed" => "landed-DONE aaa\nlanded-LANDED aaa",
      "held" => "held-DONE aaa",
      "unit" => "unit-DONE aaa",
      "bundle" => "bundle-DONE aaa",
      "ready" => "ready-READY aaa",
      "again" => "again-DONE aaa\nagain-RELAUNCHED pass 2",
      "refused" => "refused-DONE aaa\nrefused-LAND-REFUSED red",
      "other" => "done-DONE aaa"
    }

    for {name, text} <- markers do
      file!(reports, "#{name}.report", 0)
      File.write!(Path.join(reports, "#{name}.report"), text <> "\n")

      for f <-
            ~w(.git mix.exs lib/a.ex _build/x.beam packages/p/mix.exs packages/p/_build/x.beam packages/p/deps/d/x),
          do: file!(lanes, "demo/lanes/#{name}/#{f}", 0)

      File.ln_s!(reports, Path.join(lanes, "demo/lanes/#{name}/deps"))
    end

    file!(lanes, "demo/lanes/noreport/mix.exs", 0)
    file!(lanes, "demo/lanes/noreport/_build/x.beam", 0)
    bundle = file!(lanes, "demo/lanes/bundle/_build/bundle.bundle", 0)
    File.mkdir_p!(Path.join(cgroups, "user.slice/lane-unit.service"))
    hold!(Path.join(lanes, "demo/lanes/held/lib"))

    {out, 0} =
      keep!(dir, [{"LAGRANGE_DISK_KEEPER_CGROUPS", cgroups}], [
        "--lanes",
        lanes,
        "--lane-reports",
        reports
      ])

    caches = ~w(_build packages/p/_build packages/p/deps)
    at = fn name, f -> Path.join([lanes, "demo/lanes", name, f]) end

    for name <- ~w(done landed), f <- caches, do: refute(File.exists?(at.(name, f)), out)

    for name <- Map.keys(markers),
        f <- ~w(.git mix.exs lib/a.ex deps packages/p/mix.exs),
        do: assert(File.exists?(at.(name, f)), "#{name}/#{f}\n#{out}")

    for name <- ~w(held unit ready again refused other),
        f <- caches,
        do: assert(File.exists?(at.(name, f)), "#{name}/#{f}\n#{out}")

    assert File.exists?(bundle), out
    assert File.exists?(at.("noreport", "_build/x.beam")), out
    assert File.exists?(Path.join(reports, "done.report")), out
    assert out =~ ~r/freed \d+ MiB: ended lanes in /, out
  end

  @tag scenario: "deployment/FR-9183/S2"
  test "at or over the floor the keeper reclaims nothing and exits 0", %{tmp_dir: dir} do
    {home, tmp, gone, kept} = reclaim_tree!(dir)

    {out, 0} = keep!(dir, [{"LAGRANGE_DISK_KEEPER_TMP", tmp}], ["--floor", "10", "--home", home])

    for f <- gone ++ kept, do: assert(File.exists?(f), "#{f} is gone\n#{out}")
    refute out =~ "reclaim in", out
    refute out =~ "<3>", out
  end

  @tag scenario: "deployment/FR-9393/S4"
  test "a pass waits for the host's walk lock and exits 75 when another walk still holds it", %{
    tmp_dir: dir
  } do
    lock = Path.join(dir, "walk.lock")

    port =
      Port.open({:spawn_executable, System.find_executable("flock")}, [
        :binary,
        args: [lock, "sleep", "300"]
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", [to_string(pid)]) end)
    Process.sleep(500)

    {out, 75} =
      keep!(dir, [{"LAGRANGE_WALK_LOCK", lock}, {"LAGRANGE_WALK_LOCK_WAIT", "1"}])

    assert out =~ "pass skipped", out
    refute out =~ "freed", out
  end

  @tag scenario: "deployment/FR-9393/S5"
  test "a reclaim past its wall stops after one unit and the next pass starts where it stopped",
       %{
         tmp_dir: dir
       } do
    {home, tmp, gone, kept} = reclaim_tree!(dir)

    env = [
      {"LAGRANGE_DISK_KEEPER_TMP", tmp},
      {"LAGRANGE_DISK_KEEPER_WALL", "0"}
    ]

    {out, 1} = keep!(dir, env, ["--floor", "25", "--home", home])
    assert File.exists?(Path.join(home, "proj/_build")), out
    assert File.exists?(Path.join(home, "lanes/dead")), out
    assert Enum.any?(File.ls!(Path.join(dir, "state")), &String.starts_with?(&1, "cursor-")), out

    passes!(dir, env, home)

    for f <- gone, do: refute(File.exists?(f), "#{f} remains")
    for f <- kept, do: assert(File.exists?(f), "#{f} is gone")
  end

  # Passes until the round of `home` is done, at most 150; how many it took.
  defp passes!(dir, env, home) do
    Enum.find(1..150, fn _ ->
      {out, _} = keep!(dir, env, ["--floor", "25", "--home", home])
      refute out =~ "failed", out
      todo(dir, home) == []
    end) || flunk("the round never ended")
  end

  # What is left of the round of `root`.
  defp todo(dir, root) do
    state = Path.join(dir, "state")
    name = root |> String.replace("/", "_") |> String.slice(-200..-1//1)

    ["round" | todo] =
      state |> Path.join("cursor-" <> name) |> File.read!() |> String.split("\0", trim: true)

    Enum.reject(todo, &String.starts_with?(&1, ["build\t", "linked\t"]))
  end

  # One entry of a home with `n` repositories; `find` in each takes 0.4 s and is logged, and the first
  # look into the one STUB_KILL names ends the pass.
  defp slow_entry!(dir, n) do
    home = Path.join(dir, "home/u")
    repos = for i <- 1..n, do: Path.join(home, "big/r#{String.pad_leading("#{i}", 2, "0")}")

    for repo <- repos do
      file!(repo, ".git/HEAD", 0)
      file!(repo, ".git/objects/pack/tmp_pack_a", 0)
      file!(repo, "mix.exs", 0)
      file!(repo, "_build/dev/x", 0)
    end

    age!(Path.join(dir, "home"), 10)
    File.mkdir_p!(Path.join(dir, "t"))
    bin = bins!(dir)

    File.write!(Path.join(bin, "find"), ~S"""
    #!/bin/sh
    case "$1" in
      */.git/objects)
        echo "$1" >> "$STUB_FIND"
        sleep 0.4
        case "$1" in
          */"$STUB_KILL"/.git/objects)
            if [ ! -e "$STUB_FIND.killed" ]; then
              touch "$STUB_FIND.killed"
              kill -KILL "$(cat "$STUB_FIND.pid")"
            fi ;;
        esac ;;
    esac
    exec /usr/bin/find "$@"
    """)

    File.chmod!(Path.join(bin, "find"), 0o755)

    env = [
      {"LAGRANGE_DISK_KEEPER_TMP", Path.join(dir, "t")},
      {"STUB_FIND", Path.join(dir, "finds")},
      {"STUB_KILL", "none"}
    ]

    {home, repos, env}
  end

  defp finds(dir), do: dir |> Path.join("finds") |> File.read!() |> String.split("\n", trim: true)

  test "an entry larger than the wall ends each pass in time and is done after several", %{
    tmp_dir: dir
  } do
    {home, repos, env} = slow_entry!(dir, 40)
    linked = file!(home, ".cache/lagrange-mix/r/deps-linked/deps/d/priv/x", 0)
    loose = file!(home, ".cache/lagrange-mix/r/deps-loose/deps/d/priv/x", 0)
    link = file!(home, "aaa/_build/lib/d", 0) |> Path.dirname() |> Path.join("priv")
    File.ln_s!(Path.dirname(linked), link)
    age!(Path.join(dir, "home"), 10)
    env = [{"LAGRANGE_DISK_KEEPER_WALL", "3"} | env]

    {micros, {out, 1}} =
      :timer.tc(fn -> keep!(dir, env, ["--floor", "25", "--home", home]) end)

    assert micros < 12_000_000, out
    assert length(finds(dir)) < 40, out
    assert todo(dir, home) != []
    assert File.exists?(loose), "a deps cache went before the round was done\n#{out}"

    assert passes!(dir, env, home) > 1
    assert Enum.sort(finds(dir)) == for(r <- repos, do: Path.join(r, ".git/objects"))
    for r <- repos, do: refute(File.exists?(Path.join(r, "_build")), r)
    for r <- repos, do: refute(File.exists?(Path.join(r, ".git/objects/pack/tmp_pack_a")), r)
    for r <- repos, do: assert(File.exists?(Path.join(r, "mix.exs")), r)
    assert File.exists?(linked)
    refute File.exists?(loose)
  end

  test "a pass killed inside an entry goes on from its place", %{tmp_dir: dir} do
    {home, repos, env} = slow_entry!(dir, 12)
    args = ["--floor", "25", "--home", home]
    pid = Path.join(dir, "finds.pid")

    {out, status} =
      keep!(dir, List.keystore(env, "STUB_KILL", 0, {"STUB_KILL", "r12"}), args, pid)

    assert status not in [0, 1], out
    before = finds(dir)
    assert List.last(before) =~ "/r12/"

    {out, 1} = keep!(dir, env, args)
    again = finds(dir) -- before
    assert Enum.count(finds(dir), &(&1 =~ "/r01/")) == 1, out
    assert length(again) <= 3, out
    for r <- repos, do: refute(File.exists?(Path.join(r, "_build")), r)
  end

  test "the log step ends at its share of the wall and later passes finish it", %{tmp_dir: dir} do
    logs = for i <- 1..5, do: file!(dir, "logs/d#{i}/old.log", 20)
    env = [{"LAGRANGE_DISK_KEEPER_WALL", "0"}]

    {out, 0} = keep!(dir, env)
    assert Enum.all?(logs, &File.exists?/1), out
    for _ <- 1..14, do: keep!(dir, env)
    for log <- logs, do: refute(File.exists?(log), log)
  end

  test "a pass that is not root's keeps no state in the host's directory", %{tmp_dir: dir} do
    {_, 0} = keep!(dir, [{"LAGRANGE_DISK_KEEPER_STATE", nil}])

    refute Enum.any?(
             Path.wildcard("/var/lib/lagrange/disk-keeper/cursor-*"),
             &(&1 =~ Path.basename(dir))
           )
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-1682/S3"
  test "the role installs the keeper, its service and its hourly timer, and the health floor",
       %{tmp_dir: dir} do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    keeper = Path.join(dir, "bin/lagrange-disk-keeper")
    File.mkdir_p!(Path.dirname(keeper))

    {out, 0} =
      play(
        dir,
        %{
          "lagrange_disk_keeper" => keeper,
          "lagrange_disk_keeper_units" => units,
          "lagrange_disk_keeper_file_owner" => user(),
          "lagrange_disk_keeper_start" => false,
          "lagrange_loop_scratch_accounts" => ["dev1", "dev2"],
          "lagrange_loop_owner" => %{"name" => "dev1", "lane_reports" => "~/reports"}
        },
        ["disk_keeper.yml"],
        []
      )

    assert File.stat!(keeper).mode |> Bitwise.band(0o111) != 0, out
    service = File.read!(Path.join(units, "lagrange-disk-keeper.service"))

    assert service =~
             "ExecStart=#{keeper} --path / --core-days 3 --log-days 14 " <>
               "--held /run/tmpfiles.d/lagrange-held-tmp.conf " <>
               "--logs /home/dev1/loops/logs --logs /home/dev2/loops/logs " <>
               "--logs /home/dev1/orch --logs /home/dev2/orch " <>
               "--logs /home/dev1/lanes --logs /home/dev2/lanes " <>
               "--lanes /home/dev1/loops/_loop/worktrees --lane-reports /home/dev1/reports " <>
               "--floor 25 --quiet-days 2 --dead-days 7 --home /home/dev1 --home /home/dev2\n"

    timer = File.read!(Path.join(units, "lagrange-disk-keeper.timer"))
    assert timer =~ "OnCalendar=*-*-* *:15:00\n"
    assert timer =~ "Persistent=true\n"

    health = File.read!(Path.join(@role, "templates/lagrange-health.service.j2"))
    assert health =~ "--disk-floor {{ lagrange_health_disk_floor }} --seat-max-gb"
    assert File.read!(Path.join(@role, "defaults/main.yml")) =~ "lagrange_health_disk_floor: 20\n"
  end
end
