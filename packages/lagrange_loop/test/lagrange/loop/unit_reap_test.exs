# protects: coding-loop/FR-10320 a task-gate scope and every process in it end with the run unit
# that started it, stopped or its BEAM SIGKILLed; coding-loop/FR-10322 a slot switch kills the
# processes the run unit that used the slot last left, wherever their working directory is
defmodule Lagrange.Loop.UnitReapTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "real units and scopes of the host's systemd user manager"

  @moduletag :systemd

  alias Lagrange.Loop.Slot

  @gate_run ~S"""
  [dir, name] = System.argv()
  scope = Lagrange.Loop.TaskGate.scope(name)
  if scope == nil, do: File.write!(Path.join(dir, "noscope"), "")
  pids = Path.join(dir, "pids")
  gate = "sh -c 'sleep 600; :' & echo $! > \"$1.tmp\"; echo $$ >> \"$1.tmp\"; mv \"$1.tmp\" \"$1\"; wait"
  [exe | args] = Lagrange.Loop.Gate.scoped(["sh", "-c", gate, "sh", pids], nil, scope)
  System.cmd(exe, args)
  Process.sleep(:infinity)
  """

  @slot_run ~S"""
  [root, slot] = System.argv()
  :ok = Lagrange.Loop.Slot.switch(root, slot, {:create, "loop/c/1", "main"})
  {out, 0} = System.cmd("sh", ["-c", "sleep 600 >/dev/null 2>&1 & echo $!"], cd: "/")
  File.write!(slot <> ".writer", String.trim(out))
  Process.sleep(:infinity)
  """

  defp start_unit!(unit, dir, script, args, env \\ []) do
    paths =
      for p <- :code.get_path(),
          String.contains?(to_string(p), "_build"),
          do: ["-pa", to_string(p)]

    argv =
      ["--user", "--unit=" <> unit, "--collect", "--quiet", "--working-directory=" <> dir] ++
        Enum.map(
          ["PATH=" <> System.get_env("PATH"), "HOME=" <> System.user_home!() | env],
          &("--setenv=" <> &1)
        ) ++
        ["--", System.find_executable("elixir") | List.flatten(paths)] ++ ["-e", script | args]

    on_exit(fn -> System.cmd("systemctl", ["--user", "stop", unit], stderr_to_stdout: true) end)
    assert {_, 0} = System.cmd("systemd-run", argv, stderr_to_stdout: true)
  end

  defp scopes(prefix) do
    {out, _} =
      System.cmd(
        "systemctl",
        ["--user", "list-units", "--all", "--plain", "--no-legend", prefix <> "*"],
        stderr_to_stdout: true
      )

    String.split(out, "\n", trim: true)
  end

  defp status(unit) do
    [
      ["status", "--no-pager", "--lines=0", unit],
      ["list-jobs", "--no-pager"],
      ["list-units", "--all", "--no-pager", "lagrange-task-gate-test*"]
    ]
    |> Enum.map_join(
      "\n",
      &elem(System.cmd("systemctl", ["--user" | &1], stderr_to_stdout: true), 0)
    )
  end

  defp alive?(pid), do: File.exists?("/proc/#{pid}")

  defp eventually(fun, left_ms \\ 30_000) do
    cond do
      fun.() ->
        true

      left_ms <= 0 ->
        false

      true ->
        Process.sleep(100)
        eventually(fun, left_ms - 100)
    end
  end

  # A run unit whose task gate, in its scope, forked a grandchild: the unit, the scope's
  # name prefix and the gate's pids.
  defp gate_run!(dir) do
    n = System.unique_integer([:positive])
    unit = "lagrange-test-run-#{n}"
    prefix = "lagrange-task-gate-test#{n}"

    on_exit(fn ->
      System.cmd("systemctl", ["--user", "stop", prefix <> "*"], stderr_to_stdout: true)
    end)

    start_unit!(unit, dir, @gate_run, [dir, prefix <> "-a1"])

    pids = Path.join(dir, "pids")

    assert eventually(fn -> File.exists?(pids) end, 90_000),
           "the gate never started: #{inspect(File.ls(dir))} " <> status(unit)

    refute File.exists?(Path.join(dir, "noscope"))
    assert scopes(prefix) != []
    {unit, prefix, String.split(File.read!(pids))}
  end

  @tag scenario: "coding-loop/FR-10320/S1"
  test "stopping the run unit stops its task-gate scope and the gate's descendants", %{dir: dir} do
    {unit, prefix, pids} = gate_run!(dir)

    System.cmd("systemctl", ["--user", "stop", unit], stderr_to_stdout: true)

    assert eventually(fn -> scopes(prefix) == [] end, 10_000), "the scope outlived its run unit"
    assert eventually(fn -> not Enum.any?(pids, &alive?/1) end, 10_000)
  end

  @tag scenario: "coding-loop/FR-10320/S2"
  test "a run unit whose BEAM is SIGKILLed leaves no task-gate scope and no descendant",
       %{dir: dir} do
    {unit, prefix, pids} = gate_run!(dir)

    {main, 0} =
      System.cmd("systemctl", ["--user", "show", "-p", "MainPID", "--value", unit])

    beam = String.trim(main)
    System.cmd("kill", ["-KILL", beam])

    assert eventually(fn -> scopes(prefix) == [] end, 10_000), "the scope outlived its BEAM"
    assert eventually(fn -> not Enum.any?(pids, &alive?/1) end, 10_000)
  end

  @tag scenario: "coding-loop/FR-10322/S1"
  test "a slot switch kills what the run unit that used the slot left outside it",
       %{dir: dir} do
    root = repo!(dir, %{})
    pool = %{dir: Path.join(dir, "pool"), size: 1, warm: nil}
    {:ok, slot} = Slot.take(pool, "loop-a")
    unit = "lagrange-test-slot-#{System.unique_integer([:positive])}"
    start_unit!(unit, dir, @slot_run, [root, slot], ["LAGRANGE_LOOP_RUN=a"])

    assert eventually(fn -> File.exists?(slot <> ".writer") end),
           "the run never switched: " <> status(unit)

    writer = File.read!(slot <> ".writer")
    assert alive?(writer)

    assert :ok = Slot.switch(root, slot, {:create, "loop/c/2", "main"})
    assert eventually(fn -> not alive?(writer) end, 5_000)
  end
end
