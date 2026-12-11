# protects: deployment/FR-431 the loop_host play installs the account's nightly lagrange-deps-drift timer, enabled on the default schedule, whose service runs `mix lagrange.loop deps_drift --remote origin` once per repository marked prepush in a seat's clone at its mirror's main tip, and a second converge changes nothing
defmodule LagrangeHost.LoopHostDepsDriftTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")
  @render Path.join(LagrangeHost.priv(), "bin/render.sh")

  # Stubs: the account switch runs the command as is, systemd-run runs the
  # unit inline, and `mix` only logs what it was asked and at which commit.
  # Nothing reaches hex.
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
echo "mix $* at $(git rev-parse HEAD 2>/dev/null)" >> "$STUB_LOG"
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
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
case "$2" in is-active) exit 3 ;; esac
exit 0
|
  }

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]
  @two [
    %{"name" => "demo", "branch" => "develop", "prepush" => true},
    %{"name" => "other", "branch" => "develop", "prepush" => true}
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

  defp work(dir), do: Path.join(dir, "work")
  defp units(dir), do: Path.join([dir, "homes", "dev1", ".config/systemd/user"])

  # A mirror per name, its main at a commit of its own; the tip of each.
  defp seed(dir, names) do
    git(~w(init --initial-branch=develop #{work(dir)}))

    for name <- names, into: %{} do
      File.write!(Path.join(work(dir), "mix.lock"), "%{#{name}: 1}\n")
      git(~w(add mix.lock), cd: work(dir))
      git(["commit", "-m", name], cd: work(dir))
      mirror = Path.join(dir, "srv/git/#{name}.git")
      git(~w(init --bare --initial-branch=develop #{mirror}))
      git(~w(push #{mirror} develop develop:refs/heads/main), cd: work(dir))
      {name, git(~w(rev-parse HEAD), cd: work(dir))}
    end
  end

  defp env(dir) do
    [
      {"HOME", Path.join([dir, "homes", "dev1"])},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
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
            "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
            "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
            "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
            "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
            "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
            "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
            "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
            "lagrange_loop_prepush_owner" => user(),
            "lagrange_loop_repos" => repos,
            "lagrange_loop_owner" => %{"name" => "dev1"}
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

  # Each ExecStart= command of the unit, without systemd's `-` prefix.
  defp exec_starts(dir, unit) do
    for "ExecStart=" <> command <-
          dir |> units() |> Path.join(unit) |> File.read!() |> String.split("\n"),
        do: String.trim_leading(command, "-")
  end

  defp mix_lines(dir),
    do:
      dir
      |> Path.join("log")
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&(&1 =~ "mix "))

  @tag :local_play
  @tag scenario: "deployment/FR-431/S1"
  test "the converge installs the timer on the default schedule, enabled, and a second one settles",
       %{tmp_dir: dir} do
    seed(dir, ["demo"])
    {out, 0} = converge(dir, @marked)

    assert File.exists?(Path.join(dir, "bin/lagrange-deps-drift")), out
    timer = File.read!(Path.join(units(dir), "lagrange-deps-drift.timer"))
    assert timer =~ "OnCalendar=*-*-* 02:00:00", timer
    assert timer =~ "Persistent=true", timer

    assert File.read_link!(Path.join(units(dir), "timers.target.wants/lagrange-deps-drift.timer")) ==
             "../lagrange-deps-drift.timer"

    assert [_one] = exec_starts(dir, "lagrange-deps-drift.service")
    assert File.read!(Path.join(dir, "log")) =~ "enable --now lagrange-deps-drift.timer"

    {out, 0} = converge(dir, @marked)
    assert out =~ "changed=0", out
  end

  @tag :local_play
  @tag scenario: "deployment/FR-431/S2"
  test "the service runs deps_drift once in a seat clone of each repository, at its main tip",
       %{tmp_dir: dir} do
    tips = seed(dir, ["demo", "other"])
    {out, 0} = converge(dir, @two)
    File.write!(Path.join(dir, "log"), "")

    commands = exec_starts(dir, "lagrange-deps-drift.service")
    assert length(commands) == 2, Enum.join(commands, "\n") <> out

    for command <- commands do
      assert {_, 0} = System.cmd("sh", ["-c", command], stderr_to_stdout: true, env: env(dir))
    end

    drifts = Enum.filter(mix_lines(dir), &String.starts_with?(&1, "mix lagrange.loop deps_drift"))

    assert drifts == [
             "mix lagrange.loop deps_drift --remote origin at #{tips["demo"]}",
             "mix lagrange.loop deps_drift --remote origin at #{tips["other"]}"
           ]

    refute Enum.any?(mix_lines(dir), &(&1 =~ "mix prepush")), Enum.join(mix_lines(dir), "\n")
  end

  # Without a play: the role's units rendered with its defaults, and each
  # ExecStart run against a helper that records how it was started.
  defp render(dir, template, vars) do
    dest = Path.join(dir, Path.rootname(template, ".j2"))

    {out, status} =
      System.cmd(
        @render,
        [
          Path.join(@loop_host, "templates/" <> template),
          dest,
          "@" <> Path.join(@loop_host, "defaults/main.yml"),
          JSON.encode!(vars)
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  @helper ~S"""
  #!/bin/sh
  echo "$*" >> "$STUB_LOG"
  [ "$1" = --wait ] && exit 0
  echo "unit lagrange-prepush-0123abcd"
  """

  @tag scenario: "deployment/FR-431/S2"
  test "the rendered timer runs nightly and the service starts a drift run of each repository's main tip",
       %{tmp_dir: dir} do
    tips = seed(dir, ["demo", "other"])
    helper = Path.join(dir, "helper")
    File.write!(helper, @helper)
    File.chmod!(helper, 0o755)
    File.write!(Path.join(dir, "log"), "")

    vars = %{
      "lagrange_acct_prepush_rows" => @two,
      "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
      "lagrange_loop_green" => Path.join(@loop_host, "files/lagrange-green"),
      "lagrange_loop_prepush" => helper
    }

    timer = render(dir, "lagrange-deps-drift.timer.j2", vars)
    assert timer =~ ~r/^OnCalendar=\*-\*-\* 02:00:00$/m, timer
    assert timer =~ ~r/^Persistent=true$/m, timer

    render(dir, "lagrange-deps-drift.service.j2", vars)

    commands =
      for "ExecStart=-" <> command <-
            dir |> Path.join("lagrange-deps-drift.service") |> File.read!() |> String.split("\n"),
          do: command

    assert length(commands) == 2, Enum.join(commands, "\n")

    for command <- commands do
      assert {_, 0} = System.cmd("sh", ["-c", command], stderr_to_stdout: true, env: env(dir))
    end

    assert dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true) == [
             "demo main #{tips["demo"]} --deps-drift",
             "--wait 0123abcd",
             "other main #{tips["other"]} --deps-drift",
             "--wait 0123abcd"
           ]
  end
end
