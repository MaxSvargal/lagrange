defmodule Gatehouse.GatesYieldTest do
  @moduledoc """
  While a gate's suites step has a lane running or waiting, the processes its
  other steps start run at niceness 10 or more and the lanes keep the gate's
  (`testing/FR-1313`, design D3). Niceness is read with `ps -o ni=`.
  """
  use ExUnit.Case, async: true
  # protects: a static step beside the suites takes only the cores the lanes leave

  alias Gatehouse.{Gates, Step}
  alias Gatehouse.Tests.Lanes

  # testing/FR-1294: a ceiling that only ends a hung run, never a pace.
  @ceiling 60_000
  @gb 1024 * 1024 * 1024

  # The scan: its own niceness once it reads 10 or more, or at the ceiling.
  @scan ~S"""
  i=0
  while [ "$(ps -o ni= -p $$ | tr -d ' ')" -lt 10 ] && [ $i -lt 400 ]; do sleep 0.1; i=$((i+1)); done
  ps -o ni= -p $$
  """

  # The scan of S2: its own niceness after a quarter second, many sweeps.
  @settled "sleep 0.25; ps -o ni= -p $$"

  defp ni(pid) do
    {out, 0} = System.cmd("ps", ["-o", "ni=", "-p", "#{pid}"])
    String.to_integer(String.trim(out))
  end

  defp gate_ni, do: ni(System.pid())

  defp kill_on_exit(pids), do: on_exit(fn -> System.cmd("kill", Enum.map(pids, &"#{&1}")) end)

  defp scan(test, name, script) do
    %Step{
      name: name,
      after: [],
      fix: {:edit, "x"},
      run: fn _argv ->
        {out, 0} = System.cmd("sh", ["-c", script])
        send(test, {:ni, name, String.to_integer(String.trim(out))})
        :ok
      end
    }
  end

  # The suites step: `lanes` lanes ask `pool` for a slot; each one that holds
  # a slot runs an OS process and tells the test its pid. The step ends on
  # `:release`.
  defp affected(test, pool, lanes, opts) do
    struct!(
      Step,
      [
        name: "affected",
        suites: true,
        fix: {:edit, "x"},
        run: fn _argv ->
          for _ <- 1..lanes do
            spawn_link(fn ->
              send(pool, {:take, self(), @gb})
              receive do: (:slot -> :ok)
              port = Port.open({:spawn_executable, "/bin/sleep"}, [:binary, args: ["60"]])
              {:os_pid, os} = Port.info(port, :os_pid)
              send(test, {:lane, os})
              receive do: (:never -> :ok)
            end)
          end

          send(test, {:suites, self()})
          receive do: (:release -> :ok)
          :ok
        end
      ] ++ opts
    )
  end

  @tag scenario: "testing/FR-1313/S1"
  test "S1 a static step beside waiting lanes runs at niceness 10" do
    test = self()
    gate = gate_ni()
    pool = Lanes.slot_pool(units: 2, free: fn -> nil end)
    steps = [affected(test, pool, 3, after: []), scan(test, "sobelow", @scan)]
    task = Task.async(fn -> Gates.run(steps, yield: [lanes: fn -> pool end, cadence: 20]) end)

    assert_receive {:lane, a}, @ceiling
    assert_receive {:lane, b}, @ceiling
    kill_on_exit([a, b])
    assert_receive {:suites, suites}, @ceiling

    ref = make_ref()
    send(pool, {:status, self(), ref})
    assert_receive {^ref, %{held: [_, _], waiting: [_]}}, @ceiling

    assert_receive {:ni, "sobelow", scan_ni}, @ceiling
    assert scan_ni >= 10
    assert ni(a) == gate
    assert ni(b) == gate

    send(suites, :release)
    assert Enum.all?(Task.await(task, @ceiling), &(&1.status == :ok))
  end

  @tag scenario: "testing/FR-1313/S2"
  test "S2 a static step alone keeps the gate's niceness" do
    test = self()
    gate = gate_ni()
    # The pool holds a lane of another run, so only the suites step not
    # having started keeps the scans at the gate's niceness.
    pool = Lanes.slot_pool(units: 2, free: fn -> nil end)
    send(pool, {:take, spawn_link(fn -> receive do: (:never -> :ok) end), @gb})

    steps = [
      scan(test, "sobelow", @settled),
      scan(test, "gettext", @settled),
      affected(test, pool, 1, after: ["sobelow", "gettext"])
    ]

    task = Task.async(fn -> Gates.run(steps, yield: [lanes: fn -> pool end, cadence: 20]) end)

    assert_receive {:ni, "sobelow", sobelow}, @ceiling
    assert_receive {:ni, "gettext", gettext}, @ceiling
    assert {sobelow, gettext} == {gate, gate}

    assert_receive {:lane, c}, @ceiling
    kill_on_exit([c])
    assert_receive {:suites, suites}, @ceiling
    send(suites, :release)
    assert Enum.all?(Task.await(task, @ceiling), &(&1.status == :ok))
  end
end
