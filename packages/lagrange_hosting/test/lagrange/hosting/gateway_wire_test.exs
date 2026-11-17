defmodule Lagrange.Hosting.GatewayWireTest do
  @moduledoc """
  `hosting/FR-002/S1` to `S3` in one VM: the pinned gateway reads a version 3
  sandbox map, written here as the wire carries it, and the pinned client meets
  a gateway that speaks 2 and 1 with the named refusal.

  Not async: `ExSandbox.Mechanism.Gateway` is one named process per VM, and the
  recorder's log is VM-wide.
  """
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Lagrange.Hosting.GatewayWireRecorder, as: Recorder

  setup do
    Recorder.reset()
    path = "/tmp/lgw-#{System.unique_integer([:positive])}.sock"
    on_exit(fn -> File.rm(path) end)
    {:ok, path: path}
  end

  defp gateway(path) do
    name = :"gateway_wire_#{System.unique_integer([:positive])}"
    start_supervised!({ExSandbox.Gateway, socket_path: path, mechanism: Recorder, name: name})
  end

  defp frame(socket, term), do: :ok = :gen_tcp.send(socket, :erlang.term_to_binary(term))

  defp reply(socket) do
    {:ok, frame} = :gen_tcp.recv(socket, 0, 5_000)

    case :erlang.binary_to_term(frame, [:safe]) do
      {:reply, id, {:opaque, result}} -> {id, :erlang.binary_to_term(result)}
      {:reply, id, result} -> {id, result}
    end
  end

  defp at_version_3(path) do
    {:ok, socket} = :gen_tcp.connect({:local, path}, 0, [:binary, packet: 4, active: false])
    frame(socket, {:request, 0, :hello, %{versions: [3]}})
    assert {0, {:ok, %{version: 3}}} = reply(socket)
    socket
  end

  defp wire(id, extra) do
    Map.merge(
      %{
        "v" => 3,
        "id" => id,
        "owner_ref" => "o",
        "template_ref" => "t",
        "cpu_limit" => 250,
        "listed" => false,
        "context" => {:opaque, :erlang.term_to_binary(%{probe: :p})}
      },
      extra
    )
  end

  @tag scenario: "hosting/FR-002/S1"
  test "S1: a key the gateway does not know is dropped before the mechanism", %{path: path} do
    gateway(path)
    socket = at_version_3(path)

    frame(socket, {:request, 1, :start, {:start, wire("s1", %{"colour" => "blue"})}})

    assert {1, {:ok, started}} = reply(socket)
    assert started["id"] == "s1" and not Map.has_key?(started, "colour")

    assert [{:start, received}] = Recorder.received()

    assert received ==
             struct(ExSandbox.Sandbox,
               id: "s1",
               owner_ref: "o",
               template_ref: "t",
               cpu_limit: 250,
               listed: false,
               context: %{probe: :p}
             )
  end

  @tag scenario: "hosting/FR-002/S2"
  test "S2: a key the client does not send takes the struct's default", %{path: path} do
    gateway(path)
    socket = at_version_3(path)

    frame(socket, {:request, 1, :start, {:start, Map.delete(wire("s2", %{}), "listed")}})

    assert {1, {:ok, _}} = reply(socket)
    assert [{:start, %ExSandbox.Sandbox{listed: true, cpu_limit: 250}}] = Recorder.received()
  end

  @tag scenario: "hosting/FR-002/S3"
  test "S3: a gateway that speaks 2 and 1 refuses the client by name, at once", %{path: path} do
    {:ok, listen} =
      :gen_tcp.listen(0, [:binary, ifaddr: {:local, path}, packet: 4, active: false])

    test = self()
    spawn_link(fn -> refuse(listen, test) end)

    log =
      capture_log(fn ->
        start_supervised!({ExSandbox.Mechanism.Gateway, socket_path: path})
        assert_receive {:hello, [3]}, 5_000
        # the second hello comes once the client has taken the refusal; the
        # gateway never answers it, so only the refusal the client holds can
        # answer the call, and a client that waits for a hello waits the
        # 30 s of `connect_wait_ms` and answers `:host_unreachable`
        assert_receive {:hello, [3]}, 5_000

        result = ExSandbox.Mechanism.Gateway.status(struct(ExSandbox.Sandbox, id: "s3"))

        assert result == {:error, {:gateway_version, %{client: 3, gateway: [2, 1]}}}
        # the held connection stays open, so no hello is due: one more is a retry
        refute_received {:hello, _}
      end)

    assert log =~ "client speaks 3"
    assert log =~ "gateway speaks [2, 1]"
    assert log =~ "the deploy's gateway step"
    assert length(String.split(log, "gateway speaks [2, 1]")) == 2
  end

  defp refuse(listen, test) do
    {:ok, socket} = :gen_tcp.accept(listen)
    {:ok, hello} = :gen_tcp.recv(socket, 0, 5_000)
    {:request, id, :hello, %{versions: offered}} = :erlang.binary_to_term(hello, [:safe])
    send(test, {:hello, offered})
    frame(socket, {:reply, id, {:error, {:unsupported_versions, [2, 1]}}})
    :gen_tcp.close(socket)
    hold(listen, test)
  end

  defp hold(listen, test) do
    {:ok, socket} = :gen_tcp.accept(listen)
    {:ok, hello} = :gen_tcp.recv(socket, 0, 5_000)
    {:request, _id, :hello, %{versions: offered}} = :erlang.binary_to_term(hello, [:safe])
    send(test, {:hello, offered})
    receive(do: (:never -> socket))
  end
end
