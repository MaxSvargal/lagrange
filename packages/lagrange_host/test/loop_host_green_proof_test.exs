# protects: the mirror hook of a repository marked prepush only records the pushed main sha in lagrange-green-request, records a request it cannot write in lagrange-green-failed, and the account's lagrange-green.service proves a sha pushed during a proof before it exits (deployment/FR-262/S1, S2 and S4)
defmodule LagrangeHost.LoopHostGreenProofTest do
  use ExUnit.Case, async: false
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
  defp request(mirror), do: Path.join(mirror, "lagrange-green-request")
  defp marker(mirror), do: Path.join(mirror, "lagrange-green-failed")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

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

  defp push(dir, refspec) do
    {_, 0} =
      System.cmd("git", ["push", Path.join(dir, "srv/git/demo.git"), refspec],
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

  setup %{tmp_dir: dir} do
    mirror = seed_mirror(dir)
    {_, 0} = converge(dir)
    %{mirror: mirror, sha: git(~w(rev-parse develop), cd: mirror)}
  end

  @tag scenario: "deployment/FR-262/S1"
  test "S1 a push of main as another user writes the request and starts nothing",
       %{tmp_dir: dir, mirror: mirror, sha: sha} do
    push(dir, "develop:refs/heads/main")

    assert File.read!(request(mirror)) == sha <> "\n"
    assert (File.stat!(request(mirror)).mode &&& 0o020) != 0
    assert Path.wildcard(request(mirror) <> ".*") == []
    refute File.exists?(marker(mirror))
    assert green(mirror) == nil
    assert Enum.filter(log_lines(dir), &(&1 =~ "systemd-run" or &1 =~ "mix prepush")) == []
  end

  @tag scenario: "deployment/FR-262/S1"
  test "S1 a second push rewrites the request in place", %{tmp_dir: dir, mirror: mirror} do
    push(dir, "develop:refs/heads/main")
    inode = File.stat!(request(mirror)).inode

    git(~w(commit --allow-empty -m second), cd: Path.join(dir, "work"))
    push(dir, "develop:refs/heads/main")

    assert File.read!(request(mirror)) == git(~w(rev-parse main), cd: mirror) <> "\n"
    assert File.stat!(request(mirror)).inode == inode
  end

  @tag scenario: "deployment/FR-262/S1"
  test "S1 a push of another branch writes no request", %{tmp_dir: dir, mirror: mirror} do
    push(dir, "develop:refs/heads/feature")

    refute File.exists?(request(mirror))
  end

  @tag scenario: "deployment/FR-262/S2"
  test "S2 a request that cannot be written is recorded and the push succeeds",
       %{tmp_dir: dir, mirror: mirror, sha: sha} do
    File.mkdir!(request(mirror))
    push(dir, "develop:refs/heads/main")

    assert File.read!(marker(mirror)) =~ "#{sha}\trequest not written: "
    assert File.ls!(request(mirror)) == []
    assert Path.wildcard(request(mirror) <> ".*") == []
    assert Path.wildcard(request(mirror) <> ".*") == []
  end

  @tag scenario: "deployment/FR-262/S4"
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
end
