defmodule LagrangeTestKit.DatabaseProbeTest do
  @moduledoc """
  A run takes the shared server as ready only once it answers a query
  (`testing/FR-020`, `testing/FR-063`). The port stands in for rootless
  Docker's forwarder while the server initialises: it accepts each
  connection and closes it.
  """
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Database

  @moduletag :capture_log

  defp closing_port do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, ip: {127, 0, 0, 1}, active: false])
    {:ok, port} = :inet.port(listen)
    test = self()
    start_supervised!({Task, fn -> close_each(listen, test) end})
    port
  end

  defp close_each(listen, test) do
    {:ok, socket} = :gen_tcp.accept(listen)
    send(test, :accepted)
    :gen_tcp.close(socket)
    close_each(listen, test)
  end

  @tag subject: "LagrangeTestKit.Database.connect/1/closed-on-accept"
  test "a connection the port closes is not ready, and the caller lives on" do
    port = closing_port()

    assert Database.connect(port) == :error
    assert_received :accepted
    assert Process.info(self(), :trap_exit) == {:trap_exit, false}
    refute_received {:EXIT, _, _}
  end

  @tag subject: "LagrangeTestKit.Database.reap/2/server-starting"
  test "reaping leaves a shared server alone until pg_isready answers over TCP" do
    port = closing_port()
    test = self()

    run = fn "docker", args, _opts ->
      send(test, {:ran, args})

      case args do
        ["ps" | _] ->
          {"", 0}

        ["inspect", "--format", "{{.State.Running}}" <> _, _id] ->
          {"true\t0001-01-01T00:00:00Z\n", 0}

        ["exec", _id, "pg_isready" | _] ->
          {"127.0.0.1:5432 - no response\n", 2}

        ["port" | _] ->
          {"127.0.0.1:#{port}\n", 0}
      end
    end

    assert Database.reap(fn -> MapSet.new() end, run) == :ok
    assert_received {:ran, ["exec", "lagrange-test-pg", "pg_isready", "-q", "-h", "127.0.0.1"]}
    refute_received :accepted
  end
end
