# protects: the loop_host play installs the prepush helper and writes an account's settings and clone only for a repository marked prepush, `lagrange-prepush` starts one transient user unit per account that fetches, checks out the sha detached, cleans, installs and proves and returns at once, refuses a second concurrent run, and `--wait` returns the recorded code with the failing lines (deployment/FR-256/S1 to S4), every seat clone of every prepush account and the loop checkout keep their recorded passes in one shared group-writable directory per repository, under the names the store setting gives (deployment/FR-263/S1 to S3), and the prepush runs since a SINCE it is given (deployment/FR-295/S1), a run of a branch other than main proves its commit merged with the mirror's main at its start and again on its gate's refresh, ends `stale base` on a conflict, and leaves a branch on main and main itself unmerged (deployment/FR-416/S1 to S4), and a green refreshed run names and publishes its merge, leased on its commit (deployment/FR-417/S1 to S3)
# protects: a prepush unit keeps going past a red unless its settings say 0, which a run started with --keep-going, kept through the queue, or --nightly overrides, and a settings file without the key keeps going too (deployment/FR-257/S2 to S4, testing/FR-1832)
# protects: a declared `lagrange_loop_canary_products` reaches the prepush run as LAGRANGE_CANARY_PRODUCTS, none is set without it, and a value that is not a list of names is refused (deployment/FR-413/S1 to S3)
defmodule LagrangeHost.LoopHostPrepushTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  import Bitwise

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @bins %{
    "fakeq" => ~S|#!/bin/sh
# A fake heavy-run queue: enqueue stores the command for the test to admit.
case "$1" in
  enqueue) shift; while [ $# -gt 0 ] && [ "$1" != -- ]; do shift; done; shift; mkdir -p "$STUB_Q"; printf '%s\n' "$@" > "$STUB_Q/q1.cmd"; echo q1 ;;
  wait) exit 0 ;;
esac
|,
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd) at $(git rev-parse HEAD 2>/dev/null) docker=$DOCKER_HOST keep=$GATEHOUSE_KEEP_GOING mirrors=$LAGRANGE_CANARY_MIRRORS heavy=$GATEHOUSE_HEAVY_RUNS" >> "$STUB_LOG"
if [ -n "$GATEHOUSE_BASE_REFRESH" ]; then echo "refresh-env $GATEHOUSE_BASE_REFRESH" >> "$STUB_LOG"; fi
if [ -n "${LAGRANGE_CANARY_PRODUCTS+x}" ]; then echo "canary-products $LAGRANGE_CANARY_PRODUCTS" >> "$STUB_LOG"; fi
if [ "$1" = lagrange.loop ] && [ -n "$STUB_REHEARSAL" ]; then echo derived > rehearsal.txt; fi
gate=""
case "$1" in prepush) gate=1 ;; gatehouse.run) gate=1 ;; esac
if [ -n "$gate" ] && [ -n "$STUB_MAIN_MOVES" ]; then
  sh "$STUB_MAIN_MOVES" && sh -c "$GATEHOUSE_BASE_REFRESH"
  rc=$?; if [ "$rc" -ne 0 ]; then exit "$rc"; fi
fi
if [ -n "$gate" ]; then echo "base: main at $(git rev-parse -q --verify refs/heads/main)"; fi
if [ "$1" = prepush ] && [ -e "$STUB_MIX_FAIL" ]; then echo "** (Mix) gate refused: boom error"; echo "all fine here"; exit 1; fi
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
    --slice=*) slice=${1#--slice=} ;;
  esac
  shift
done
echo "systemd-run unit=$unit in $(pwd) slice=$slice" >> "$STUB_LOG"
[ -n "$STUB_SLOW" ] && sleep "$STUB_SLOW"
[ -n "$STUB_REGISTER" ] && echo "$unit" >> "$STUB_ACTIVE"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
  is-active) [ -s "$STUB_ACTIVE" ] && grep -qx "$4" "$STUB_ACTIVE" ;;
  stop) [ -f "$STUB_ACTIVE" ] && { grep -vx "$3" "$STUB_ACTIVE" > "$STUB_ACTIVE.new"; mv "$STUB_ACTIVE.new" "$STUB_ACTIVE"; }; exit 0 ;;
esac
|
  }

  @owner %{"name" => "dev1"}
  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]
  @plain [%{"name" => "demo", "branch" => "develop"}]

  defp converge(dir, repos, vars \\ %{}) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_key_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => repos,
        "lagrange_loop_owner" => @owner
      }
      |> Map.merge(vars),
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")}
      ]
    )
  end

  defp helper(dir, args, extra \\ []) do
    System.cmd(Path.join(dir, "bin/lagrange-prepush"), args,
      stderr_to_stdout: true,
      env:
        extra ++
          [
            {"HOME", home(dir)},
            {"GIT_CONFIG_GLOBAL", "/dev/null"},
            {"GIT_CONFIG_SYSTEM", "/dev/null"},
            {"STUB_HOMES", Path.join(dir, "homes")},
            {"STUB_LOG", Path.join(dir, "log")},
            {"STUB_ACTIVE", Path.join(dir, "active")},
            {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
            {"LAGRANGE_PREPUSH_POLL", "0.1"},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
          ]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp settings(dir), do: Path.join(home(dir), ".config/lagrange/prepush.env")

  defp clone(dir, seat \\ 1),
    do: Path.join(home(dir), if(seat == 1, do: "prepush/demo", else: "prepush/demo-#{seat}"))

  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)
      %{}
    end)
  end

  defp ready(context) do
    %{tmp_dir: dir} = copy(context)
    mirror = Path.join(dir, "srv/git/demo.git")
    sha = git(~w(rev-parse develop), cd: mirror)
    %{tmp_dir: dir, mirror: mirror, sha: sha, short: String.slice(sha, 0, 8)}
  end

  describe "deployment/FR-256/S1" do
    @describetag scenario: "deployment/FR-256/S1"

    test "the converge installs the helper, writes the settings and the clone, and settles",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, 0} = converge(dir, @marked)

      assert File.exists?(Path.join(dir, "bin/lagrange-prepush")), out
      body = File.read!(settings(dir))
      assert body =~ "PREPUSH_CLONE=#{clone(dir)}", body
      assert body =~ "PREPUSH_LOGS=#{logs(dir)}", body
      assert body =~ "PREPUSH_AS=#{Path.join(dir, "bin/lagrange-as")}", body
      {uid, 0} = System.cmd("id", ["-u"])
      assert body =~ "PREPUSH_DOCKER_HOST=unix:///run/user/#{String.trim(uid)}/docker.sock", body
      assert File.dir?(Path.join(clone(dir), ".git"))
      assert File.dir?(logs(dir))
      assert body =~ "PREPUSH_SEATS=2", body

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    test "a repository not marked prepush gets no settings and no clone", %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, 0} = converge(dir, @plain)

      refute File.exists?(settings(dir)), out
      refute File.exists?(clone(dir)), out
    end
  end

  describe "deployment/FR-256/S2" do
    @describetag scenario: "deployment/FR-256/S2"
    setup :ready

    test "a start prints the paths, and the unit runs the chain on the sha of the branch",
         %{tmp_dir: dir, sha: sha, short: short} do
      File.mkdir_p!(Path.join(clone(dir), "deps"))
      File.write!(Path.join(clone(dir), "deps/keep"), "x")
      File.write!(Path.join(clone(dir), "junk.txt"), "x")

      {out, 0} = helper(dir, ["develop"])

      assert out =~ "unit lagrange-prepush-#{short}", out
      assert out =~ "log #{logs(dir)}/prepush-#{short}.log", out
      assert out =~ "exit #{logs(dir)}/prepush-#{short}.exit", out

      assert dir |> logs() |> Path.join("prepush-#{short}.exit") |> File.read!() |> String.trim() ==
               "0"

      lines = log_lines(dir)

      assert Enum.any?(
               lines,
               &(&1 =~ "systemd-run unit=lagrange-prepush-#{short} in #{clone(dir)}")
             )

      deps =
        Enum.find_index(
          lines,
          &(&1 =~ ~r/^mix deps.get .* at #{sha} docker=unix:\/\/\/run\/user\//)
        )

      gate = Enum.find_index(lines, &(&1 =~ ~r/^mix prepush .* at #{sha} docker=unix:/))
      assert deps && gate && deps < gate, Enum.join(lines, "\n")
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: clone(dir)) == "HEAD"
      refute File.exists?(Path.join(clone(dir), "junk.txt"))
      assert File.exists?(Path.join(clone(dir), "deps/keep"))
    end

    test "the clone's branches follow the mirror, so the gates diff against the base it holds now",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      moved =
        git(["commit-tree", "#{sha}^{tree}", "-p", sha, "-m", "base moved"], cd: mirror)

      git(["update-ref", "refs/heads/develop", moved], cd: mirror)

      {_out, 0} = helper(dir, ["develop"])

      assert git(~w(rev-parse refs/heads/develop), cd: clone(dir)) == moved
    end

    test "an explicit sha names the unit and is the commit proved", %{tmp_dir: dir, sha: sha} do
      {out, 0} = helper(dir, ["develop", sha])

      assert out =~ "unit lagrange-prepush-#{String.slice(sha, 0, 8)}", out
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == sha
    end
  end

  describe "deployment/FR-256/canary-mirrors" do
    @describetag subject: "deployment/FR-256/canary-mirrors"
    setup :ready

    test "the prepush run reads the products from the host mirrors, not their declared addresses",
         %{tmp_dir: dir} do
      mirrors = Path.join(dir, "srv/git")
      assert File.read!(settings(dir)) =~ "PREPUSH_MIRRORS=#{mirrors}\n"

      {_, 0} = helper(dir, ["develop"])
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix prepush .* mirrors=#{mirrors} heavy=2$/))
    end
  end

  describe "deployment/FR-413/S1" do
    @describetag scenario: "deployment/FR-413/S1"

    test "a declared list reaches the settings and the prepush run", %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, 0} = converge(dir, @marked, %{"lagrange_loop_canary_products" => ["reelsberry"]})

      assert File.read!(settings(dir)) =~ "PREPUSH_CANARY_PRODUCTS=reelsberry\n", out
      {_, 0} = helper(dir, ["develop"])
      assert "canary-products reelsberry" in log_lines(dir)
    end
  end

  describe "deployment/FR-413/S2" do
    @describetag scenario: "deployment/FR-413/S2"
    setup :ready

    test "no declaration writes no line and sets no variable", %{tmp_dir: dir} do
      refute File.read!(settings(dir)) =~ "PREPUSH_CANARY_PRODUCTS"
      {_, 0} = helper(dir, ["develop"])
      lines = log_lines(dir)
      assert Enum.any?(lines, &String.starts_with?(&1, "mix prepush "))
      refute Enum.any?(lines, &String.starts_with?(&1, "canary-products"))
    end
  end

  describe "deployment/FR-413/S3" do
    @describetag scenario: "deployment/FR-413/S3"

    test "a list that is not names is refused, naming the variable" do
      assert {:error, message} = LagrangeHost.LoopRows.canary_products("reelsberry", "loop.yml")
      assert message =~ "lagrange_loop_canary_products"
      assert :ok = LagrangeHost.LoopRows.canary_products(["reelsberry"], "loop.yml")
      assert :ok = LagrangeHost.LoopRows.canary_products(nil, "loop.yml")
    end
  end

  describe "deployment/FR-257/S1" do
    @describetag scenario: "deployment/FR-257/S1"
    setup :ready

    test "the settings hold the heavy count and the prepush unit runs with it", %{tmp_dir: dir} do
      assert File.read!(settings(dir)) =~ "PREPUSH_HEAVY_RUNS=2"

      {_, 0} = helper(dir, ["develop"])
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix prepush .* heavy=2$/))
    end
  end

  # The keep-going value each `mix prepush` (or `mix gatehouse.run prepush`) and `mix test.tiers` ran with.
  defp kept(dir, step) do
    for line <- log_lines(dir),
        [_, keep] <- [
          Regex.run(~r/^mix (?:gatehouse\.run )?#{step}(?: --\S+)* in .* keep=(\S*) /, line)
        ],
        do: keep
  end

  # What the heavy-run queue does once a seat is free: it runs the command it stored.
  defp admit(dir) do
    [cmd | args] =
      dir |> Path.join("queue/q1.cmd") |> File.read!() |> String.split("\n", trim: true)

    System.cmd(cmd, args,
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_ACTIVE", Path.join(dir, "active")},
        {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
        {"LAGRANGE_PREPUSH_POLL", "0.1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  # The settings with keep-going 0, the proof stopping at its first red.
  defp stopping(dir),
    do:
      String.replace(
        File.read!(settings(dir)),
        ~r/^PREPUSH_KEEP_GOING=.*$/m,
        "PREPUSH_KEEP_GOING=0"
      )

  describe "deployment/FR-257/S2" do
    @describetag scenario: "deployment/FR-257/S2"
    setup :ready

    test "a queued run started with --keep-going keeps going once admitted, a plain one on settings of 0 stops",
         %{tmp_dir: dir, sha: sha} do
      File.write!(settings(dir), stopping(dir) <> "PREPUSH_QUEUE=fakeq\n")
      queue = [{"STUB_Q", Path.join(dir, "queue")}]

      {out, 0} = helper(dir, ["--keep-going", "develop", sha], queue)
      assert out =~ "queued q1", out
      assert kept(dir, "prepush") == [], "the start ran no unit before the queue admitted it"
      {out, 0} = admit(dir)
      assert kept(dir, "prepush") == ["1"], out

      File.rm!(Path.join(dir, "log"))
      {out, 0} = helper(dir, ["develop", sha], queue)
      assert out =~ "queued q1", out
      {out, 0} = admit(dir)
      assert kept(dir, "prepush") == ["0"], out
    end
  end

  describe "deployment/FR-257/S3" do
    @describetag scenario: "deployment/FR-257/S3"
    setup :ready

    test "the settings keep going and so does the prepush unit, also when they hold no key",
         %{tmp_dir: dir, sha: sha} do
      body = File.read!(settings(dir))
      assert body =~ ~r/^PREPUSH_KEEP_GOING=1$/m, body

      {_, 0} = helper(dir, ["develop", sha])
      assert kept(dir, "prepush") == ["1"]

      File.write!(settings(dir), String.replace(body, ~r/^PREPUSH_KEEP_GOING=.*\n/m, ""))
      File.rm!(Path.join(dir, "log"))
      {_, 0} = helper(dir, ["develop", sha])
      assert kept(dir, "prepush") == ["1"]
    end
  end

  describe "deployment/FR-257/S4" do
    @describetag scenario: "deployment/FR-257/S4"
    setup :ready

    test "a nightly run keeps going through the prepush and the tiers", %{tmp_dir: dir, sha: sha} do
      File.write!(settings(dir), stopping(dir))

      {_, 0} = helper(dir, ["develop", sha, "--nightly"])
      assert kept(dir, "prepush") == ["1"]
      assert kept(dir, "test.tiers") == ["1"]
    end
  end

  describe "deployment/FR-294" do
    setup :ready

    defp proof_slice(dir), do: Path.join(home(dir), ".config/systemd/user/prepush.slice")

    defp work_slice(dir),
      do: Path.join(home(dir), ".config/systemd/user/app.slice.d/10-lagrange.conf")

    @tag scenario: "deployment/FR-294/S1"
    test "S1 the converge weighs the proof slice evenly with app.slice, and settles",
         %{tmp_dir: dir} do
      proof = File.read!(proof_slice(dir))
      work = File.read!(work_slice(dir))

      for body <- [proof, work], do: assert(body =~ ~r/^\[Slice\]$/m, body)
      assert proof =~ ~r/^CPUWeight=100$/m, proof
      assert proof =~ ~r/^IOWeight=100$/m, proof
      assert work =~ ~r/^CPUWeight=100$/m, work
      assert work =~ ~r/^IOWeight=100$/m, work
      refute Path.basename(proof_slice(dir), ".slice") =~ "-"

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-2306/S1"
    test "S1 the converge turns busy-wait off for the user manager's units, and settles",
         %{tmp_dir: dir} do
      env = File.read!(Path.join(home(dir), ".config/environment.d/62-lagrange-busy-wait.conf"))
      assert env =~ ~r/^ERL_AFLAGS=\+sbwt none \+sbwtdcpu none \+sbwtdio none$/m, env

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-294/S3"
    test "S3 the converge caps the memory of the proof slice and of app.slice",
         %{tmp_dir: dir} do
      proof = File.read!(proof_slice(dir))
      work = File.read!(work_slice(dir))

      assert proof =~ ~r/^MemoryHigh=14G$/m, proof
      assert proof =~ ~r/^MemoryMax=18G$/m, proof
      assert work =~ ~r/^MemoryHigh=50%$/m, work
      assert work =~ ~r/^MemoryMax=60%$/m, work
    end

    @tag scenario: "deployment/FR-294/S2"
    test "S2 the prepush unit starts in the proof slice", %{tmp_dir: dir, short: short} do
      {_, 0} = helper(dir, ["develop"])

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ ~r/^systemd-run unit=lagrange-prepush-#{short} in .* slice=prepush\.slice$/)
             ),
             Enum.join(log_lines(dir), "\n")
    end
  end

  describe "deployment/FR-294 without a repository marked prepush" do
    @tag scenario: "deployment/FR-294/S3"
    test "S3 the account still gets the ceiling of app.slice", %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, 0} = converge(dir, @plain)

      body = File.read!(Path.join(home(dir), ".config/systemd/user/app.slice.d/10-lagrange.conf"))
      assert body =~ ~r/^MemoryMax=60%$/m, out
    end
  end

  describe "deployment/FR-1596" do
    defp user_slice(dir),
      do: Path.join(home(dir), ".config/systemd/user/user.slice.d/10-lagrange.conf")

    defp weight(body),
      do: ~r/^CPUWeight=(\d+)$/m |> Regex.run(body) |> List.last() |> String.to_integer()

    @tag scenario: "deployment/FR-1596/S1"
    test "S1 a lane-gate host weighs the container slice above heavy.slice, and settles",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)

      body = File.read!(user_slice(dir))
      heavy = File.read!(Path.join(home(dir), ".config/systemd/user/heavy.slice"))
      assert body =~ ~r/^\[Slice\]$/m, body
      assert body =~ ~r/^CPUWeight=2000$/m, body
      assert weight(body) > weight(heavy)

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-1596/S2"
    test "S2 a host without lane-gate rows, or with the key empty, gets no file",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)
      assert File.exists?(user_slice(dir))

      {_, 0} = converge(dir, @plain)
      refute File.exists?(user_slice(dir))

      {_, 0} = converge(dir, @marked, %{"lagrange_loop_container_cpu_weight" => ""})
      refute File.exists?(user_slice(dir))
    end
  end

  describe "deployment/FR-256/S3" do
    @describetag scenario: "deployment/FR-256/S3"
    setup :ready

    test "a start while every seat is busy is refused, naming the units, and starts nothing",
         %{tmp_dir: dir} do
      File.write!(
        Path.join(dir, "active"),
        "lagrange-prepush-deadbeef\nlagrange-prepush-feedface\n"
      )

      File.write!(Path.join(logs(dir), "prepush-deadbeef.seat"), "1\n")
      File.write!(Path.join(logs(dir), "prepush-feedface.seat"), "2\n")

      {out, code} = helper(dir, ["develop"])

      assert code != 0, out
      assert out =~ "all 2 seats", out
      assert out =~ "lagrange-prepush-deadbeef", out
      assert out =~ "lagrange-prepush-feedface", out
      refute Enum.any?(log_lines(dir), &(&1 =~ "systemd-run"))
    end
  end

  defp push_commit(dir, mirror, parent, branch) do
    work = Path.join(dir, "work")

    sha =
      git(
        ~w(commit-tree -m #{branch}-#{System.unique_integer([:positive])} #{parent}^{tree} -p #{parent}),
        cd: work
      )

    git(~w(push #{mirror} +#{sha}:refs/heads/#{branch}), cd: work)
    sha
  end

  describe "deployment/FR-317" do
    @describetag scenario: "deployment/FR-317"
    setup :ready

    test "S1 every active prepush unit counts against the seats, whatever seat it records",
         %{tmp_dir: dir} do
      File.write!(
        Path.join(dir, "active"),
        "lagrange-prepush-deadbeef\nlagrange-prepush-feedface\n"
      )

      {out, code} = helper(dir, ["develop"])

      assert code != 0, out
      assert out =~ "all 2 seats", out
      refute Enum.any?(log_lines(dir), &(&1 =~ "systemd-run"))
    end

    test "S2 starts that arrive together never run more units than the seats",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      second = push_commit(dir, mirror, sha, "second")
      third = push_commit(dir, mirror, sha, "third")
      env = [{"STUB_REGISTER", "1"}, {"STUB_SLOW", "1"}]

      results =
        [{"develop", sha}, {"second", second}, {"third", third}]
        |> Task.async_stream(fn {branch, s} -> helper(dir, [branch, s], env) end,
          timeout: 60_000
        )
        |> Enum.map(fn {:ok, {_, code}} -> code end)

      assert Enum.count(results, &(&1 == 0)) == 2, inspect(results)
      starts = Enum.filter(log_lines(dir), &(&1 =~ "systemd-run unit="))
      assert length(starts) == 2, inspect(starts)
      active = dir |> Path.join("active") |> File.read!() |> String.split("\n", trim: true)
      assert length(active) == 2
    end

    test "S3 a start lock left by a holder that is gone is taken over", %{tmp_dir: dir} do
      lock = Path.join(logs(dir), ".start.lock.d")

      for pid <- [nil, "999999"] do
        File.rm_rf!(lock)
        File.mkdir_p!(lock)
        if pid, do: File.write!(Path.join(lock, "pid"), pid <> "\n")
        {_, 0} = System.cmd("touch", ["-t", "202001010000", lock])
        {out, code} = helper(dir, ["develop"])
        assert code == 0, out
        assert out =~ "unit lagrange-prepush-", out
        File.write!(Path.join(dir, "active"), "")
      end
    end
  end

  describe "deployment/FR-318" do
    @describetag scenario: "deployment/FR-318"
    setup :ready

    defp branch_run(dir, mirror, sha) do
      older = push_commit(dir, mirror, sha, "lane")
      {_, 0} = helper(dir, ["lane", older])
      File.rm!(Path.join(logs(dir), "prepush-#{String.slice(older, 0, 8)}.exit"))
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{String.slice(older, 0, 8)}\n")
      older
    end

    test "S1 a start for a descendant cancels the running proof of its ancestor",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      older = branch_run(dir, mirror, sha)
      newer = push_commit(dir, mirror, older, "lane")
      old_short = String.slice(older, 0, 8)
      new_short = String.slice(newer, 0, 8)

      {out, 0} = helper(dir, ["lane", newer])

      assert out =~ "unit lagrange-prepush-#{new_short}", out
      exit_file = Path.join(logs(dir), "prepush-#{old_short}.exit")
      assert exit_file |> File.read!() |> String.trim() == "130"

      assert File.read!(Path.join(logs(dir), "prepush-#{old_short}.log")) =~
               "superseded by #{new_short}"

      refute File.read!(Path.join(dir, "active")) =~ old_short
    end

    test "S2 a proof of main is never cancelled by a later start",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      older = push_commit(dir, mirror, sha, "main")
      {_, 0} = helper(dir, ["main", older])
      File.rm!(Path.join(logs(dir), "prepush-#{String.slice(older, 0, 8)}.exit"))
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{String.slice(older, 0, 8)}\n")
      newer = push_commit(dir, mirror, older, "main")

      {out, 0} = helper(dir, ["main", newer])

      assert out =~ "unit lagrange-prepush-#{String.slice(newer, 0, 8)}", out
      old_short = String.slice(older, 0, 8)
      refute File.exists?(Path.join(logs(dir), "prepush-#{old_short}.exit"))
      assert File.read!(Path.join(dir, "active")) =~ old_short
    end

    test "S3 a proof that is not an ancestor is left running",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      older = branch_run(dir, mirror, sha)
      sibling = push_commit(dir, mirror, sha, "lane")

      # The sibling start is refused (deployment/FR-393/S1); only --supersede cancels the run.
      {out, 2} = helper(dir, ["lane", sibling])
      assert out =~ "--supersede", out

      refute File.exists?(Path.join(logs(dir), "prepush-#{String.slice(older, 0, 8)}.exit"))
    end
  end

  describe "deployment/FR-259/S1" do
    @describetag scenario: "deployment/FR-259/S1"

    test "the converge makes one clone per seat with the server remote, and settles",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      {out, 0} = converge(dir, @marked)

      for seat <- [1, 2] do
        assert File.dir?(Path.join(clone(dir, seat), ".git")), out
        assert git(~w(remote get-url server), cd: clone(dir, seat)) == mirror, out
      end

      refute File.exists?(clone(dir, 3))

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-259/S2" do
    @describetag scenario: "deployment/FR-259/S2"
    setup :ready

    test "a second run starts in the second seat while the first is active",
         %{tmp_dir: dir, mirror: mirror, sha: sha, short: short} do
      {_, 0} = helper(dir, ["develop"])
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")

      other = git(~w(commit-tree -m other develop^{tree} -p #{sha}), cd: Path.join(dir, "work"))
      git(~w(push #{mirror} #{other}:refs/heads/other), cd: Path.join(dir, "work"))
      other_short = String.slice(other, 0, 8)

      {out, 0} = helper(dir, ["other"])

      assert out =~ "unit lagrange-prepush-#{other_short}", out
      assert git(~w(rev-parse HEAD), cd: clone(dir, 2)) == other
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == sha

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ "systemd-run unit=lagrange-prepush-#{other_short} in #{clone(dir, 2)}")
             )

      seat = Path.join(logs(dir), "prepush-#{other_short}.seat")
      assert seat |> File.read!() |> String.trim() == "2"
    end

    test "a running unit listed with its .service suffix holds the seat its file records",
         %{tmp_dir: dir, mirror: mirror, sha: sha, short: short} do
      {_, 0} = helper(dir, ["develop"])
      other = git(~w(commit-tree -m other develop^{tree} -p #{sha}), cd: Path.join(dir, "work"))
      git(~w(push #{mirror} #{other}:refs/heads/other), cd: Path.join(dir, "work"))
      other_short = String.slice(other, 0, 8)

      for {held, taken_clone} <- [{1, 2}, {2, 1}] do
        File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}.service\n")
        File.write!(Path.join(logs(dir), "prepush-#{short}.seat"), "#{held}\n")
        File.rm(Path.join(logs(dir), "prepush-#{other_short}.seat"))

        {out, 0} = helper(dir, ["other"])

        seat = Path.join(logs(dir), "prepush-#{other_short}.seat")
        assert seat |> File.read!() |> String.trim() == "#{taken_clone}", out
      end
    end

    test "a freed first seat is taken again", %{tmp_dir: dir, short: short} do
      {_, 0} = helper(dir, ["develop"])
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")
      File.write!(Path.join(dir, "active"), "")

      {_, 0} = helper(dir, ["develop"])

      refute Enum.any?(log_lines(dir), &(&1 =~ "in #{clone(dir, 2)}"))
    end
  end

  describe "deployment/FR-261/S1" do
    @describetag scenario: "deployment/FR-261/S1"
    setup :ready

    test "cancel stops the unit and records a distinct code that wait returns",
         %{tmp_dir: dir, short: short} do
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")

      {out, 0} = helper(dir, ["--cancel", short])
      assert out =~ "cancelled", out
      assert dir |> Path.join("active") |> File.read!() |> String.trim() == ""

      exit_file = Path.join(logs(dir), "prepush-#{short}.exit")
      assert exit_file |> File.read!() |> String.trim() == "130"

      {out, code} = helper(dir, ["--wait", short])
      assert code == 130, out
      assert out =~ "failed with 130", out
    end

    test "cancel of a unit that is not running is refused", %{tmp_dir: dir} do
      {out, code} = helper(dir, ["--cancel", "feedface"])

      assert code != 0
      assert out =~ "is not running", out
      refute File.exists?(Path.join(logs(dir), "prepush-feedface.exit"))
    end
  end

  describe "deployment/FR-256/S4" do
    @describetag scenario: "deployment/FR-256/S4"
    setup :ready

    test "wait returns the recorded code and the failing lines of a failed run",
         %{tmp_dir: dir, short: short} do
      File.touch!(Path.join(dir, "mix_fails"))
      {_, 0} = helper(dir, ["develop"])

      {out, code} = helper(dir, ["--wait", short])

      assert code == 1, out
      assert out =~ "gate refused: boom error", out
      refute out =~ "all fine here", out
    end

    test "wait exits 0 for a passing run", %{tmp_dir: dir, short: short} do
      {_, 0} = helper(dir, ["develop"])

      {out, 0} = helper(dir, ["--wait", short])

      assert out =~ "passed", out
    end

    test "wait does not hang when the unit ended without an exit file", %{tmp_dir: dir} do
      {out, code} = helper(dir, ["--wait", "feedface"])

      assert code != 0
      assert out =~ "ended without writing", out
    end
  end

  describe "deployment/FR-263" do
    @describetag scenario: "deployment/FR-263"
    setup :ready

    @stores ~w(passes skipped failed durations steady steps)

    # The demo clone has no `.gatehouse.exs`, so its stores take the default name `gatehouse-test-*`.
    defp shared(dir), do: Path.join(dir, "srv/git/demo.passes")
    defp shared(dir, name), do: Path.join(shared(dir), name)
    defp store(dir, seat, name), do: Path.join(clone(dir, seat), ".git/gatehouse-test-#{name}")

    # The second run is another commit: a start of a sha that is already running attaches to it (deployment/FR-393/S3).
    defp two_seats(%{tmp_dir: dir, short: short, mirror: mirror, sha: sha}) do
      {_, 0} = helper(dir, ["develop"])
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")
      {_, 0} = helper(dir, ["second", push_commit(dir, mirror, sha, "second")])
      :ok
    end

    @tag scenario: "deployment/FR-263/S1"
    test "S1 the converge makes one group-writable setgid directory per repository",
         %{tmp_dir: dir} do
      assert File.dir?(shared(dir))
      stat = File.stat!(shared(dir))
      assert (stat.mode &&& 0o7777) == 0o2775
      assert File.read!(settings(dir)) =~ "PREPUSH_PASSES=#{shared(dir)}"

      loop_store =
        Path.join(
          LagrangeHost.LoopHostCheckoutsCase.clone(dir, "dev1"),
          ".git/gatehouse-test-passes"
        )

      assert File.read_link!(loop_store) == shared(dir, "passes")

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-263/S2"
    test "S2 two seat clones keep their stores in the same directory, and a pass shows in both",
         %{tmp_dir: dir} = ctx do
      two_seats(ctx)

      for name <- @stores, seat <- [1, 2] do
        link = store(dir, seat, name)
        assert {:ok, %File.Stat{type: :symlink}} = File.lstat(link)
        assert File.read_link!(link) == shared(dir, name)
        assert File.dir?(link)
      end

      File.touch!(Path.join(store(dir, 1, "passes"), "key1"))
      assert File.regular?(Path.join(store(dir, 2, "passes"), "key1"))
      assert File.regular?(Path.join(shared(dir, "passes"), "key1"))
    end

    @tag scenario: "deployment/FR-263/S3"
    test "S3 an existing real store is merged into the shared one, then replaced by the link",
         %{tmp_dir: dir, short: short} do
      File.mkdir_p!(store(dir, 1, "passes"))
      File.write!(Path.join(store(dir, 1, "passes"), "old1"), "")
      File.mkdir_p!(shared(dir, "passes"))
      File.write!(Path.join(shared(dir, "passes"), "new1"), "")
      File.mkdir_p!(store(dir, 1, "durations"))
      File.write!(Path.join(store(dir, 1, "durations"), "d1"), "x")

      {_, 0} = helper(dir, ["develop"])

      assert {:ok, %File.Stat{type: :symlink}} = File.lstat(store(dir, 1, "passes"))
      assert File.regular?(Path.join(shared(dir, "passes"), "old1"))
      assert File.regular?(Path.join(shared(dir, "passes"), "new1"))
      assert File.read!(Path.join(shared(dir, "durations"), "d1")) == "x"

      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")
      File.write!(Path.join(dir, "active"), "")
      {_, 0} = helper(dir, ["develop"])
      assert File.regular?(Path.join(store(dir, 1, "passes"), "old1"))
    end
  end

  describe "deployment/FR-295" do
    setup :ready

    @tag scenario: "deployment/FR-295/S1"
    test "S1 a SINCE runs the prepush since it, and none runs it whole",
         %{tmp_dir: dir, sha: sha} do
      since = String.duplicate("a", 40)

      {_, 0} = helper(dir, ["develop", sha, since])
      {_, 0} = helper(dir, ["develop", sha])

      assert [with, without] = log_lines(dir) |> Enum.filter(&(&1 =~ "mix prepush"))
      assert with =~ "mix prepush --since #{since} in", with
      assert without =~ "mix prepush in", without
    end
  end

  @verdict Path.expand("../priv/ansible/roles/loop_host/files/lagrange-verdict", __DIR__)

  # A commit on `parent` that writes `files`, pushed to `branch` of the mirror from a scratch clone.
  defp commit_on(dir, mirror, parent, branch, files) do
    scratch = Path.join(dir, "scratch-#{System.unique_integer([:positive])}")
    git(~w(clone -q #{mirror} #{scratch}))
    git(~w(checkout -q --detach #{parent}), cd: scratch)
    for {rel, body} <- files, do: File.write!(Path.join(scratch, rel), body)
    git(~w(add -A), cd: scratch)
    git(~w(commit -q -m #{branch}), cd: scratch)
    sha = git(~w(rev-parse HEAD), cd: scratch)
    git(~w(push -q #{mirror} +#{sha}:refs/heads/#{branch}), cd: scratch)
    sha
  end

  defp s8(sha), do: String.slice(sha, 0, 8)
  defp run_file(dir, sha, ext), do: Path.join(logs(dir), "prepush-#{s8(sha)}.#{ext}")
  defp run_log(dir, sha), do: dir |> run_file(sha, "log") |> File.read!()
  defp run_exit(dir, sha), do: dir |> run_file(sha, "exit") |> File.read!() |> String.trim()

  describe "deployment/FR-416" do
    setup :ready

    # The mirror's main at A, the develop commit, then moved to B; `land/x` at S, cut from A.
    defp moved(%{tmp_dir: dir, mirror: mirror, sha: a}, main_files, lane_files) do
      git(~w(update-ref refs/heads/main #{a}), cd: mirror)
      b = commit_on(dir, mirror, a, "main", main_files)
      s = commit_on(dir, mirror, a, "land/x", lane_files)
      {b, s}
    end

    @tag scenario: "deployment/FR-416/S1"
    test "S1 the train that waited behind two runs is merged with main at its start and again on its gate's refresh",
         %{tmp_dir: dir, mirror: mirror} = ctx do
      {b, s} = moved(ctx, [{"b.txt", "b\n"}], [{"s.txt", "s\n"}])

      # While the run waits for its seat main moves on to C, which tracks the file the first derive left untracked.
      c = commit_on(dir, mirror, b, "next", [{"rehearsal.txt", "tracked\n"}])
      moves = Path.join(dir, "moves.sh")
      File.write!(moves, "git --git-dir=#{mirror} update-ref refs/heads/main #{c}\n")

      {_, 0} = helper(dir, ["land/x", s], [{"STUB_REHEARSAL", "1"}, {"STUB_MAIN_MOVES", moves}])

      log = run_log(dir, s)
      assert run_exit(dir, s) == "0", log
      head = git(~w(rev-parse HEAD), cd: clone(dir))
      assert git(~w(rev-parse HEAD^1 HEAD^2), cd: clone(dir)) == "#{s}\n#{c}"
      assert log =~ ~r/refresh: #{s8(s)} \+ main #{s8(b)} = [0-9a-f]{8}\n/, log
      assert log =~ "refresh: #{s8(s)} + main #{s8(c)} = #{s8(head)}\n", log
      assert log =~ "base: main at #{c}", log
      refute log =~ "refused before its first step", log

      assert git(~w(log -1 --format=%an/%cn/%s), cd: clone(dir)) ==
               "lagrange-prepush/lagrange-prepush/Merge main #{s8(c)} into land/x at #{s8(s)} for prepush"

      assert git(~w(log -1 --format=%ct HEAD), cd: clone(dir)) ==
               git(~w(log -1 --format=%ct #{c}), cd: clone(dir))
    end

    @tag scenario: "deployment/FR-416/S2"
    test "S2 a main that conflicts ends the run before any step with a stale base row",
         %{tmp_dir: dir} = ctx do
      {b, s} = moved(ctx, [{"mix.lock", "%{b: 1}\n"}], [{"mix.lock", "%{s: 1}\n"}])
      stream = Path.join(dir, "verdicts.jsonl")

      {_, 0} =
        helper(dir, ["land/x", s], [{"PREPUSH_VERDICT", @verdict}, {"LAGRANGE_VERDICTS", stream}])

      log = run_log(dir, s)
      assert run_exit(dir, s) == "1", log
      assert log =~ "refresh: #{s8(s)} + main #{s8(b)} conflicts in mix.lock", log
      in_clone = Enum.filter(log_lines(dir), &(&1 =~ "in #{clone(dir)} at "))

      refute Enum.any?(in_clone, &(&1 =~ ~r/^mix (deps.get|prepush|gatehouse.run) /)),
             Enum.join(in_clone, "\n")

      refute File.exists?(Path.join(clone(dir), ".git/MERGE_HEAD"))
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == s

      rows =
        stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&Jason.decode!/1)

      assert [row] = Enum.filter(rows, &(&1["row"] == "verdict"))

      assert %{"status" => "stale base", "base" => ^b, "failed" => ["mix.lock"], "exit" => 1} =
               row
    end

    @tag scenario: "deployment/FR-416/S3"
    test "S3 a branch that contains main is proved unchanged",
         %{tmp_dir: dir, mirror: mirror, sha: a} do
      git(~w(update-ref refs/heads/main #{a}), cd: mirror)
      s = commit_on(dir, mirror, a, "land/x", [{"s.txt", "s\n"}])

      {_, 0} = helper(dir, ["land/x", s])

      log = run_log(dir, s)
      assert run_exit(dir, s) == "0", log
      refute log =~ "refresh:", log
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == s
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix prepush .* at #{s} /))
      assert Enum.any?(log_lines(dir), &(&1 =~ "refresh-env LAGRANGE_PREPUSH_CONF="))
    end

    @tag scenario: "deployment/FR-416/S4"
    test "S4 a run of main is never merged and sets no refresh command",
         %{tmp_dir: dir, mirror: mirror, sha: a} do
      git(~w(update-ref refs/heads/main #{a}), cd: mirror)
      b = commit_on(dir, mirror, a, "main", [{"b.txt", "b\n"}])

      {_, 0} = helper(dir, ["main", a])

      log = run_log(dir, a)
      assert run_exit(dir, a) == "0", log
      refute log =~ "refresh:", log
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == a
      assert log =~ "base: main at #{b}", log
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix prepush .* at #{a} /))
      refute Enum.any?(log_lines(dir), &(&1 =~ "refresh-env"))
    end
  end

  defp verdicts(stream), do: [{"PREPUSH_VERDICT", @verdict}, {"LAGRANGE_VERDICTS", stream}]

  # The run's `started` row and its one verdict row, which name one run.
  defp rows_of(stream) do
    rows = stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&Jason.decode!/1)
    assert [started] = Enum.filter(rows, &(&1["row"] == "started"))
    assert [verdict] = Enum.filter(rows, &(&1["row"] == "verdict"))
    assert started["run"] == verdict["run"]
    verdict
  end

  describe "deployment/FR-417" do
    setup :ready

    @tag scenario: "deployment/FR-417/S1"
    test "S1 a green refresh names the merge it proved and publishes it to the branch",
         %{tmp_dir: dir, mirror: mirror} = ctx do
      {_b, s} = moved(ctx, [{"b.txt", "b\n"}], [{"s.txt", "s\n"}])
      stream = Path.join(dir, "verdicts.jsonl")

      {_, 0} = helper(dir, ["land/x", s], verdicts(stream))

      r = git(~w(rev-parse HEAD), cd: clone(dir))
      refute r == s
      assert run_exit(dir, s) == "0", run_log(dir, s)
      assert %{"commit" => ^r, "refreshed_from" => ^s, "status" => "green"} = rows_of(stream)
      assert git(~w(rev-parse refs/heads/land/x), cd: mirror) == r
      {out, 0} = helper(dir, ["--wait", s8(s)])
      assert out =~ "refreshed #{s8(s)} to #{s8(r)}\n", out
    end

    @tag scenario: "deployment/FR-417/S2"
    test "S2 a branch a person moved while the run ran keeps that commit, and the merge is not published",
         %{tmp_dir: dir, mirror: mirror} = ctx do
      {_b, s} = moved(ctx, [{"b.txt", "b\n"}], [{"s.txt", "s\n"}])
      t = commit_on(dir, mirror, s, "person", [{"t.txt", "t\n"}])
      moves = Path.join(dir, "moves.sh")
      File.write!(moves, "git --git-dir=#{mirror} update-ref refs/heads/land/x #{t}\n")
      stream = Path.join(dir, "verdicts.jsonl")

      {_, 0} = helper(dir, ["land/x", s], [{"STUB_MAIN_MOVES", moves} | verdicts(stream)])

      r = git(~w(rev-parse HEAD), cd: clone(dir))
      log = run_log(dir, s)
      assert run_exit(dir, s) == "0", log
      assert git(~w(rev-parse refs/heads/land/x), cd: mirror) == t
      assert %{"commit" => ^r, "refreshed_from" => ^s, "status" => "green"} = rows_of(stream)
      assert log =~ "refresh: land/x moved past #{s8(s)}, #{s8(r)} not published", log
    end

    @tag scenario: "deployment/FR-417/S3"
    test "S3 a red refresh publishes nothing and still names the merge it ran on",
         %{tmp_dir: dir, mirror: mirror} = ctx do
      {_b, s} = moved(ctx, [{"b.txt", "b\n"}], [{"s.txt", "s\n"}])
      File.write!(Path.join(dir, "mix_fails"), "")
      stream = Path.join(dir, "verdicts.jsonl")

      {_, 0} = helper(dir, ["land/x", s], verdicts(stream))

      r = git(~w(rev-parse HEAD), cd: clone(dir))
      refute r == s
      assert run_exit(dir, s) == "1", run_log(dir, s)
      assert git(~w(rev-parse refs/heads/land/x), cd: mirror) == s
      assert %{"commit" => ^r, "refreshed_from" => ^s, "status" => "red"} = rows_of(stream)
    end
  end
end
