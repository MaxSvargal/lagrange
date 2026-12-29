defmodule LagrangeHost.UnitRestartFixture do
  @moduledoc """
  The stub host a converge of a loop checkout runs against, and the log of
  what it called (`deployment/FR-284`).
  """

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

  def git(args, opts \\ []) do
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
  def home(dir, name), do: Path.join([dir, "homes", name])

  def seed_mirror(dir) do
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

  def advance_mirror(dir) do
    work = Path.join(dir, "work")
    File.write!(Path.join(work, "next"), "new\n")
    git(~w(add next), cd: work)
    git(~w(commit -m next), cd: work)
    git(~w(push #{Path.join(dir, "srv/git/demo.git")} develop), cd: work)
  end

  def unit_file(dir) do
    path = Path.join(home(dir, "dev1"), ".config/systemd/user/#{@unit}")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "[Service]\n")
  end

  def converge(dir, owner, opts \\ []) do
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
            "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
            "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
            "lagrange_loop_prepush_owner" => user(),
            "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
            "lagrange_loop_watch_units" => Path.join(dir, "systemd"),
            "lagrange_loop_slice_units" => Path.join(dir, "systemd"),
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

  def log(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  def count(dir, pattern), do: dir |> log() |> Enum.count(&(&1 =~ pattern))
  def restarts(dir), do: count(dir, ~r/^systemctl --user restart #{@unit}/)
  def setups(dir), do: count(dir, "lagrange.loop setup")

  def unit, do: @unit
  def owner, do: @owner

  def prepare(dir) do
    seed_mirror(dir)
    unit_file(dir)
    {_, 0} = converge(dir, @owner)
    :ok
  end
end
