# protects: the loop_host play installs the prepush helper and writes an account's settings and clone only for a repository marked prepush, `lagrange-prepush` starts one transient user unit per account that fetches, checks out the sha detached, cleans, installs and proves and returns at once, refuses a second concurrent run, and `--wait` returns the recorded code with the failing lines (deployment/FR-256/S1 to S4)
defmodule LagrangeHost.LoopHostPrepushTest do
  use ExUnit.Case, async: false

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
echo "mix $* in $(pwd) at $(git rev-parse HEAD 2>/dev/null) docker=$DOCKER_HOST heavy=$GATEHOUSE_HEAVY_RUNS" >> "$STUB_LOG"
if [ "$1" = prepush ] && [ -e "$STUB_MIX_FAIL" ]; then echo "** (Mix) gate refused: boom error"; echo "all fine here"; exit 1; fi
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
echo "systemd-run unit=$unit in $(pwd)" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) [ -s "$STUB_ACTIVE" ] && echo "$(cat "$STUB_ACTIVE") loaded active running prepush" ;;
  is-active) [ -s "$STUB_ACTIVE" ] && [ "$4" = "$(cat "$STUB_ACTIVE")" ] ;;
esac
|
  }

  @accounts [%{"name" => "dev1", "repos" => ["demo"]}]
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
            "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
            "lagrange_loop_prepush_owner" => user(),
            "lagrange_loop_repos" => repos,
            "lagrange_loop_accounts" => @accounts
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
  defp clone(dir), do: Path.join(home(dir), "prepush/demo")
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

  describe "deployment/FR-257/S1" do
    @describetag scenario: "deployment/FR-257/S1"
    setup :ready

    test "the settings hold the heavy count and the prepush unit runs with it", %{tmp_dir: dir} do
      assert File.read!(settings(dir)) =~ "PREPUSH_HEAVY_RUNS=2"

      {_, 0} = helper(dir, ["develop"])
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix prepush .* heavy=2$/))
    end
  end

  describe "deployment/FR-256/S3" do
    @describetag scenario: "deployment/FR-256/S3"
    setup :ready

    test "a start while a unit is active is refused, naming it, and starts nothing",
         %{tmp_dir: dir} do
      File.write!(Path.join(dir, "active"), "lagrange-prepush-deadbeef\n")

      {out, code} = helper(dir, ["develop"])

      assert code != 0
      assert out =~ "lagrange-prepush-deadbeef is still running", out
      refute Enum.any?(log_lines(dir), &(&1 =~ "systemd-run"))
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
end
