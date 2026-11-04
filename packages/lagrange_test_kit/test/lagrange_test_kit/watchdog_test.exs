defmodule LagrangeTestKit.WatchdogTest do
  @moduledoc "`testing/FR-922/S2`, `S4`: a silent run stops and names what is running."
  use ExUnit.Case, async: true
  # guards: test watchdog: its silence ceiling stays above every declared test timeout

  alias LagrangeTestKit.Watchdog

  @hanging_suite """
  ExUnit.start(autorun: false, formatters: [LagrangeTestKit.Watchdog])

  defmodule HangingSetupProbe do
    use ExUnit.Case

    setup_all do
      receive do
      after
        :infinity -> :ok
      end
    end

    test "never runs", do: :ok
  end

  ExUnit.run()
  """

  @finished_beside_a_hang """
  ExUnit.start(autorun: false, formatters: [LagrangeTestKit.Watchdog])

  rendezvous =
    spawn(fn ->
      receive do: (:hanging_test_started -> :ok)
      receive do: ({:waiting, pid} -> send(pid, :go))
    end)

  Process.register(rendezvous, :rendezvous)

  defmodule HangingTestProbe do
    use ExUnit.Case, async: true

    test "hangs" do
      send(:rendezvous, :hanging_test_started)

      receive do
      after
        :infinity -> :ok
      end
    end
  end

  defmodule FinishedTestProbe do
    use ExUnit.Case, async: true

    setup_all do
      send(:rendezvous, {:waiting, self()})
      receive do: (:go -> :ok)
    end

    test "finishes", do: :ok
  end

  ExUnit.run()
  """

  @hung_after_its_test """
  ExUnit.start(autorun: false, formatters: [LagrangeTestKit.Watchdog])

  defmodule HangingOnExitProbe do
    use ExUnit.Case

    setup_all do
      on_exit(fn ->
        receive do
        after
          :infinity -> :ok
        end
      end)
    end

    test "finishes", do: :ok
  end

  ExUnit.run()
  """

  defp silent_run(suite) do
    System.cmd(
      System.find_executable("elixir"),
      ["-pa", Mix.Project.compile_path(), "-e", suite],
      env: [{"LAGRANGE_TEST_SILENCE_MS", "300"}],
      stderr_to_stdout: true
    )
  end

  @tag scenario: "testing/FR-922/S2"
  @tag subject: "testing/FR-922/S2/setup-all-hanging-past-limit"
  test "a setup_all hanging past the limit stops the run, naming it" do
    {output, status} = silent_run(@hanging_suite)

    assert status == 2
    assert output =~ "no test event for 300ms"
    assert output =~ ~r/Running:\s+HangingSetupProbe \(module setup\)/
  end

  @tag scenario: "testing/FR-922/S4"
  @tag subject: "testing/FR-922/S4/async-module-finished-beside-a-hang"
  test "another module's finished test is not named beside the one that hangs" do
    {output, status} = silent_run(@finished_beside_a_hang)

    assert status == 2
    assert output =~ ~r/Running:\s+HangingTestProbe test hangs/
    refute output =~ "FinishedTestProbe test finishes"
  end

  @tag scenario: "testing/FR-922/S4"
  @tag subject: "testing/FR-922/S4/module-on-exit-after-its-last-test"
  test "a module hanging after its last test finished does not name that test" do
    {output, status} = silent_run(@hung_after_its_test)

    assert status == 2
    assert output =~ ~r/Running:\s+HangingOnExitProbe \(between tests or in its module on_exit\)/
    refute output =~ "test finishes"
  end

  @tag subject: "LagrangeTestKit.Watchdog/no-module-open"
  test "with no module open the report says so" do
    {:ok, state} = Watchdog.init([])
    Process.cancel_timer(state.timer)

    assert Watchdog.report(state) == "No test module is running."
  end

  @tag subject: "LagrangeTestKit.Watchdog/no-declared-test-timeout-exceeds"
  test "🔒 a running test's own timeout holds the watchdog off until it finishes" do
    {:ok, state} = Watchdog.init([])
    state = %{state | silence_ms: 900_000}
    long = %ExUnit.Test{name: :"test journey", module: __MODULE__, tags: %{timeout: 6_300_000}}

    {:noreply, running} = Watchdog.handle_cast({:test_started, long}, state)
    assert Process.read_timer(running.timer) > 900_000

    {:noreply, finished} = Watchdog.handle_cast({:test_finished, long}, running)
    assert Process.read_timer(finished.timer) <= 900_000

    Process.cancel_timer(finished.timer)
  end

  @tag subject: "LagrangeTestKit.Watchdog/smaller-timeout-keeps-ceiling"
  test "a smaller timeout keeps the ceiling, and 0 stays off" do
    assert Watchdog.allowed_ms(900_000, 60_000) == 900_000
    assert Watchdog.allowed_ms(900_000, nil) == 900_000
    assert Watchdog.allowed_ms(0, 6_300_000) == 0
  end

  @tag subject: "LagrangeTestKit.Watchdog.slow_reason/1"
  test "a tier-tagged module's file carries its tier as the slow reason" do
    assert Watchdog.slow_reason(%{integration_docker: true}) == "the integration_docker tier"
    assert Watchdog.slow_reason(%{machine_global: true}) == "the machine_global tier"

    assert Watchdog.slow_reason(%{slow: "builds a release", integration_docker: true}) ==
             "builds a release"

    assert Watchdog.slow_reason(%{async: true}) == nil
  end
end
