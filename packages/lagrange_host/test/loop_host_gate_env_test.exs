# protects: deployment/FR-486/S1 to S5, a loop host converge ends by checking, as the loop owner through lagrange-as,
# the archives, the locale, git's default branch and each row's probe, and names every failed check with its fix
defmodule LagrangeHost.LoopHostGateEnvTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @tasks Path.join(LagrangeHost.package_roles(), "loop_host/tasks/gate_env.yml")

  @bins %{
    "lagrange-as" => ~S"""
    #!/bin/sh
    while [ "${1#-}" != "$1" ]; do shift; done
    echo "as $1" >> "$STUB_LOG"
    shift
    export LANG=C.UTF-8
    exec "$@"
    """,
    "mix" => ~S"""
    #!/bin/sh
    [ "$1" = archive ] && cat "$STUB_ARCHIVES"
    """,
    "erl" => ~S"""
    #!/bin/sh
    case "${LC_ALL:-${LC_CTYPE:-$LANG}}" in
      *UTF-8*|*utf8*) printf utf8 ;;
      *) printf latin1 ;;
    esac
    """,
    "docker" => ~S"""
    #!/bin/sh
    echo "docker sees RESHER_TEST_PG=$RESHER_TEST_PG" >> "$STUB_LOG"
    if [ -e "$STUB_DOCKER_DOWN" ]; then
      echo "Cannot connect to the Docker daemon at unix:///run/user/1000/docker.sock" >&2
      exit 1
    fi
    echo "Server Version: 29.0.0"
    """
  }

  @rows [
    %{
      "name" => "resher",
      "prepush" => true,
      "env" => %{"RESHER_TEST_PG" => "container"},
      "probe" => "docker info"
    },
    %{"name" => "lagrange", "prepush" => true}
  ]

  defp converge(dir) do
    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_loop_as: #{JSON.encode!(Path.join(dir, "bin/lagrange-as"))}
        lagrange_loop_owner: {name: dev1}
        lagrange_loop_repos: #{JSON.encode!(@rows)}
        lagrange_toolchain_phx_new_accounts: [dev1]
        lagrange_toolchain_locale_file: #{JSON.encode!(Path.join(dir, "locale"))}
      tasks:
        - ansible.builtin.import_tasks: #{@tasks}
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
        {"GIT_CONFIG_SYSTEM", Path.join(dir, "gitconfig")},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"STUB_ARCHIVES", Path.join(dir, "archives")},
        {"STUB_DOCKER_DOWN", Path.join(dir, "docker_down")},
        {"STUB_LOG", Path.join(dir, "log")}
      ]
    )
  end

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.write!(Path.join(dir, "archives"), "* hex-2.2.1\n* phx_new-1.8.1\n")
    File.write!(Path.join(dir, "locale"), "LANG=C.UTF-8\n")
    File.write!(Path.join(dir, "gitconfig"), "[init]\n\tdefaultBranch = main\n")
    File.write!(Path.join(dir, "log"), "")
    :ok
  end

  @tag scenario: "deployment/FR-486/S1"
  test "a host that holds every invariant passes and changes nothing", %{tmp_dir: dir} do
    assert {out, 0} = converge(dir)
    assert changed(out) == 0, out
    log = File.read!(Path.join(dir, "log"))
    assert log =~ "as dev1"
    refute log =~ ~r/^as (?!dev1)/m
  end

  @tag scenario: "deployment/FR-486/S2"
  test "phx_new missing from the pinned MIX_HOME fails naming it and the fix", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "archives"), "* hex-2.2.1\n")

    assert {out, status} = converge(dir)
    assert status != 0
    assert out =~ ~r/dev1: the archives check .*missing phx_new-/s, out
    assert out =~ "MIX_HOME", out
  end

  @tag scenario: "deployment/FR-486/S3"
  test "a latin1 locale fails naming the locale file's fix", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "locale"), "LANG=C\n")

    assert {out, status} = converge(dir)
    assert status != 0
    assert out =~ ~r/dev1: the locale check found \\?"latin1/, out
    assert out =~ "LANG=C.UTF-8 in #{Path.join(dir, "locale")}", out
  end

  @tag scenario: "deployment/FR-486/S3"
  test "a broken archive and locale are both named", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "archives"), "* hex-2.2.1\n")
    File.write!(Path.join(dir, "locale"), "LANG=C\n")

    assert {out, status} = converge(dir)
    assert status != 0
    assert out =~ "the archives check", out
    assert out =~ "the locale check", out
  end

  @tag scenario: "deployment/FR-486/S4"
  test "git starting repositories on master fails naming init.defaultBranch", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "gitconfig"), "[init]\n\tdefaultBranch = master\n")

    assert {out, status} = converge(dir)
    assert status != 0
    assert out =~ ~r/dev1: the git default branch check found \\?"init.defaultBranch=master/, out
    assert out =~ "/etc/gitconfig", out
  end

  @tag scenario: "deployment/FR-486/S5"
  test "a row's failing probe fails naming the row, the probe and its line", %{tmp_dir: dir} do
    File.touch!(Path.join(dir, "docker_down"))

    assert {out, status} = converge(dir)
    assert status != 0

    assert out =~
             ~r/dev1: the probe of resher \(docker info\) check found \\?"Cannot connect to the Docker daemon/,
           out

    assert File.read!(Path.join(dir, "log")) =~ "docker sees RESHER_TEST_PG=container"
  end
end
