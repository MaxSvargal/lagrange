# protects: lagrange-green records a start it cannot make, under the account's state directory when the mirror is not writable, and a loop account's user manager that started before it joined the loop group is restarted once no heavy run is held, the converge failing while its groups lack the loop group (deployment/FR-1495/S1, S2)
defmodule LagrangeHost.LoopHostGreenStartTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @green Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-green")
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @owner %{"name" => "dev1"}
  @manager_pid "4242"
  @stray_gid "99999"

  @bins %{
    "getent" => ~S|#!/bin/sh
case "$1" in
  group) echo "$2:x:$(id -g):" ;;
  *) echo "$2:x:$(id -u):$(id -g):$2:$STUB/homes/$2:/bin/sh" ;;
esac
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do shift; done
shift
exec "$@"
|,
    "ps" => ~S"""
    #!/bin/sh
    [ "$*" = "-o supgid= -p $(cat "$STUB/manager.pid")" ] || exit 1
    cat "$STUB/manager.groups"
    """,
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB/log"
case "$*" in
  "show -p MainPID --value user@"*) cat "$STUB/manager.pid" ;;
  "restart user@"*) cp "$STUB/restart.groups" "$STUB/manager.groups" ;;
  "--user list-units"*) cat "$STUB/heavy" ;;
esac
|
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
  defp gid, do: "id" |> System.cmd(["-g"]) |> elem(0) |> String.trim()

  defp seed_mirror(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=main #{mirror}))
    git(~w(init --initial-branch=main #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} main), cd: work)
    {mirror, git(~w(rev-parse main), cd: work)}
  end

  defp stub(dir, name, body) do
    path = Path.join([dir, "bin", name])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  describe "deployment/FR-1495/S1" do
    @describetag scenario: "deployment/FR-1495/S1"

    test "a mirror it cannot lock is a red under the account's state directory, naming the tip and the lock error",
         %{tmp_dir: dir} do
      {mirror, tip} = seed_mirror(dir)
      calls = Path.join(dir, "calls")
      helper = stub(dir, "lagrange-prepush", "#!/bin/sh\necho \"prepush $*\" >> \"#{calls}\"\n")
      verdict = stub(dir, "lagrange-verdict", "#!/bin/sh\necho \"verdict $*\" >> \"#{calls}\"\n")
      state = Path.join(dir, "state")
      File.chmod!(mirror, 0o555)
      on_exit(fn -> File.chmod(mirror, 0o755) end)

      {out, code} =
        System.cmd(@green, ["--all-tiers", mirror, helper, "demo"],
          stderr_to_stdout: true,
          env: [
            {"XDG_STATE_HOME", state},
            {"LAGRANGE_VERDICT", verdict},
            {"LAGRANGE_STABLE_TAG", "/bin/true"}
          ]
        )

      assert code != 0, out
      record = File.read!(Path.join(state, "lagrange-green/demo/lagrange-green-failed"))
      assert [^tip, reason] = record |> String.trim_trailing("\n") |> String.split("\t")
      assert reason =~ "lagrange-green.lock.d", reason
      assert reason =~ "Permission denied", reason
      refute File.exists?(Path.join(mirror, "lagrange-green-failed"))

      assert [row] = calls |> File.read!() |> String.split("\n", trim: true)
      assert row =~ ~r/^verdict end green-full #{tip} \S+ 1 failed=lock$/
    end
  end

  defp converge(dir, opts) do
    for {name, body} <- @bins, do: stub(dir, name, body)
    File.write!(Path.join(dir, "manager.pid"), @manager_pid)
    File.write!(Path.join(dir, "heavy"), Keyword.get(opts, :heavy, ""))
    File.write!(Path.join(dir, "restart.groups"), Keyword.get(opts, :restart_groups, gid()))
    File.touch!(Path.join(dir, "log"))

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_loop_group" => group(),
            "lagrange_loop_owner" => @owner,
            "lagrange_loop_claude_accounts" => [],
            "lagrange_loop_as" => Path.join(dir, "bin/lagrange-as"),
            "lagrange_loop_retire_wait" => 0
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "loop_host",
                "tasks_from" => "user_manager.yml"
              }
            }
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
        {"STUB", dir},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp restarts(dir),
    do:
      dir
      |> Path.join("log")
      |> File.read!()
      |> String.split("\n")
      |> Enum.count(&(&1 =~ ~r/^systemctl restart user@\d+\.service$/))

  describe "deployment/FR-1495/S2" do
    @describetag scenario: "deployment/FR-1495/S2"
    @describetag :local_play

    test "a manager without the loop group is restarted once no heavy run is held, and a second converge settles",
         %{tmp_dir: dir} do
      File.write!(Path.join(dir, "manager.groups"), @stray_gid)

      {out, code} =
        converge(dir, heavy: "lagrange-prepush-0123abcd.service loaded active running x\n")

      assert code != 0, out
      assert out =~ "lagrange-prepush-0123abcd.service", out
      assert restarts(dir) == 0, out

      {out, 0} = converge(dir, [])
      assert restarts(dir) == 1, out
      assert File.read!(Path.join(dir, "manager.groups")) =~ gid()

      {out, 0} = converge(dir, [])
      assert restarts(dir) == 1, out
      assert out =~ "changed=0", out
    end

    test "the converge fails while the restarted manager's groups still lack the loop group",
         %{tmp_dir: dir} do
      File.write!(Path.join(dir, "manager.groups"), @stray_gid)

      {out, code} = converge(dir, restart_groups: @stray_gid)

      assert code != 0, out
      assert restarts(dir) == 1, out
      assert out =~ "does not hold the loop group #{group()}", out
    end
  end
end
