# protects: the loop_host play installs the prepush helper and writes an account's settings and clone only for a repository marked prepush, `lagrange-prepush` starts one transient user unit per account that fetches, checks out the sha detached, cleans, installs and proves and returns at once, refuses a second concurrent run, and `--wait` returns the recorded code with the failing lines (deployment/FR-256/S1 to S4), and the converge installs a post-receive hook on that repository's mirror that proves each pushed main and moves green only forward on a pass, writing the log path to a marker on a failure (deployment/FR-258/S1 to S4), and the hook only writes a request that the prepush account's path unit proves (deployment/FR-262/S1 to S7), and every seat clone of every prepush account keeps its recorded passes in one shared group-writable directory per repository (deployment/FR-263/S1 to S3), and the prepush runs since a SINCE it is given, and each account's nightly timer asks lagrange-green.path for a whole proof (deployment/FR-295/S1, S3)
defmodule LagrangeHost.LoopHostPrepushTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  import Bitwise

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  @bins %{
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

  defp group, do: "id" |> System.cmd(["-gn"]) |> elem(0) |> String.trim()
  defp user, do: "id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()

  defp git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ],
        cd: opts[:cd] || "."
      )

    String.trim(out)
  end

  defp seed_mirror(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} develop), cd: work)
    mirror
  end

  defp converge(dir, repos) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "homes"))
    File.touch!(Path.join(dir, "log"))

    include = fn file ->
      %{"ansible.builtin.include_role" => %{"name" => "loop_host", "tasks_from" => file}}
    end

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_loop_group" => group(),
            "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
            "lagrange_loop_mirror_owner" => user(),
            "lagrange_loop_mirror_root_group" => group(),
            "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
            "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
            "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
            "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
            "lagrange_loop_prepush_owner" => user(),
            "lagrange_loop_repos" => repos,
            "lagrange_loop_owner" => @owner
          },
          tasks: [
            include.("accounts_exist.yml"),
            include.("mirrors.yml"),
            include.("checkouts.yml")
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"GIT_CONFIG_SYSTEM", Path.join(dir, "gitconfig")},
        {"GIT_CONFIG_GLOBAL", Path.join(dir, "gitconfig.global")},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp helper(dir, args) do
    System.cmd(Path.join(dir, "bin/lagrange-prepush"), args,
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

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp settings(dir), do: Path.join(home(dir), ".config/lagrange/prepush.env")

  defp clone(dir, seat \\ 1),
    do: Path.join(home(dir), if(seat == 1, do: "prepush/demo", else: "prepush/demo-#{seat}"))

  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp ready(%{tmp_dir: dir}) do
    mirror = seed_mirror(dir)
    {_, 0} = converge(dir, @marked)
    sha = git(~w(rev-parse develop), cd: mirror)
    %{mirror: mirror, sha: sha, short: String.slice(sha, 0, 8)}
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

  describe "deployment/FR-257/S1" do
    @describetag scenario: "deployment/FR-257/S1"
    setup :ready

    test "the settings hold the heavy count and the prepush unit runs with it", %{tmp_dir: dir} do
      assert File.read!(settings(dir)) =~ "PREPUSH_HEAVY_RUNS=2"

      {_, 0} = helper(dir, ["develop"])
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix prepush .* heavy=2$/))
    end
  end

  describe "deployment/FR-257/S2" do
    @describetag scenario: "deployment/FR-257/S2"
    setup :ready

    test "the settings hold keep-going and the prepush unit runs with it", %{tmp_dir: dir} do
      assert File.read!(settings(dir)) =~ "PREPUSH_KEEP_GOING=1"

      {_, 0} = helper(dir, ["develop"])
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix prepush .* keep=1 /))
    end
  end

  describe "deployment/FR-294" do
    setup :ready

    defp proof_slice(dir), do: Path.join(home(dir), ".config/systemd/user/prepush.slice")

    defp work_slice(dir),
      do: Path.join(home(dir), ".config/systemd/user/app.slice.d/10-lagrange.conf")

    @tag scenario: "deployment/FR-294/S1"
    test "S1 the converge weighs the proof slice ten to one over app.slice, and settles",
         %{tmp_dir: dir} do
      proof = File.read!(proof_slice(dir))
      work = File.read!(work_slice(dir))

      for body <- [proof, work], do: assert(body =~ ~r/^\[Slice\]$/m, body)
      assert proof =~ ~r/^CPUWeight=1000$/m, proof
      assert proof =~ ~r/^IOWeight=1000$/m, proof
      assert work =~ ~r/^CPUWeight=100$/m, work
      assert work =~ ~r/^IOWeight=100$/m, work
      refute Path.basename(proof_slice(dir), ".slice") =~ "-"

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

  defp push_main(dir, sha \\ "develop") do
    {out, 0} =
      System.cmd("git", ["push", Path.join(dir, "srv/git/demo.git"), "#{sha}:refs/heads/main"],
        cd: Path.join(dir, "work"),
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

    run_unit(dir)
    out
  end

  defp request(mirror), do: Path.join(mirror, "lagrange-green-request")

  defp run_unit(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")

    if File.exists?(request(mirror)) do
      sha = mirror |> request() |> File.read!() |> String.trim()
      bin = Path.join(dir, "bin")

      Task.start(fn ->
        System.cmd(
          Path.join(bin, "lagrange-green"),
          [mirror, sha, Path.join(bin, "lagrange-prepush")],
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
            {"PATH", bin <> ":" <> System.get_env("PATH")}
          ]
        )
      end)
    end
  end

  defp await(fun, tries \\ 100) do
    cond do
      fun.() ->
        :ok

      tries == 0 ->
        flunk("the background proof did not settle")

      true ->
        receive do
        after
          100 -> await(fun, tries - 1)
        end
    end
  end

  defp green(mirror) do
    case System.cmd(
           "git",
           ["--git-dir", mirror, "rev-parse", "-q", "--verify", "refs/heads/green"],
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp marker(mirror), do: Path.join(mirror, "lagrange-green-failed")

  describe "deployment/FR-258/S1" do
    @describetag scenario: "deployment/FR-258/S1"

    test "the converge installs the proof helper and the hook, and settles", %{
      tmp_dir: dir
    } do
      mirror = seed_mirror(dir)
      {out, 0} = converge(dir, @marked)

      hook = Path.join(mirror, "hooks/post-receive")
      body = File.read!(hook)
      assert File.exists?(Path.join(dir, "bin/lagrange-green")), out
      assert body =~ "refs/heads/main", body
      assert body =~ "lagrange-green-request", body
      assert (File.stat!(hook).mode &&& 0o111) != 0

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    test "a repository not marked prepush gets no hook", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      {out, 0} = converge(dir, @plain)

      refute File.exists?(Path.join(mirror, "hooks/post-receive")), out
    end
  end

  describe "deployment/FR-258/S2" do
    @describetag scenario: "deployment/FR-258/S2"
    setup :ready

    test "a push of main starts the proof and a pass creates green at the sha",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      push_main(dir)

      await(fn -> green(mirror) == sha end)
      assert File.exists?(Path.join(logs(dir), "prepush-#{String.slice(sha, 0, 8)}.exit"))
      refute File.exists?(marker(mirror))
    end

    test "a push of another branch starts no proof", %{tmp_dir: dir, mirror: mirror, sha: sha} do
      {_, 0} =
        System.cmd("git", ["push", mirror, "develop:refs/heads/feature"],
          cd: Path.join(dir, "work"),
          stderr_to_stdout: true,
          env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}]
        )

      push_main(dir)
      await(fn -> green(mirror) == sha end)

      assert Enum.count(log_lines(dir), &(&1 =~ "systemd-run")) == 1
    end
  end

  describe "deployment/FR-258/S3" do
    @describetag scenario: "deployment/FR-258/S3"
    setup :ready

    test "a failed proof leaves green and writes the log path to the marker",
         %{tmp_dir: dir, mirror: mirror, sha: sha, short: short} do
      File.touch!(Path.join(dir, "mix_fails"))
      push_main(dir)

      await(fn -> File.exists?(marker(mirror)) end)
      assert File.read!(marker(mirror)) =~ "#{sha}\t#{logs(dir)}/prepush-#{short}.log"
      assert green(mirror) == nil
    end

    test "a pass after a failure clears the marker", %{tmp_dir: dir, mirror: mirror, sha: sha} do
      File.write!(marker(mirror), "0000000\tlog\n")
      push_main(dir)

      await(fn -> green(mirror) == sha end)
      refute File.exists?(marker(mirror))
    end
  end

  describe "deployment/FR-258/S4" do
    @describetag scenario: "deployment/FR-258/S4"
    setup :ready

    test "a green that is not an ancestor of the proved sha stays, and the marker says so",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      other = git(~w(commit-tree -m other develop^{tree}), cd: Path.join(dir, "work"))
      git(~w(push #{mirror} #{other}:refs/heads/green), cd: Path.join(dir, "work"))
      push_main(dir)

      await(fn -> File.exists?(marker(mirror)) end)
      assert File.read!(marker(mirror)) =~ "not an ancestor", File.read!(marker(mirror))
      assert green(mirror) == other
      assert other != sha
    end

    test "a green that is an ancestor moves forward", %{tmp_dir: dir, mirror: mirror, sha: first} do
      work = Path.join(dir, "work")
      File.write!(Path.join(work, "mix.lock"), "%{a: 1}\n")
      git(~w(commit -am second), cd: work)
      second = git(~w(rev-parse HEAD), cd: work)
      git(~w(update-ref refs/heads/green #{first}), cd: mirror)
      git(~w(push #{mirror} develop), cd: work)
      push_main(dir, second)

      await(fn -> green(mirror) == second end)
    end
  end

  describe "deployment/FR-258/S2 a covered sha" do
    @describetag scenario: "deployment/FR-258/S2"

    @serial_helper ~S"""
    #!/bin/sh
    busy="$STUB_BUSY"
    if [ "$1" = main ]; then
      [ -e "$busy" ] && { echo "still running"; exit 2; }
      echo "$2" >> "$STUB_PROVED"
      touch "$busy"
      exit 0
    fi
    sleep 1
    rm -f "$busy"
    """

    defp green_run(dir, mirror, helper, sha) do
      Task.async(fn ->
        System.cmd(
          Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-green"),
          [mirror, sha, helper],
          stderr_to_stdout: true,
          env: [
            {"STUB_BUSY", Path.join(dir, "busy")},
            {"STUB_PROVED", Path.join(dir, "proved")},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
          ]
        )
      end)
    end

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      work = Path.join(dir, "work")
      first = git(~w(rev-parse develop), cd: mirror)
      File.write!(Path.join(work, "mix.lock"), "%{a: 1}\n")
      git(~w(commit -am second), cd: work)
      second = git(~w(rev-parse HEAD), cd: work)
      git(~w(push #{mirror} develop), cd: work)
      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      helper = Path.join(bin, "helper")
      File.write!(helper, @serial_helper)
      File.chmod!(helper, 0o755)
      git(~w(update-ref refs/heads/main #{first}), cd: mirror)
      %{mirror: mirror, helper: helper, first: first, second: second}
    end

    test "a run for a sha green already covers proves nothing and writes no marker",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first, second: second} do
      git(~w(update-ref refs/heads/main #{second}), cd: mirror)
      git(~w(update-ref refs/heads/green #{second}), cd: mirror)

      assert {_, 0} = Task.await(green_run(dir, mirror, helper, first), 30_000)
      refute File.exists?(Path.join(dir, "proved"))
      refute File.exists?(marker(mirror))
      assert green(mirror) == second
    end
  end

  describe "deployment/FR-262/S6 S8 S9 a running proof is never cancelled and main is coalesced" do
    @describetag scenario: "deployment/FR-262/S6"

    @slow_helper ~S"""
    #!/bin/sh
    case "$1" in
      --cancel)
        echo "$2" >> "$STUB_CANCELLED"
        exit 0 ;;
      --wait)
        n=$(cat "$STUB_DIR/advanced" 2>/dev/null || echo 0)
        if [ "$n" -lt "${STUB_ADVANCE:-0}" ]; then
          echo $((n+1)) > "$STUB_DIR/advanced"
          git --git-dir="$STUB_MIRROR" update-ref refs/heads/main \
            "$(git --git-dir="$STUB_MIRROR" commit-tree -m next -p main main^{tree})"
        fi
        sleep "$STUB_PROOF_SECONDS"
        if [ -n "$STUB_FAIL_FIRST" ] && [ ! -e "$STUB_DIR/failed" ]; then
          touch "$STUB_DIR/failed"
          echo "prepush $2 failed with 1; log /x"
          exit 1
        fi
        exit 0 ;;
      *)
        echo "$2" >> "$STUB_PROVED"
        touch "$STUB_DIR/started-$(echo "$2" | cut -c1-8)"
        exit 0 ;;
    esac
    """

    defp slow_run(dir, mirror, helper, sha, seconds, advance \\ "0", fail_first \\ "") do
      Task.async(fn ->
        System.cmd(
          Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-green"),
          [mirror, sha, helper],
          stderr_to_stdout: true,
          env: [
            {"STUB_DIR", dir},
            {"STUB_PROOF_SECONDS", seconds},
            {"STUB_ADVANCE", advance},
            {"STUB_FAIL_FIRST", fail_first},
            {"STUB_MIRROR", mirror},
            {"STUB_CANCELLED", Path.join(dir, "cancelled")},
            {"STUB_PROVED", Path.join(dir, "proved")},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
          ]
        )
      end)
    end

    defp lines(dir, name) do
      case File.read(Path.join(dir, name)) do
        {:ok, body} -> String.split(body, "\n", trim: true)
        _ -> []
      end
    end

    defp started(dir, sha), do: File.exists?(Path.join(dir, "started-#{String.slice(sha, 0, 8)}"))

    defp child(mirror, parent, label) do
      git(["commit-tree", "-m", label, "-p", parent, "#{parent}^{tree}"], cd: mirror)
    end

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      first = git(~w(rev-parse develop), cd: mirror)
      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      helper = Path.join(bin, "helper")
      File.write!(helper, @slow_helper)
      File.chmod!(helper, 0o755)
      git(~w(update-ref refs/heads/main #{first}), cd: mirror)
      %{mirror: mirror, helper: helper, first: first}
    end

    test "main moving to a descendant during the proof does not cancel it",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first} do
      second = child(mirror, first, "second")
      a = slow_run(dir, mirror, helper, first, "2")
      await(fn -> started(dir, first) end)
      git(~w(update-ref refs/heads/main #{second}), cd: mirror)

      assert {_, 0} = Task.await(a, 30_000)
      assert lines(dir, "cancelled") == []
      assert first in lines(dir, "proved")
      refute File.exists?(marker(mirror))
    end

    test "main unchanged until the end proves as before",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first} do
      assert {_, 0} = Task.await(slow_run(dir, mirror, helper, first, "0"), 30_000)
      assert lines(dir, "cancelled") == []
      assert lines(dir, "proved") == [first]
      assert green(mirror) == first
    end

    @tag scenario: "deployment/FR-262/S8"
    test "S8 after the proof the newest main is proved and the shas between are not",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first} do
      second = child(mirror, first, "second")
      third = child(mirror, second, "third")
      a = slow_run(dir, mirror, helper, first, "2")
      await(fn -> started(dir, first) end)
      git(~w(update-ref refs/heads/main #{second}), cd: mirror)
      git(~w(update-ref refs/heads/main #{third}), cd: mirror)

      assert {_, 0} = Task.await(a, 30_000)
      assert lines(dir, "proved") == [first, third]
      assert green(mirror) == third
      refute File.exists?(marker(mirror))
    end

    @tag scenario: "deployment/FR-262/S10"
    test "S10 a failed proof is followed by the proof of the newest main",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first} do
      assert {_, 0} = Task.await(slow_run(dir, mirror, helper, first, "0", "1", "1"), 60_000)
      main = git(~w(rev-parse refs/heads/main), cd: mirror)
      assert lines(dir, "proved") == [first, main]
      assert green(mirror) == main
      refute File.exists?(marker(mirror))
    end

    @tag scenario: "deployment/FR-262/S9"
    test "S9 green moves although main moves faster than a proof",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first} do
      assert {_, 0} = Task.await(slow_run(dir, mirror, helper, first, "0", "4"), 60_000)
      proved = lines(dir, "proved")
      assert lines(dir, "cancelled") == []
      assert length(proved) == 5
      assert green(mirror) == List.last(proved)
      assert green(mirror) == git(~w(rev-parse refs/heads/main), cd: mirror)
      refute File.exists?(marker(mirror))
    end
  end

  describe "deployment/FR-262/S7 a sha with a verdict is not proved again" do
    @describetag scenario: "deployment/FR-262/S7"

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      work = Path.join(dir, "work")
      first = git(~w(rev-parse develop), cd: mirror)
      File.write!(Path.join(work, "mix.lock"), "%{a: 1}\n")
      git(~w(commit -qam second), cd: work)
      second = git(~w(rev-parse HEAD), cd: work)
      git(~w(push #{mirror} develop), cd: work)
      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      helper = Path.join(bin, "helper")

      File.write!(helper, """
      #!/bin/sh
      if [ "$1" = main ]; then echo "$2" >> "$STUB_PROVED"; exit 0; fi
      exit 0
      """)

      File.chmod!(helper, 0o755)
      git(~w(update-ref refs/heads/main #{first}), cd: mirror)
      %{mirror: mirror, helper: helper, first: first, second: second}
    end

    defp verdict_run(dir, mirror, helper, sha) do
      System.cmd(
        Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-green"),
        [mirror, sha, helper],
        stderr_to_stdout: true,
        env: [
          {"STUB_PROVED", Path.join(dir, "proved")},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ]
      )
    end

    test "a failed sha requested again is not proved again",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first} do
      File.write!(marker(mirror), "#{first}\t/x/log\n")

      assert {_, 0} = verdict_run(dir, mirror, helper, first)
      refute File.exists?(Path.join(dir, "proved"))
      assert File.read!(marker(mirror)) == "#{first}\t/x/log\n"
      assert green(mirror) == nil
      refute File.exists?(Path.join(mirror, "lagrange-green.lock"))
    end

    test "a sha that already moved green is not proved again",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first} do
      git(~w(update-ref refs/heads/green #{first}), cd: mirror)

      assert {_, 0} = verdict_run(dir, mirror, helper, first)
      refute File.exists?(Path.join(dir, "proved"))
    end

    test "a pass whose swap on green loses to green moved to the sha writes no marker",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first} do
      real = System.find_executable("git")
      raced = Path.join(dir, "raced")

      File.write!(Path.join(dir, "bin/git"), """
      #!/bin/sh
      if [ "$2 $3" = "update-ref refs/heads/green" ] && [ ! -e '#{raced}' ]; then
        touch '#{raced}'
        '#{real}' "$1" update-ref refs/heads/green "$4"
      fi
      exec '#{real}' "$@"
      """)

      File.chmod!(Path.join(dir, "bin/git"), 0o755)

      assert {_, 0} = verdict_run(dir, mirror, helper, first)
      assert File.exists?(raced)
      assert green(mirror) == first
      refute File.exists?(marker(mirror))
    end

    test "a new sha is proved although an older sha failed",
         %{tmp_dir: dir, mirror: mirror, helper: helper, first: first, second: second} do
      File.write!(marker(mirror), "#{first}\t/x/log\n")
      git(~w(update-ref refs/heads/main #{second}), cd: mirror)

      assert {_, 0} = verdict_run(dir, mirror, helper, second)
      assert File.read!(Path.join(dir, "proved")) == second <> "\n"
      assert green(mirror) == second
      refute File.exists?(marker(mirror))
    end
  end

  describe "deployment/FR-262/S5" do
    @describetag scenario: "deployment/FR-262/S5"

    @seat_helper ~S"""
    #!/bin/sh
    if [ "$1" = main ]; then
      echo "$2" >> "$STUB_STARTS"
      if [ -n "$STUB_REFUSAL" ] && [ ! -e "$STUB_FREED" ]; then
        echo "$STUB_REFUSAL"
        exit 2
      fi
      exit 0
    fi
    echo "$2" >> "$STUB_WAITS"
    touch "$STUB_FREED"
    exit 0
    """

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      sha = git(~w(rev-parse develop), cd: mirror)
      git(~w(update-ref refs/heads/main #{sha}), cd: mirror)
      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      helper = Path.join(bin, "helper")
      File.write!(helper, @seat_helper)
      File.chmod!(helper, 0o755)
      %{mirror: mirror, helper: helper, sha: sha}
    end

    defp seat_run(dir, mirror, helper, sha, refusal) do
      System.cmd(
        Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-green"),
        [mirror, sha, helper],
        stderr_to_stdout: true,
        env: [
          {"STUB_STARTS", Path.join(dir, "starts")},
          {"STUB_WAITS", Path.join(dir, "waits")},
          {"STUB_FREED", Path.join(dir, "freed")},
          {"STUB_REFUSAL", refusal},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ]
      )
    end

    test "a start refused for busy seats waits for the running proof and starts again",
         %{tmp_dir: dir, mirror: mirror, helper: helper, sha: sha} do
      busy =
        "lagrange-prepush: all 1 seats of loop are busy: lagrange-prepush-0a1b2c3d still " <>
          "running; wait for one with 'lagrange-prepush --wait SHORTSHA' or stop one"

      assert {_, 0} = seat_run(dir, mirror, helper, sha, busy)
      assert File.read!(Path.join(dir, "waits")) =~ "0a1b2c3d\n"
      assert length(String.split(File.read!(Path.join(dir, "starts")), "\n", trim: true)) == 2
      assert green(mirror) == sha
      refute File.exists?(marker(mirror))
    end

    test "a start refused for another reason still writes the marker",
         %{tmp_dir: dir, mirror: mirror, helper: helper, sha: sha} do
      assert {_, 1} = seat_run(dir, mirror, helper, sha, "lagrange-prepush: no clone at /x")
      refute File.exists?(Path.join(dir, "waits"))
      assert File.read!(marker(mirror)) =~ "#{sha}\tstart refused: lagrange-prepush: no clone"
      assert green(mirror) == nil
    end
  end

  describe "deployment/FR-262" do
    @describetag scenario: "deployment/FR-262"
    setup :ready

    defp push_only(dir, sha \\ "develop") do
      {_, 0} =
        System.cmd(
          "git",
          ["push", Path.join(dir, "srv/git/demo.git"), "#{sha}:refs/heads/main"],
          cd: Path.join(dir, "work"),
          stderr_to_stdout: true,
          env: [
            {"GIT_CONFIG_GLOBAL", "/dev/null"},
            {"GIT_CONFIG_SYSTEM", "/dev/null"},
            {"STUB_LOG", Path.join(dir, "log")},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
          ]
        )
    end

    test "S1 a push as another user writes the request and starts nothing",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      push_only(dir)

      assert File.read!(request(mirror)) == sha <> "\n"
      assert (File.stat!(request(mirror)).mode &&& 0o020) != 0
      assert Path.wildcard(request(mirror) <> ".*") == []
      refute File.exists?(marker(mirror))
      assert green(mirror) == nil
      assert log_lines(dir) |> Enum.filter(&(&1 =~ "systemd-run" or &1 =~ "mix prepush")) == []
    end

    test "S1 a push of another branch writes no request", %{tmp_dir: dir, mirror: mirror} do
      {_, 0} =
        System.cmd("git", ["push", mirror, "develop:refs/heads/feature"],
          cd: Path.join(dir, "work"),
          stderr_to_stdout: true,
          env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}]
        )

      refute File.exists?(request(mirror))
    end

    test "S2 a request that cannot be written sets the marker and the push still succeeds",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      File.mkdir!(request(mirror))
      push_only(dir)

      assert File.ls!(request(mirror)) == []
      assert File.read!(marker(mirror)) =~ "#{sha}\trequest not written: "
      assert Path.wildcard(request(mirror) <> ".*") == []
    end

    test "S4 a push during a running proof is proven after it", %{tmp_dir: dir, mirror: mirror} do
      units = Path.join(home(dir), ".config/systemd/user")

      "ExecStart=" <> command =
        units
        |> Path.join("lagrange-green.service")
        |> File.read!()
        |> String.split("\n")
        |> Enum.find(&String.starts_with?(&1, "ExecStart="))

      stub = Path.join(dir, "green-stub")
      calls = Path.join(dir, "green-calls")

      File.write!(stub, """
      #!/bin/sh
      echo "$2" >> #{calls}
      [ "$(wc -l < #{calls})" -eq 1 ] && echo second > #{request(mirror)}
      exit 0
      """)

      File.chmod!(stub, 0o755)
      File.write!(request(mirror), "first\n")
      green = Path.join(dir, "bin/lagrange-green")

      {_, 0} =
        System.cmd("sh", ["-c", String.replace(command, green, stub)], stderr_to_stdout: true)

      assert File.read!(calls) == "first\nsecond\n"
    end

    @tag scenario: "deployment/FR-262/S3"
    test "S3 the converge writes the path and service units, enables the path, and settles",
         %{tmp_dir: dir, mirror: mirror} do
      units = Path.join(home(dir), ".config/systemd/user")
      path = File.read!(Path.join(units, "lagrange-green.path"))
      service = File.read!(Path.join(units, "lagrange-green.service"))

      assert path =~ "PathChanged=#{request(mirror)}", path
      assert path =~ "WantedBy=paths.target", path
      assert service =~ "Type=oneshot", service
      assert service =~ Path.join(dir, "bin/lagrange-green"), service
      assert service =~ mirror, service
      assert service =~ Path.join(dir, "bin/lagrange-prepush"), service

      assert File.read_link!(Path.join(units, "paths.target.wants/lagrange-green.path")) ==
               "../lagrange-green.path"

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-263" do
    @describetag scenario: "deployment/FR-263"
    setup :ready

    @stores ~w(passes skipped failed durations steady)

    defp shared(dir), do: Path.join(dir, "srv/git/demo.passes")
    defp store(dir, seat, name), do: Path.join(clone(dir, seat), ".git/lagrange-test-#{name}")

    defp two_seats(%{tmp_dir: dir, short: short}) do
      {_, 0} = helper(dir, ["develop"])
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")
      {_, 0} = helper(dir, ["develop"])
      :ok
    end

    @tag scenario: "deployment/FR-263/S1"
    test "S1 the converge makes one group-writable setgid directory per repository",
         %{tmp_dir: dir} do
      assert File.dir?(shared(dir))
      stat = File.stat!(shared(dir))
      assert (stat.mode &&& 0o7777) == 0o2775
      assert File.read!(settings(dir)) =~ "PREPUSH_PASSES=#{shared(dir)}"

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
        assert File.read_link!(link) == Path.join(shared(dir), name)
        assert File.dir?(link)
      end

      File.touch!(Path.join(store(dir, 1, "passes"), "key1"))
      assert File.regular?(Path.join(store(dir, 2, "passes"), "key1"))
      assert File.regular?(Path.join(shared(dir), "passes/key1"))
    end

    @tag scenario: "deployment/FR-263/S3"
    test "S3 an existing real store is merged into the shared one, then replaced by the link",
         %{tmp_dir: dir, short: short} do
      File.mkdir_p!(store(dir, 1, "passes"))
      File.write!(Path.join(store(dir, 1, "passes"), "old1"), "")
      File.mkdir_p!(Path.join(shared(dir), "passes"))
      File.write!(Path.join(shared(dir), "passes/new1"), "")
      File.mkdir_p!(store(dir, 1, "durations"))
      File.write!(Path.join(store(dir, 1, "durations"), "d1"), "x")

      {_, 0} = helper(dir, ["develop"])

      assert {:ok, %File.Stat{type: :symlink}} = File.lstat(store(dir, 1, "passes"))
      assert File.regular?(Path.join(shared(dir), "passes/old1"))
      assert File.regular?(Path.join(shared(dir), "passes/new1"))
      assert File.read!(Path.join(shared(dir), "durations/d1")) == "x"

      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")
      File.write!(Path.join(dir, "active"), "")
      {_, 0} = helper(dir, ["develop"])
      assert File.regular?(Path.join(store(dir, 1, "passes"), "old1"))
    end
  end

  describe "deployment/FR-295" do
    setup :ready

    defp full_request(mirror), do: Path.join(mirror, "lagrange-green-full-request")

    defp exec_start(dir, unit) do
      "ExecStart=" <> command =
        home(dir)
        |> Path.join(".config/systemd/user/#{unit}")
        |> File.read!()
        |> String.split("\n")
        |> Enum.find(&String.starts_with?(&1, "ExecStart="))

      command
    end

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

    @tag scenario: "deployment/FR-295/S3"
    test "S3 the converge writes the nightly timer, enables it, watches its request, and settles",
         %{tmp_dir: dir, mirror: mirror} do
      units = Path.join(home(dir), ".config/systemd/user")
      timer = File.read!(Path.join(units, "lagrange-green-full.timer"))
      path = File.read!(Path.join(units, "lagrange-green.path"))

      assert timer =~ "OnCalendar=*-*-* 03:00:00", timer
      assert timer =~ "Persistent=true", timer
      assert timer =~ "WantedBy=timers.target", timer
      assert path =~ "PathChanged=#{request(mirror)}", path
      assert path =~ "PathChanged=#{full_request(mirror)}", path

      assert File.read_link!(Path.join(units, "timers.target.wants/lagrange-green-full.timer")) ==
               "../lagrange-green-full.timer"

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-295/S3"
    test "S3 the timer service writes the request, and the green service runs once for it",
         %{tmp_dir: dir, mirror: mirror} do
      {_, 0} =
        System.cmd("sh", ["-c", exec_start(dir, "lagrange-green-full.service")],
          stderr_to_stdout: true
        )

      assert File.read!(full_request(mirror)) == "whole\n"
      inode = File.stat!(full_request(mirror)).inode

      {_, 0} =
        System.cmd("sh", ["-c", exec_start(dir, "lagrange-green-full.service")],
          stderr_to_stdout: true
        )

      assert File.stat!(full_request(mirror)).inode == inode

      stub = Path.join(dir, "green-stub")
      calls = Path.join(dir, "green-calls")
      File.write!(stub, "#!/bin/sh\necho \"$2\" >> #{calls}\nexit 0\n")
      File.chmod!(stub, 0o755)

      command =
        String.replace(
          exec_start(dir, "lagrange-green.service"),
          Path.join(dir, "bin/lagrange-green"),
          stub
        )

      {_, 0} = System.cmd("sh", ["-c", command], stderr_to_stdout: true)

      assert File.read!(calls) == "\n"
    end
  end
end
