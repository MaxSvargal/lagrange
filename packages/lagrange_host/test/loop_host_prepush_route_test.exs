# protects: with PREPUSH_QUEUE empty `lagrange-prepush REPO BRANCH SHA` enqueues a `prepush` ticket naming the branch,
# the commit and the mirror in the heavy queue of its seat clone; a routed run's log, exit and verdict row naming the
# seat are written by its end hook (deployment/FR-580/S1), a branch behind main stays here and says why
# (deployment/FR-580/S2), and a run a seat refused runs here with the refusal as its log's first line
# (deployment/FR-580/S3)
defmodule LagrangeHost.LoopHostPrepushRouteTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @verdict Path.expand("../priv/ansible/roles/loop_host/files/lagrange-verdict", __DIR__)

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    # `mix gatehouse.heavy` is a fake heavy queue: enqueue stores the command for the test to admit and, when
    # $STUB_ROUTE says `route`, ends the run on seat check-178 by calling the ticket's end hook as the queue does.
    "mix" => ~S"""
    #!/bin/sh
    echo "mix $* in $(pwd)" >> "$STUB_LOG"
    if [ "$1" = gatehouse.heavy ]; then
      case "$2" in
        enqueue)
          shift 2
          hook=""
          while [ $# -gt 0 ] && [ "$1" != -- ]; do
            [ "$1" = --end-hook ] && hook="$2"
            shift
          done
          shift
          mkdir -p "$STUB_Q"
          printf '%s\n' "$@" > "$STUB_Q/q1.cmd"
          if [ "$(cat "$STUB_ROUTE" 2>/dev/null)" = route ]; then
            printf '%s\n' "heavy run q1: local 3000 s, check-178 600 s + transport 10 s = 610 s -> check-178" \
              "lane-gate: seat 1 of other runs tree T" "remote-out prepush" > "$STUB_Q/q1.log"
            eval "$hook check-178 $(cat "$STUB_REMOTE_EXIT" 2>/dev/null || echo 0) $STUB_Q/q1.log"
          fi
          echo q1
          ;;
      esac
      exit 0
    fi
    [ "$1 $2" != "gatehouse.run prepush" ] || echo "recorded pass for $(git rev-parse HEAD)" >> "$STUB_LOG"
    exit 0
    """,
    "systemd-run" => ~S|#!/bin/sh
for kv in $(env); do case "$kv" in GATEHOUSE_*=*) unset "${kv%%=*}" ;; esac; done
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) exit 0 ;;
  is-active) exit 1 ;;
esac
|
  }

  @rows [
    %{"name" => "demo", "branch" => "develop", "prepush" => true},
    %{"name" => "other", "branch" => "develop", "prepush" => true}
  ]

  defp seed_other(dir) do
    mirror = Path.join(dir, "srv/git/other.git")
    work = Path.join(dir, "work-other")
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add .), cd: work)
    git(~w(-c user.name=t -c user.email=t@example.com commit -m first), cd: work)
    git(~w(push #{mirror} develop), cd: work)
  end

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
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => @rows,
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp env(dir) do
    [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_Q", Path.join(dir, "queue")},
      {"STUB_ROUTE", Path.join(dir, "route")},
      {"STUB_REMOTE_EXIT", Path.join(dir, "remote-exit")},
      {"PREPUSH_VERDICT", @verdict},
      {"LAGRANGE_VERDICTS", Path.join(dir, "verdicts.jsonl")},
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

  # What the queue does with a run it keeps here or takes back from a seat that refused it: it runs the stored
  # command with its seat's token and the reason.
  defp admit(dir, reason) do
    [cmd | args] =
      dir |> Path.join("queue/q1.cmd") |> File.read!() |> String.split("\n", trim: true)

    route = if reason, do: [{"GATEHOUSE_HEAVY_ROUTE", reason}], else: []

    System.cmd(cmd, args,
      stderr_to_stdout: true,
      env: [{"GATEHOUSE_HEAVY_RUN", "queue-seat-token"} | route ++ env(dir)]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp clone(dir), do: Path.join(home(dir), "prepush/other")
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp run_log(dir, short), do: File.read!(Path.join(logs(dir), "prepush-#{short}.log"))
  defp mirror(dir), do: Path.join(dir, "srv/git/other.git")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp enqueue_line(dir),
    do: Enum.find(log_lines(dir), "", &(&1 =~ "mix gatehouse.heavy enqueue"))

  defp rows(dir),
    do:
      dir
      |> Path.join("verdicts.jsonl")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&JSON.decode!/1)

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      seed_other(dir)
      {out, 0} = converge(dir)
      %{converge_out: out}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    sha = git(~w(rev-parse develop), cd: mirror(dir))
    %{tmp_dir: dir, sha: sha, short: String.slice(sha, 0, 8)}
  end

  describe "deployment/FR-580/S1" do
    @describetag scenario: "deployment/FR-580/S1"

    test "a main run goes to the remote seat and its end hook writes its files",
         %{tmp_dir: dir, sha: sha, short: short} do
      File.write!(Path.join(dir, "route"), "route")

      {out, 0} = helper(dir, ["other", "main", sha])
      assert out =~ "queued q1", out

      enqueue = enqueue_line(dir)
      assert enqueue =~ "--kind prepush", enqueue
      assert enqueue =~ "--branch main --sha #{sha} --repo #{mirror(dir)}", enqueue
      assert enqueue =~ " in #{clone(dir)}", enqueue

      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix (prepush|gatehouse\.run)/)),
             Enum.join(log_lines(dir), "\n")

      assert File.read!(Path.join(logs(dir), "prepush-#{short}.exit")) == "0\n"
      [first | _] = log = dir |> run_log(short) |> String.split("\n")
      assert first =~ ~r/^route: check-178 \(.*-> check-178\)$/, first
      assert "lane-gate: seat 1 of other runs tree T" in log

      assert [
               %{
                 "gate" => "prepush",
                 "status" => "green",
                 "commit" => ^sha,
                 "seat" => "check-178"
               }
             ] = rows(dir)

      {waited, 0} = helper(dir, ["other", "--wait", short])
      assert waited =~ "prepush #{short} passed", waited
    end

    test "a start behind the lagrange-mix shim reads its run id and starts no second run here",
         %{tmp_dir: dir, sha: sha} do
      bin = Path.join(dir, "bin")
      toolchain = Path.join(dir, "toolchain")
      File.mkdir_p!(toolchain)
      File.rename!(Path.join(bin, "mix"), Path.join(toolchain, "mix"))

      write_bins(dir, %{
        "mix" => "#!/bin/sh\nexec #{toolchain}/mix \"$@\" >&2\n",
        "lagrange-as" => "#!/bin/sh\nshift 2\nPATH=#{toolchain}:$PATH\nexport PATH\nexec \"$@\"\n"
      })

      {out, 0} = helper(dir, ["other", "develop", sha])
      assert out =~ ~r/^queued q1$/m, out
      refute File.read!(Path.join(dir, "log")) =~ "gatehouse.run prepush", out
    end

    test "a routed nightly writes a red green-full row naming the seat and the tiers it did not run",
         %{tmp_dir: dir, sha: sha, short: short} do
      File.write!(Path.join(dir, "route"), "route")
      File.write!(Path.join(dir, "remote-exit"), "1")

      {_out, 0} = helper(dir, ["other", "main", sha, "--nightly"])

      assert File.read!(Path.join(logs(dir), "prepush-#{short}.exit")) == "1\n"

      assert [%{"gate" => "green-full", "status" => "red", "seat" => "check-178", "note" => note}] =
               rows(dir)

      assert note == "tiers: not run on check-178"
    end
  end

  describe "deployment/FR-580/S2" do
    @describetag scenario: "deployment/FR-580/S2"

    test "a branch behind main stays here and its log says why", %{
      tmp_dir: dir,
      sha: sha,
      short: short
    } do
      work = Path.join(dir, "work-other")
      File.write!(Path.join(work, "m.txt"), "main moved\n")
      git(~w(add m.txt), cd: work)
      git(~w(-c user.name=t -c user.email=t@example.com commit -q -m main), cd: work)
      git(~w(push -q #{mirror(dir)} HEAD:refs/heads/main), cd: work)
      git(~w(push -q #{mirror(dir)} #{sha}:refs/heads/land/x), cd: work)
      File.write!(Path.join(dir, "route"), "route")

      {out, 0} = helper(dir, ["other", "land/x", sha])
      assert out =~ "queued q1", out
      refute enqueue_line(dir) =~ "--kind", enqueue_line(dir)

      {done, 0} = admit(dir, nil)
      assert done =~ "passed", done

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ ~r/^mix gatehouse\.run prepush .* in #{Regex.escape(clone(dir))}$/)
             )

      [first | _] = dir |> run_log(short) |> String.split("\n")
      assert first == "route: local (the branch is behind main; the merge runs here)"
    end
  end

  describe "deployment/FR-580/S3" do
    @describetag scenario: "deployment/FR-580/S3"

    test "a run a seat refused runs here with the refusal as its log's first line",
         %{tmp_dir: dir, sha: sha, short: short} do
      git(~w(push -q #{mirror(dir)} #{sha}:refs/heads/main), cd: Path.join(dir, "work-other"))
      {_out, 0} = helper(dir, ["other", "main", sha])

      refusal =
        "check-178 refused the run (exit 75: lagrange-lane-gate: 8 idle cores of 32, below the floor of 10)"

      {done, 0} = admit(dir, refusal)
      assert done =~ "passed", done
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix gatehouse\.run prepush /))

      [first | _] = dir |> run_log(short) |> String.split("\n")

      assert first ==
               "route: check-178 refused the run (lagrange-lane-gate: 8 idle cores of 32, below the floor of 10); running here"
    end
  end
end
