# protects: a converge that moves a loop checkout's HEAD or runs its setup restarts the running unit once after a daemon-reload, leaves a stopped unit to the enable step and a quiet converge alone, and names a failed restart without failing (deployment/FR-284/S1 to S4)
defmodule LagrangeHost.LoopHostUnitRestartTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @unit "lagrange-loop-demo.service"
  @owner %{"name" => "dev1"}

  @bins %{
    "getent" => ~S|#!/bin/sh
case "$1" in
  group) echo "$2:x:$(id -g):" ;;
  *) echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh" ;;
esac
|,
    "lagrange-as" => ~S|#!/bin/sh
export STUB_USER="$2"
shift 2
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
|,
    "systemctl" => ~S{#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
cmd=$2
shift 2
for unit; do
  case "$unit" in -*) continue ;; esac
  state="$STUB_HOMES/on.$STUB_USER.$unit"
  case "$cmd" in
    is-enabled | is-active) [ -e "$state" ] || exit 1 ;;
    enable) touch "$state" ;;
    disable) rm -f "$state" ;;
    restart) if [ -e "$STUB_RESTART_FAIL" ]; then echo "Job for $unit failed" >&2; exit 1; fi ;;
  esac
done
}
  }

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

  defp group, do: "id" |> System.cmd(["-gn"]) |> elem(0) |> String.trim()
  defp user, do: "id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()
  defp home(dir, name), do: Path.join([dir, "homes", name])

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
  end

  defp advance_mirror(dir) do
    work = Path.join(dir, "work")
    File.write!(Path.join(work, "next"), "new\n")
    git(~w(add next), cd: work)
    git(~w(commit -m next), cd: work)
    git(~w(push #{Path.join(dir, "srv/git/demo.git")} develop), cd: work)
  end

  defp unit_file(dir) do
    path = Path.join(home(dir, "dev1"), ".config/systemd/user/#{@unit}")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "[Service]\n")
  end

  defp converge(dir, owner, opts \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "homes"))
    File.mkdir_p!(Path.join(dir, "sudoers.d"))
    File.touch!(Path.join(dir, "log"))
    fail = Path.join(dir, "restart_fails")
    if opts[:restart_fails], do: File.touch!(fail), else: File.rm(fail)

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
            "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
            "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
            "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
            "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
            "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
            "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
            "lagrange_loop_prepush_owner" => user(),
            "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
            "lagrange_loop_repos" => [
              %{"name" => "demo", "branch" => "develop", "watch" => true}
            ],
            "lagrange_loop_owner" => owner,
            "lagrange_loop_claude_accounts" => [],
            "lagrange_loop_retired" => []
          },
          tasks: Enum.map(~w(accounts_exist.yml mirrors.yml checkouts.yml), include)
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml) ++
        if(opts[:check], do: ["--check"], else: []),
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
        {"STUB_RESTART_FAIL", fail},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp log(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp count(dir, pattern), do: dir |> log() |> Enum.count(&(&1 =~ pattern))
  defp restarts(dir), do: count(dir, ~r/^systemctl --user restart #{@unit}/)
  defp setups(dir), do: count(dir, "lagrange.loop setup")

  setup %{tmp_dir: dir} do
    seed_mirror(dir)
    unit_file(dir)
    {_, 0} = converge(dir, @owner)
    :ok
  end

  describe "deployment/FR-284/S1" do
    @describetag scenario: "deployment/FR-284/S1"

    test "a moved checkout restarts the running unit once, after a daemon-reload", %{tmp_dir: dir} do
      assert restarts(dir) == 0
      advance_mirror(dir)
      checkout = Path.join(home(dir, "dev1"), "loops/demo")

      {out, 0} = converge(dir, @owner)

      assert restarts(dir) == 1, out
      green = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/demo.git"))
      assert git(~w(rev-parse HEAD), cd: checkout) == green
      assert {_, 1} = System.cmd("git", ~w(symbolic-ref -q HEAD), cd: checkout)

      calls = dir |> log() |> Enum.filter(&(&1 =~ ~r/daemon-reload|restart/))
      assert [reload, restart] = Enum.take(calls, -2)
      assert reload =~ "daemon-reload"
      assert restart =~ "restart #{@unit}"

      {out, 0} = converge(dir, @owner)

      assert restarts(dir) == 1, out
    end
  end

  describe "deployment/FR-284/S2" do
    @describetag scenario: "deployment/FR-284/S2"

    test "a setup that ran restarts the running unit", %{tmp_dir: dir} do
      before = setups(dir)

      {out, 0} = converge(dir, Map.put(@owner, "lanes", 5))

      assert setups(dir) == before + 1, out
      assert restarts(dir) == 1, out
    end
  end

  describe "deployment/FR-284/S3" do
    @describetag scenario: "deployment/FR-284/S3"

    test "a stopped unit is enabled and never restarted", %{tmp_dir: dir} do
      File.rm!(Path.join(dir, "homes/on.dev1.#{@unit}"))
      advance_mirror(dir)
      starts = count(dir, ~r/^systemctl --user enable --now/)

      {out, 0} = converge(dir, @owner)

      assert count(dir, ~r/^systemctl --user enable --now/) == starts + 1, out
      assert restarts(dir) == 0, out
    end

    test "a quiet converge touches nothing", %{tmp_dir: dir} do
      reloads = count(dir, ~r/daemon-reload/)

      {out, 0} = converge(dir, @owner)

      assert restarts(dir) == 0, out
      assert count(dir, ~r/daemon-reload/) == reloads, out
    end

    test "a check run restarts nothing", %{tmp_dir: dir} do
      advance_mirror(dir)

      {out, 0} = converge(dir, @owner, check: true)

      assert restarts(dir) == 0, out
    end
  end

  describe "deployment/FR-284/S4" do
    @describetag scenario: "deployment/FR-284/S4"

    test "a failed restart is named and does not fail the converge", %{tmp_dir: dir} do
      advance_mirror(dir)

      {out, 0} = converge(dir, @owner, restart_fails: true)

      assert out =~ ~r/warning: the loop unit #{@unit} of dev1[^"]*Job for #{@unit} failed/s, out
    end
  end
end
