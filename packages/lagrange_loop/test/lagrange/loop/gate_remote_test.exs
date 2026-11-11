defmodule Lagrange.Loop.GateRemoteTest do
  # protects: a profile's verify_host runs the run's gates over ssh with the
  # output and exit status unchanged, and a host ssh cannot reach parks the
  # run with the command to fix it, never running the gate here instead.
  use Lagrange.Loop.Case, async: false

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.{Gate, HostProfile}

  @gate """
  #!/bin/sh
  echo "$GATEHOUSE_ACTOR|$*" >> "$(dirname "$0")/gate.log"
  echo '{"name":"format","status":"passed","findings":[]}'
  exit "${GATE_EXIT:-0}"
  """

  defp script!(dir, name, body) do
    path = Path.join(dir, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  defp ssh!(dir) do
    script!(dir, "ssh", """
    #!/bin/sh
    for last; do :; done
    printf '%s\\n' "$*" >> "#{dir}/ssh.log"
    exec sh -c "$last"
    """)
  end

  defp down!(dir) do
    script!(dir, "ssh-down", """
    #!/bin/sh
    printf '%s\\n' "$*" >> "#{dir}/ssh.log"
    echo "ssh: connect to host verify.example port 22: Connection refused" >&2
    exit 255
    """)
  end

  test "a remote gate's output and exit status pass through unchanged", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = script!(dir, "gate.sh", @gate)
    opts = [command: [gate], host: "verify.example", ssh: ssh!(dir)]

    assert %{passed: true, environment: nil} = Gate.check(root, "precommit", "main", opts)

    red = Gate.check(root, "precommit", "main", opts ++ [env: [{"GATE_EXIT", "75"}]])
    assert %{passed: false, environment: :unknown} = red

    ssh = File.read!(Path.join(dir, "ssh.log"))
    assert ssh =~ "-o BatchMode=yes"
    assert ssh =~ "verify.example cd "
    assert ssh =~ "/product' && env -u CLAUDECODE GATEHOUSE_ACTOR=agent"
    assert File.read!(Path.join(dir, "gate.log")) =~ "agent|precommit --base main --json"
  end

  test "an unreachable host ends the check with the fix and runs nothing here", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = script!(dir, "gate.sh", @gate)

    check =
      Gate.check(root, "precommit", "main",
        command: [gate],
        host: "verify.example",
        ssh: down!(dir)
      )

    assert %{passed: false, environment: :unreachable, findings: [], fix: fix} = check
    assert fix =~ "ssh -o BatchMode=yes verify.example true"
    assert fix =~ "Connection refused"
    refute File.exists?(Path.join(dir, "gate.log"))
  end

  test "a remote run and an unreachable host each keep the output in a log with exit and duration",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = script!(dir, "gate.sh", @gate)
    logs = Path.join(dir, "gates")
    opts = [command: [gate], host: "verify.example", log_dir: logs, run: "abcdef0123"]

    ran = Gate.check(root, "precommit", "main", [ssh: ssh!(dir)] ++ opts)
    assert %{passed: true, exit: 0, duration_ms: ms, log: log} = ran
    assert is_integer(ms)
    assert Path.dirname(log) == logs
    assert File.read!(log) =~ ~s("name":"format")

    down = Gate.check(root, "precommit", "main", [ssh: down!(dir)] ++ opts)
    assert %{environment: :unreachable, exit: 255, log: down_log} = down
    refute down_log == log
    assert File.read!(down_log) =~ "Connection refused"
  end

  test "the remote line quotes each word and the last value of a variable wins" do
    line =
      Gate.remote("/w t", [{"A", "1"}, {"CLAUDECODE", nil}, {"A", "x y"}], ["mix", "it's"])

    assert line == "cd '/w t' && env -u CLAUDECODE 'A=x y' mix 'it'\\''s'"
  end

  test "a profile's verify_host routes the run's gate and finish gate over ssh", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = script!(dir, "gate.sh", @gate)
    ssh = ssh!(dir)
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, ~s([verify_host: "verify.example"]))
    with_env(%{"LAGRANGE_LOOP_HOST" => path})
    {:ok, profile} = HostProfile.load(root)
    assert profile.verify_host == "verify.example"

    {{:ok, :converged, _}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        profile: profile,
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate], ssh: ssh]) end
      )

    remote = File.read!(Path.join(dir, "ssh.log"))
    assert remote =~ "precommit --base main --json"
    assert remote =~ "prepush --base main --json"
  end

  test "an unreachable verify host parks the run with the fix", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = script!(dir, "gate.sh", @gate)
    down = down!(dir)
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, ~s([verify_host: "verify.example"]))
    with_env(%{"LAGRANGE_LOOP_HOST" => path})
    {:ok, profile} = HostProfile.load(root)

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        profile: profile,
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate], ssh: down]) end
      )

    [run] = runs(loop)
    assert run.ask =~ "unreachable"
    assert run.ask =~ "ssh -o BatchMode=yes verify.example true"
    refute File.exists?(Path.join(dir, "gate.log"))
  end

  test "a profile without verify_host leaves the check as it is" do
    check = &Gate.check/4
    assert Gate.on_host(check, %HostProfile{verify_host: nil}) == check
    assert Gate.on_host(check, nil) == check
  end
end
