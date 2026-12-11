# protects: the loop_host play registers every checkout of the owner in ~/.config/lagrange/seat-repos and installs the daily lagrange-seat-prune timer and service that run `mix gatehouse.seat.prune` in the first checkout, enables it through the user manager, and a second converge changes nothing (testing/FR-1342)
# protects: deployment/FR-1622 the same converge installs and enables each account's lagrange-worktree-sweep timer over the lane, train and loop worktree roots
defmodule LagrangeHost.LoopHostSeatPruneTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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
echo "${LAGRANGE_TOPOLOGY_CONTAINER:+LAGRANGE_TOPOLOGY_CONTAINER=$LAGRANGE_TOPOLOGY_CONTAINER }mix $* at $(git rev-parse HEAD 2>/dev/null)" >> "$STUB_LOG"
[ -s "$STUB_MIX_FAIL" ] && [ "$1" = "$(cat "$STUB_MIX_FAIL")" ] && { echo "** (Mix) $1 failed"; exit 1; }
exit 0
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
echo "systemd-run" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
case "$2" in is-active) exit 3 ;; esac
exit 0
|
  }

  @owner %{"name" => "dev1"}
  @owner %{"name" => "dev1"}
  @repos [
    %{"name" => "demo", "branch" => "develop"},
    %{"name" => "alpha", "branch" => "develop"}
  ]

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

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp units(dir), do: Path.join(home(dir), ".config/systemd/user")

  defp seed_mirror(dir, name) do
    mirror = Path.join(dir, "srv/git/#{name}.git")
    seed = Path.join(dir, "seed-#{name}")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{seed}))
    File.write!(Path.join(seed, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: seed)
    git(~w(commit -m first), cd: seed)
    git(~w(push #{mirror} develop), cd: seed)
  end

  defp env(dir) do
    [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
      {"LAGRANGE_PREPUSH_POLL", "0.1"},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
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
        {"GIT_CONFIG_GLOBAL", Path.join(dir, "gitconfig.global")}
        | env(dir) |> Enum.reject(&(elem(&1, 0) in ~w(HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM)))
      ]
    )
  end

  describe "testing/FR-1342" do
    @describetag scenario: "testing/FR-1342"

    test "the converge registers each checkout and installs the daily timer and service", %{
      tmp_dir: dir
    } do
      for %{"name" => name} <- @repos, do: seed_mirror(dir, name)

      {out, 0} = converge(dir, @repos)

      registry = Path.join(home(dir), ".config/lagrange/seat-repos")

      assert File.read!(registry) ==
               Path.join(home(dir), "loops/alpha") <>
                 "\n" <> Path.join(home(dir), "loops/demo") <> "\n",
             out

      service = File.read!(Path.join(units(dir), "lagrange-seat-prune.service"))
      assert service =~ "WorkingDirectory=" <> Path.join(home(dir), "loops/demo"), service
      assert service =~ "mix gatehouse.seat.prune", service

      timer = File.read!(Path.join(units(dir), "lagrange-seat-prune.timer"))
      assert timer =~ "OnCalendar=*-*-* 04:30:00", timer
      assert timer =~ "Persistent=true", timer

      wants = Path.join(units(dir), "timers.target.wants/lagrange-seat-prune.timer")
      assert File.read_link!(wants) == "../lagrange-seat-prune.timer"

      assert File.read!(Path.join(dir, "log")) =~ "enable --now lagrange-seat-prune.timer", out
    end

    test "a second converge changes nothing", %{tmp_dir: dir} do
      for %{"name" => name} <- @repos, do: seed_mirror(dir, name)
      {_out, 0} = converge(dir, @repos)
      {out, 0} = converge(dir, @repos)
      assert out =~ "changed=0", out
    end

    test "a host with no checkout gets no timer", %{tmp_dir: dir} do
      {out, 0} = converge(dir, [])
      refute File.exists?(Path.join(units(dir), "lagrange-seat-prune.timer")), out
      refute File.exists?(Path.join(units(dir), "lagrange-worktree-sweep.timer")), out
    end
  end

  describe "deployment/FR-1622" do
    @describetag scenario: "deployment/FR-1622/S3"

    test "the converge installs the worktree sweep's timer over the lane, train and loop roots",
         %{tmp_dir: dir} do
      for %{"name" => name} <- @repos, do: seed_mirror(dir, name)

      {out, 0} = converge(dir, @repos)

      service = File.read!(Path.join(units(dir), "lagrange-worktree-sweep.service"))
      assert service =~ "WorkingDirectory=" <> Path.join(home(dir), "loops/demo"), service

      roots =
        Enum.map_join(
          ["lanes", "trains", "orch", "loops/_loop/worktrees"],
          ":",
          &Path.join(home(dir), &1)
        )

      assert service =~ "mix lagrange.loop sweep --roots #{roots} --quiet-hours 3", service

      assert service =~ ~r/ExecStartPre=.*mix deps\.get'\nExecStart=/,
             "a lock that moved without a deps.get fails the sweep: #{service}"

      timer = File.read!(Path.join(units(dir), "lagrange-worktree-sweep.timer"))
      assert timer =~ "OnUnitActiveSec=30min", timer

      wants = Path.join(units(dir), "timers.target.wants/lagrange-worktree-sweep.timer")
      assert File.read_link!(wants) == "../lagrange-worktree-sweep.timer"

      assert File.read!(Path.join(dir, "log")) =~ "enable --now lagrange-worktree-sweep.timer",
             out
    end
  end
end
