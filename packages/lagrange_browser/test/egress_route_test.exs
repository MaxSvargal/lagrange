defmodule LagrangeBrowser.EgressRouteTest do
  @moduledoc """
  The route from a capture sandbox's loopback to its
  `LagrangeBrowser.EgressProxy`: `relay.mjs` in both of
  its modes, `EgressBridge`, and `BrowserSandbox.open/2`'s `:egress`.

  The relay runs on the host here, under the same `node` the image carries;
  the Docker test at the end runs it where a capture does.
  """
  use ExUnit.Case, async: true

  # a capture browser reaches the source site and no internal address

  import ExUnit.CaptureLog

  alias LagrangeBrowser.BrowserSandbox
  alias LagrangeBrowser.EgressBridge
  alias LagrangeBrowser.EgressProxy

  @relay Path.expand("../priv/template-recorder/relay.mjs", __DIR__)
  @public {93, 184, 216, 34}

  defp fixture do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
    {:ok, port} = :inet.port(listen)
    pid = spawn_link(fn -> serve(listen) end)
    :ok = :gen_tcp.controlling_process(listen, pid)
    port
  end

  defp serve(listen) do
    {:ok, client} = :gen_tcp.accept(listen)
    {:ok, _request} = :gen_tcp.recv(client, 0, 5_000)
    body = "<h1>fixture</h1>"
    :gen_tcp.send(client, "HTTP/1.1 200 OK\r\ncontent-length: #{byte_size(body)}\r\n\r\n" <> body)
    :gen_tcp.close(client)
    serve(listen)
  end

  defp egress_opts(fixture_port) do
    [
      destination: LagrangeBrowser.TestPolicy,
      resolver: fn
        "site.example" -> {:ok, [@public]}
        "internal.example" -> {:ok, [{10, 0, 0, 1}]}
        _other -> {:error, :nxdomain}
      end,
      connect: fn @public, _port ->
        :gen_tcp.connect({127, 0, 0, 1}, fixture_port, [:binary, active: true], 2_000)
      end
    ]
  end

  defp socket_path, do: "/tmp/lagrange-route-#{System.unique_integer([:positive])}.sock"

  defp proxy(fixture_port) do
    path = socket_path()
    start_supervised!({EgressProxy, [path: path] ++ egress_opts(fixture_port)})
    on_exit(fn -> File.rm(path) end)
    path
  end

  defp free_port do
    {:ok, listen} = :gen_tcp.listen(0, [])
    {:ok, port} = :inet.port(listen)
    :gen_tcp.close(listen)
    port
  end

  defp ask(port, request) do
    {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false], 2_000)
    :ok = :gen_tcp.send(socket, request)
    answer = recv_all(socket, "")
    :gen_tcp.close(socket)
    answer
  end

  defp recv_all(socket, acc) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, data} -> recv_all(socket, acc <> data)
      {:error, _closed} -> acc
    end
  end

  @tag subject: "LagrangeBrowser.EgressBridge.stop/1"
  test "the stdio relay and the bridge carry a request to the proxy and its refusal back" do
    path = proxy(fixture())
    port = free_port()

    {:ok, bridge} = EgressBridge.start_link({"node", [@relay, "stdio", to_string(port)]}, path)
    on_exit(fn -> EgressBridge.stop(bridge) end)

    assert ask(port, "GET http://site.example/ HTTP/1.1\r\n\r\n") =~ "<h1>fixture</h1>"

    capture_log(fn ->
      assert ask(port, "CONNECT internal.example:443 HTTP/1.1\r\n\r\n") =~
               "x-lagrange-refused: private"
    end)

    # Connections run side by side over the one channel.
    answers =
      1..5
      |> Enum.map(fn _ ->
        Task.async(fn -> ask(port, "GET http://site.example/ HTTP/1.1\r\n\r\n") end)
      end)
      |> Task.await_many()

    assert Enum.all?(answers, &(&1 =~ "<h1>fixture</h1>"))
  end

  @tag subject: "LagrangeBrowser.EgressBridge.start_link/2"
  test "a relay that exits before it listens fails the bridge's start" do
    assert {:error, {:egress_relay, {:exit, _status}}} =
             EgressBridge.start_link({"node", [@relay, "nonsense"]}, socket_path())
  end

  @tag subject: "LagrangeBrowser.EgressProxy/socket-relay-pipes-loopback-listener"
  test "the socket relay pipes a loopback listener to the proxy's socket" do
    path = proxy(fixture())

    port =
      Port.open({:spawn_executable, System.find_executable("node")}, [
        :binary,
        :exit_status,
        args: [@relay, "unix", path]
      ])

    assert_receive {^port, {:data, line}}, 5_000
    relay_port = line |> String.trim() |> String.to_integer()

    assert ask(relay_port, "GET http://site.example/ HTTP/1.1\r\n\r\n") =~ "<h1>fixture</h1>"
    Port.close(port)
  end

  defmodule Mechanism do
    @moduledoc false
    @behaviour ExSandbox.Mechanism

    @impl true
    def required_capabilities, do: []
    @impl true
    def provision(sandbox), do: {:ok, sandbox}
    @impl true
    def start(sandbox), do: {:ok, sandbox}
    @impl true
    def stop(sandbox), do: {:ok, sandbox}
    @impl true
    def destroy(_sandbox), do: :ok
    @impl true
    def status(_sandbox), do: {:ok, :running}
    @impl true
    def list_running, do: {:ok, []}
    @impl true
    def usage(_sandbox), do: {:ok, %{}}
    @impl true
    def execute(_sandbox, _command, _opts \\ []),
      do: {:ok, %{exit_status: 0, stdout: "", stderr: ""}}
  end

  @tag subject: "LagrangeBrowser.BrowserSandbox.open/2"
  test "a non-Docker sandbox finds its proxy's socket in its workspace, gone at close" do
    # Short: a Unix socket path is at most 104 bytes on macOS.
    dir = "/tmp/lagrange-bs-#{System.unique_integer([:positive])}"
    File.mkdir_p!(dir)

    {:ok, session} =
      BrowserSandbox.open(dir,
        mechanism: Mechanism,
        owner_ref: "test",
        run: fn _cmd, _args, _opts -> {"", 0} end,
        egress: egress_opts(fixture())
      )

    assert BrowserSandbox.egress(session) == "unix:/workspace/.egress.sock"
    socket = Path.join(dir, ".egress.sock")

    {:ok, conn} = :gen_tcp.connect({:local, socket}, 0, [:binary, active: false], 2_000)
    :ok = :gen_tcp.send(conn, "GET http://site.example/ HTTP/1.1\r\n\r\n")
    assert recv_all(conn, "") =~ "<h1>fixture</h1>"

    BrowserSandbox.close(session, "test")
    refute File.exists?(dir)
    refute Process.alive?(session.egress.proxy)
  end

  @tag subject: "LagrangeBrowser.EgressProxy/pinned-egress-reaches-one-application"
  test "a session opened with a pinned egress reaches its one application and nothing else" do
    dir = "/tmp/lagrange-bs-#{System.unique_integer([:positive])}"
    File.mkdir_p!(dir)

    {:ok, session} =
      BrowserSandbox.open(dir,
        mechanism: Mechanism,
        owner_ref: "test",
        run: fn _cmd, _args, _opts -> {"", 0} end,
        egress: [pin: {{"localhost", 4000}, {{127, 0, 0, 1}, fixture()}}]
      )

    assert BrowserSandbox.egress(session) == "unix:/workspace/.egress.sock"
    socket = Path.join(dir, ".egress.sock")

    ask_socket = fn request ->
      {:ok, conn} = :gen_tcp.connect({:local, socket}, 0, [:binary, active: false], 2_000)
      :ok = :gen_tcp.send(conn, request)
      recv_all(conn, "")
    end

    assert ask_socket.("GET http://localhost:4000/ HTTP/1.1\r\n\r\n") =~ "<h1>fixture</h1>"
    assert ask_socket.("GET http://site.example/ HTTP/1.1\r\n\r\n") =~ "HTTP/1.1 403"

    BrowserSandbox.close(session, "test")
  end

  @tag subject: "LagrangeBrowser.BrowserSandbox.workspace/1/session-opened-without-egress-names"
  test "a session opened without :egress names none" do
    dir = BrowserSandbox.workspace("route-test")

    {:ok, session} =
      BrowserSandbox.open(dir,
        mechanism: Mechanism,
        owner_ref: "test",
        run: fn _cmd, _args, _opts -> {"", 0} end
      )

    assert BrowserSandbox.egress(session) == nil
    BrowserSandbox.close(session, "test")
  end

  @tag :integration_docker
  @tag timeout: :timer.minutes(90)
  @tag subject: "LagrangeBrowser.BrowserSandbox.workspace/1/docker-sandbox-no-network-relay"
  test "in a Docker sandbox with no network, the relay reaches the fixture and nothing else" do
    ran =
      Gatehouse.HeavyRun.turn("browser egress", fn ->
        dir = BrowserSandbox.workspace("route-docker")

        {:ok, session} =
          BrowserSandbox.open(dir,
            mechanism: ExSandbox.Mechanism.Docker,
            owner_ref: "platform:capture-route-test",
            egress: egress_opts(fixture())
          )

        on_exit(fn -> BrowserSandbox.close(session, "test") end)
        "127.0.0.1:" <> port = BrowserSandbox.egress(session)

        fetch = fn request ->
          script =
            "const s=require('net').connect(#{port},'127.0.0.1',()=>s.write(#{inspect(request)}));" <>
              "s.on('data',d=>process.stdout.write(d));s.on('error',e=>{console.log(e.code)})"

          {:ok, %{stdout: out}} =
            ExSandbox.execute(session.mechanism, session.sandbox, {"node", ["-e", script]},
              timeout: 30_000
            )

          out
        end

        assert fetch.("GET http://site.example/ HTTP/1.1\r\n\r\n") =~ "<h1>fixture</h1>"

        capture_log(fn ->
          assert fetch.("GET http://internal.example/ HTTP/1.1\r\n\r\n") =~
                   "x-lagrange-refused: private"
        end)
      end)

    refute ran == :cancelled
  end
end
