defmodule Lagrange.Hosting.CompletionBuildWaitTest do
  @moduledoc "`agents/FR-491`: a server still compiling is waited for, not failed."
  use ExUnit.Case, async: true

  @moduletag slow: "waits out the build retries against a closed port"

  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.Probe

  defp closed_address do
    {:ok, socket} = :gen_tcp.listen(0, [])
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)
    "127.0.0.1:#{port}"
  end

  defp building(answers) do
    {:ok, agent} = Agent.start_link(fn -> answers end)

    fn ->
      Agent.get_and_update(agent, fn
        [answer | rest] -> {answer, rest}
        [] -> {false, []}
      end)
    end
  end

  @tag subject: ["Lagrange.Hosting.Probe/route-asked-again-server-building", "agents/FR-491/S1"]
  test "a route is asked again while the server is building" do
    asked = building([true, true])
    started = System.monotonic_time(:millisecond)

    assert {:error, {:route, "/ never answered" <> _}} =
             Probe.serves(closed_address(), ["/"], deadline: 300, building: asked)

    assert System.monotonic_time(:millisecond) - started >= 900
    assert asked.() == false
  end

  @tag subject: ["Lagrange.Hosting.Probe/wait-stops-build-ceiling", "agents/FR-491/S2"]
  test "the wait stops at the build ceiling" do
    forever = fn -> true end

    {elapsed, served} =
      :timer.tc(
        fn ->
          Probe.serves(closed_address(), ["/"],
            deadline: 300,
            build_ceiling: 500,
            building: forever
          )
        end,
        :millisecond
      )

    # without the ceiling `forever` waits on past the test timeout
    assert {:error, {:route, _}} = served
    assert elapsed >= 500
  end

  @tag subject: "Lagrange.Hosting.MaterializedApp/log-ending-compile-building-ending-boot"
  test "a log ending in a compile is building, one ending in a boot or an error is not" do
    assert MaterializedApp.compiling?("==> ash\nCompiling 345 files (.ex)\n")
    assert MaterializedApp.compiling?("Generated ash app\n==> ash_postgres\n")

    refute MaterializedApp.compiling?(
             "Compiling 40 files (.ex)\n[info] Running AppWeb.Endpoint with Bandit 1.5 at 127.0.0.1:4000 (http)\nAccess AppWeb.Endpoint at http://localhost:4000\n"
           )

    refute MaterializedApp.compiling?(
             "Compiling 4 files (.ex)\n== Compilation error in file lib/a.ex ==\n"
           )

    refute MaterializedApp.compiling?("Compiling 4 files (.ex)\n** (Mix) Could not start\n")
    refute MaterializedApp.compiling?("")
  end
end
