# protects: a start that only merges main into a running run of its branch keeps that run, prints `kept S1, refresh ID queued` and is admitted only after the run ends (deployment/FR-408/S1), a start that adds a lane commit still supersedes (deployment/FR-408/S2), and a run whose main moved records the base it proved (deployment/FR-408/S3)
defmodule LagrangeHost.LoopHostPrepushRefreshTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "fakeq" => ~S|#!/bin/sh
# A fake heavy-run queue: enqueue stores the command as qN for the test to admit; status lists the live ids.
case "$1" in
  enqueue)
    shift; flags=""
    while [ $# -gt 0 ] && [ "$1" != -- ]; do flags="$flags $1"; shift; done; shift
    mkdir -p "$STUB_Q"
    n=$(cat "$STUB_Q/n" 2>/dev/null); n=$(( ${n:-0} + 1 )); echo $n > "$STUB_Q/n"
    printf '%s\n' "$@" > "$STUB_Q/q$n.cmd"
    echo "q$n" >> "$STUB_Q/live"
    echo "enqueue q$n$flags" >> "$STUB_LOG"
    echo "q$n" ;;
  status) cat "$STUB_Q/live" 2>/dev/null; exit 0 ;;
  cancel) echo "cancel $*" >> "$STUB_LOG"; exit 0 ;;
  wait) exit 0 ;;
esac
|,
    "lagrange-verdict" => ~S|#!/bin/sh
echo "verdict $*" >> "$STUB_LOG"
|,
    "mix" => ~S"""
    #!/bin/sh
    echo "mix $* in $(pwd) at $(git rev-parse HEAD 2>/dev/null)" >> "$STUB_LOG"
    case "$1" in prepush|gatehouse.run) ;; *) exit 0 ;; esac
    # Main moves while the steps run, and the clone sees it, as a later fetch of the clone would.
    if [ -n "$STUB_MOVE" ]; then sh "$STUB_MOVE"; git fetch -q --update-head-ok origin '+refs/heads/*:refs/heads/*'; fi
    exit 0
    """,
    "systemd-run" => ~S|#!/bin/sh
for kv in $(env); do case "$kv" in GATEHOUSE_*=*) unset "${kv%%=*}" ;; esac; done
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
echo "systemd-run unit=$unit" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
  is-active) [ -s "$STUB_ACTIVE" ] && grep -qx "$4" "$STUB_ACTIVE" ;;
  stop)
    echo "stop $3" >> "$STUB_LOG"
    [ -f "$STUB_ACTIVE" ] && { grep -vx "$3" "$STUB_ACTIVE" > "$STUB_ACTIVE.new"; mv "$STUB_ACTIVE.new" "$STUB_ACTIVE"; }
    exit 0 ;;
esac
|
  }

  @rows [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  defp converge(dir) do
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
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_prepush_queue" => Path.join(bin, "fakeq"),
        "lagrange_loop_repos" => @rows,
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp env(dir, extra \\ []) do
    extra ++
      [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_Q", Path.join(dir, "queue")},
        {"STUB_ACTIVE", Path.join(dir, "active")},
        {"LAGRANGE_PREPUSH_POLL", "0.1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
  end

  defp helper(dir, args),
    do:
      System.cmd(Path.join(dir, "bin/lagrange-prepush"), args,
        stderr_to_stdout: true,
        env: env(dir)
      )

  # What the queue does once ticket `id` may run: the stored command with a seat token.
  defp admit(dir, id, extra \\ []) do
    [cmd | args] =
      dir |> Path.join("queue/#{id}.cmd") |> File.read!() |> String.split("\n", trim: true)

    System.cmd(cmd, args,
      stderr_to_stdout: true,
      env: env(dir, [{"GATEHOUSE_HEAVY_RUN", "queue-seat-token"} | extra])
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp mirror(dir), do: Path.join(dir, "srv/git/demo.git")
  defp s8(sha), do: String.slice(sha, 0, 8)
  defp run_exit(dir, sha), do: Path.join(logs(dir), "prepush-#{s8(sha)}.exit")
  defp log(dir), do: File.read!(Path.join(dir, "log"))

  defp running(dir, shas),
    do:
      File.write!(Path.join(dir, "active"), Enum.map_join(shas, &"lagrange-prepush-#{s8(&1)}\n"))

  # A scratch clone of the mirror with `main` at develop's commit M0 and a lane commit S1 on it.
  defp lane(dir) do
    scratch = Path.join(dir, "scratch")
    git(~w(clone -q #{mirror(dir)} #{scratch}))
    m0 = git(~w(rev-parse HEAD), cd: scratch)
    git(~w(push -q origin #{m0}:refs/heads/main), cd: scratch)
    git(~w(checkout -q -b lane), cd: scratch)
    s1 = commit(scratch, "lane.txt", "lane\n")
    git(~w(push -q origin lane), cd: scratch)
    %{scratch: scratch, m0: m0, s1: s1}
  end

  defp commit(scratch, file, body) do
    File.write!(Path.join(scratch, file), body)
    git(~w(add -A), cd: scratch)
    git(~w(commit -q -m #{file}), cd: scratch)
    git(~w(rev-parse HEAD), cd: scratch)
  end

  # main moves by M1, and the lane merges it as S2.
  defp merge_main(%{scratch: scratch}) do
    git(~w(checkout -q main), cd: scratch)
    git(~w(reset -q --hard origin/main), cd: scratch)
    m1 = commit(scratch, "main.txt", "main\n")
    git(~w(push -q origin main), cd: scratch)
    git(~w(checkout -q lane), cd: scratch)
    git(~w(merge -q --no-edit main), cd: scratch)
    s2 = git(~w(rev-parse HEAD), cd: scratch)
    git(~w(push -q origin lane), cd: scratch)
    %{m1: m1, s2: s2}
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {out, 0} = converge(dir)
      %{converge_out: out}
    end)
  end

  setup context, do: copy(context)

  describe "deployment/FR-408/S1" do
    @describetag scenario: "deployment/FR-408/S1"

    test "a merge of main does not cancel the run", %{tmp_dir: dir} do
      %{s1: s1} = base = lane(dir)
      {out, 0} = helper(dir, ["demo", "lane", s1])
      assert out =~ "queued q1", out
      running(dir, [s1])

      %{s2: s2} = merge_main(base)
      {out, 0} = helper(dir, ["demo", "lane", s2])

      assert out =~ "kept #{s8(s1)}, refresh q2 queued", out
      assert log(dir) =~ ~r/^enqueue q2 --after q1 /m, log(dir)

      admitted = Task.async(fn -> admit(dir, "q2") end)
      Process.sleep(1_000)

      refute log(dir) =~ "systemd-run unit=lagrange-prepush-#{s8(s2)}",
             "the refresh ran beside S1"

      refute File.exists?(run_exit(dir, s1))

      running(dir, [])
      {done, 0} = Task.await(admitted, 60_000)
      assert done =~ "passed", done
      assert log(dir) =~ "systemd-run unit=lagrange-prepush-#{s8(s2)}"
      refute log(dir) =~ "stop lagrange-prepush-#{s8(s1)}"
      refute File.exists?(run_exit(dir, s1)), "S1 was given an exit"
    end

    test "the start that is not a refresh prints no kept line", %{tmp_dir: dir} do
      %{s1: s1} = lane(dir)
      {out, 0} = helper(dir, ["demo", "lane", s1])
      refute out =~ "kept ", out
      refute log(dir) =~ "--after", log(dir)
    end
  end

  describe "deployment/FR-408/S2" do
    @describetag scenario: "deployment/FR-408/S2"

    test "a lane commit still supersedes", %{tmp_dir: dir} do
      %{s1: s1, scratch: scratch} = base = lane(dir)
      {_, 0} = helper(dir, ["demo", "lane", s1])
      running(dir, [s1])
      %{s2: s2} = merge_main(base)
      {out, 0} = helper(dir, ["demo", "lane", s2])
      assert out =~ "refresh q2 queued", out

      s3 = commit(scratch, "more.txt", "more\n")
      git(~w(push -q origin lane), cd: scratch)
      {out, 0} = helper(dir, ["demo", "lane", s3])

      refute out =~ "kept ", out
      assert log(dir) =~ ~r/^enqueue q3 --branch lane --sha #{s3} /m, log(dir)

      {done, 0} = admit(dir, "q3")
      assert done =~ "passed", done
      assert run_exit(dir, s1) |> File.read!() |> String.trim() == "130"

      assert File.read!(Path.join(logs(dir), "prepush-#{s8(s1)}.log")) =~
               "superseded by #{s8(s3)}"

      refute s2 == s3
    end
  end

  describe "deployment/FR-408/S3" do
    @describetag scenario: "deployment/FR-408/S3"

    test "main moves under a running run", %{tmp_dir: dir} do
      %{s1: s1, m0: m0, scratch: scratch} = lane(dir)
      {_, 0} = helper(dir, ["demo", "lane", s1])

      move = Path.join(dir, "move.sh")

      File.write!(move, """
      cd #{scratch} && git checkout -q main && git reset -q --hard origin/main \
        && echo m > moved.txt && git add -A && git -c user.name=t -c user.email=t@t commit -q -m moved \
        && git push -q origin main
      """)

      {done, 0} = admit(dir, "q1", [{"STUB_MOVE", move}])
      assert done =~ "passed", done
      assert run_exit(dir, s1) |> File.read!() |> String.trim() == "0"
      m1 = git(~w(rev-parse main), cd: mirror(dir))
      refute m1 == m0

      [row] =
        dir
        |> log()
        |> String.split("\n")
        |> Enum.filter(&(&1 =~ ~r/^verdict end prepush #{s1} /))

      assert row =~ "base=#{m0}", row
      refute row =~ "stale base", row
    end
  end
end
