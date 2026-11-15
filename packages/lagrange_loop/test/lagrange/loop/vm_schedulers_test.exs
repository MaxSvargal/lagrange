defmodule Lagrange.Loop.VmSchedulersTest do
  # protects: a gate check (local, scoped, remote) and a coder turn start
  # with the seat count and the `ERL_AFLAGS` of `testing/FR-1284`, so the
  # gate VM, its children and the coder's own VMs run on the seat's share,
  # and the off switch reaches both (`coding-loop/FR-419`).
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.Gate

  @quiet "+sbwt none +sbwtdcpu none +sbwtdio none"

  @gate """
  #!/bin/sh
  printf 'GATEHOUSE_SEATS=%s\\nERL_AFLAGS=%s\\n' "$GATEHOUSE_SEATS" "$ERL_AFLAGS" > "$(dirname "$0")/$GATE_OUT"
  echo '{"name":"format","status":"passed","findings":[]}'
  """

  @agent """
  printf 'GATEHOUSE_SEATS=%s\\nERL_AFLAGS=%s\\n' "$GATEHOUSE_SEATS" "$ERL_AFLAGS" > "$(dirname "$0")/turn.out"
  echo '{"type":"result","session_id":"s1","result":"done","structured_output":{"done":"x","fragile":"y","next":"z"},"total_cost_usd":0.01}'
  """

  defp script!(dir, name, body) do
    path = Path.join(dir, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  # An ssh that runs the remote line here, and a systemd-run that runs what follows `--`.
  defp stand_ins!(dir) do
    ssh = script!(dir, "ssh", "#!/bin/sh\nfor last; do :; done\nexec sh -c \"$last\"\n")

    run =
      script!(dir, "systemd-run", """
      #!/bin/sh
      while [ "$1" != "--" ]; do shift; done
      shift
      exec "$@"
      """)

    {ssh, run}
  end

  defp request(cwd),
    do: %{
      prompt: "p",
      system: Lagrange.Loop.Prompt.system(),
      settings: Lagrange.Loop.Prompt.settings(),
      cwd: cwd,
      model: [model: "haiku"],
      resume: nil,
      schema: Lagrange.Loop.Prompt.note_schema(),
      env: [],
      on_call: fn _, _ -> :cont end
    }

  defp lines(dir, name) do
    dir
    |> Path.join(name)
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Map.new(&List.to_tuple(String.split(&1, "=", parts: 2)))
  end

  # Runs the gate three ways and one turn, each printing its env.
  defp runs(dir, loop_env) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = script!(dir, "gate.sh", @gate)
    {ssh, systemd_run} = stand_ins!(dir)
    vm = [seats: 32, cpus: 16, loop_env: loop_env]

    for {name, extra} <- [
          {"local", []},
          {"scoped", [scope: {systemd_run, "unit-1"}]},
          {"remote", [host: "verify.example", ssh: ssh]}
        ] do
      env = [{"GATE_OUT", name <> ".out"}]

      assert %{passed: true} =
               Gate.check(root, "precommit", "main", [command: [gate], env: env] ++ vm ++ extra)
    end

    cli = script!(dir, "claude", "#!/bin/sh\ncat > /dev/null\n" <> @agent)
    assert {:ok, _turn} = Cli.turn(request(root), [executable: cli] ++ vm)

    for name <- ~w(local scoped remote turn), into: %{}, do: {name, lines(dir, name <> ".out")}
  end

  @tag scenario: "coding-loop/FR-419/S1"
  test "a gate check and a turn carry the share", %{dir: dir} do
    for {name, printed} <- runs(dir, %{}) do
      assert {name, printed["GATEHOUSE_SEATS"]} == {name, "32"}
      assert {name, printed["ERL_AFLAGS"]} == {name, "+S 2:2 " <> @quiet}
    end
  end

  @tag scenario: "coding-loop/FR-419/S2"
  test "the off switch reaches the gate and the turn", %{dir: dir} do
    for {name, printed} <- runs(dir, %{"GATEHOUSE_VM_SCHEDULERS" => "off"}) do
      assert {name, printed["ERL_AFLAGS"]} == {name, @quiet}
    end
  end

  @tag scenario: "coding-loop/FR-419/S1"
  test "a value the loop's own environment sets is kept", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = script!(dir, "gate.sh", @gate)
    loop_env = %{"GATEHOUSE_SEATS" => "4", "ERL_AFLAGS" => "+S 6:6"}

    Gate.check(root, "precommit", "main",
      command: [gate],
      env: [{"GATE_OUT", "kept.out"}],
      seats: 32,
      cpus: 16,
      loop_env: loop_env
    )

    printed = lines(dir, "kept.out")
    assert printed["GATEHOUSE_SEATS"] == "4"
    assert printed["ERL_AFLAGS"] == "+S 6:6 " <> @quiet
  end
end
