# protects: the account's lagrange-green.timer starts lagrange-green.service on its own, so a main whose request the path unit missed is proved from the mirror's tip, and a run with nothing to prove starts no proof (deployment/FR-262/S11)
defmodule LagrangeHost.LoopHostGreenRetryTest do
  use ExUnit.Case, async: false

  @moduletag :local_play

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
echo "mix $*" >> "$STUB_LOG"
|,
    "systemd-run" => ~S|#!/bin/sh
echo "systemd-run $*" >> "$STUB_LOG"
|,
    "systemctl" => ~S|#!/bin/sh
exit 0
|
  }

  @owner %{"name" => "dev1"}
  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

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

  defp converge(dir) do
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
            "lagrange_loop_repos" => @marked,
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
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp units(dir), do: Path.join(home(dir), ".config/systemd/user")
  defp request(mirror), do: Path.join(mirror, "lagrange-green-request")
  defp marker(mirror), do: Path.join(mirror, "lagrange-green-failed")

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

  defp exec_start(dir) do
    "ExecStart=" <> command =
      dir
      |> units()
      |> Path.join("lagrange-green.service")
      |> File.read!()
      |> String.split("\n")
      |> Enum.find(&String.starts_with?(&1, "ExecStart="))

    command
  end

  defp run_service(dir) do
    {out, status} = System.cmd("sh", ["-c", exec_start(dir)], stderr_to_stdout: true)
    {status, out}
  end

  defp prepush_calls(dir) do
    case File.read(Path.join(dir, "prepush-calls")) do
      {:ok, body} -> String.split(body, "\n", trim: true)
      _ -> []
    end
  end

  setup %{tmp_dir: dir} do
    mirror = seed_mirror(dir)
    {_, 0} = converge(dir)

    helper = Path.join(dir, "bin/lagrange-prepush")

    File.write!(helper, """
    #!/bin/sh
    echo "$*" >> #{Path.join(dir, "prepush-calls")}
    exit 0
    """)

    File.chmod!(helper, 0o755)
    git(~w(push #{mirror} develop:refs/heads/main), cd: Path.join(dir, "work"))
    File.rm!(request(mirror))
    %{mirror: mirror, tip: git(~w(rev-parse main), cd: mirror)}
  end

  @tag scenario: "deployment/FR-262/S11"
  @tag timeout: 300_000
  test "S11 the converge writes the retry timer, enables it, and settles", %{tmp_dir: dir} do
    timer = File.read!(Path.join(units(dir), "lagrange-green.timer"))

    assert timer =~ "OnCalendar=*:0/10", timer
    assert timer =~ "WantedBy=timers.target", timer
    refute timer =~ "Unit=", timer

    assert File.read_link!(Path.join(units(dir), "timers.target.wants/lagrange-green.timer")) ==
             "../lagrange-green.timer"

    {_, 0} = converge(dir)
    {out, 0} = converge(dir)
    assert out =~ "changed=0", out
  end

  @tag scenario: "deployment/FR-262/S11"
  test "S11 a request the path unit missed is proved from the tip of the mirror once",
       %{tmp_dir: dir, mirror: mirror, tip: tip} do
    File.write!(request(mirror), tip <> "\n")
    assert green(mirror) == nil

    assert {0, _} = run_service(dir)
    assert green(mirror) == tip
    assert [first | _] = prepush_calls(dir)
    assert first =~ "main #{tip}"
    calls = length(prepush_calls(dir))

    assert {0, _} = run_service(dir)
    assert {0, _} = run_service(dir)
    assert length(prepush_calls(dir)) == calls
    assert green(mirror) == tip
  end

  @tag scenario: "deployment/FR-262/S11"
  test "S11 a failed tip is not retried", %{tmp_dir: dir, mirror: mirror, tip: tip} do
    File.write!(request(mirror), String.duplicate("a", 40) <> "\n")
    File.write!(marker(mirror), "#{tip}\tprepush failed\n")

    assert {0, _} = run_service(dir)
    assert prepush_calls(dir) == []
    assert green(mirror) == nil
    assert File.read!(marker(mirror)) == "#{tip}\tprepush failed\n"
  end

  @tag scenario: "deployment/FR-262/S11"
  test "S11 without a request the service starts no proof", %{tmp_dir: dir, mirror: mirror} do
    refute File.exists?(request(mirror))

    assert {0, _} = run_service(dir)
    assert prepush_calls(dir) == []
  end
end
