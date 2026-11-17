defmodule Lagrange.Hosting.CompletionRedirectTest do
  @moduledoc """
  `agents/FR-377`: which locations `Probe.serves/3` follows.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Probe

  @deadline 3_000

  @tag subject: "Lagrange.Hosting.Probe.serves/3/relative-location-followed-same-address"
  test "a relative location is followed on the same address" do
    address = stub(fn _port -> %{"/" => {302, "/next"}, "/next" => {200, nil}} end)

    assert :ok = Probe.serves(address, ["/"], deadline: @deadline)
  end

  @tag subject: "Lagrange.Hosting.Probe.serves/3/absolute-location-same-address-followed"
  test "an absolute location on the same address is followed" do
    address =
      stub(fn port -> %{"/" => {301, "http://127.0.0.1:#{port}/next"}, "/next" => {500, nil}} end)

    assert {:error, {:route, said}} = Probe.serves(address, ["/"], deadline: @deadline)
    assert said =~ "500"
  end

  @tag subject: "Lagrange.Hosting.Probe.serves/3/location-another-port-answer-not"
  test "a location with another port is an answer and is not asked" do
    {other, hits} = counting_listener()
    address = stub(fn _port -> %{"/" => {302, "http://#{other}/"}} end)

    assert :ok = Probe.serves(address, ["/"], deadline: @deadline)
    assert hits.() == 0
  end

  @tag subject: "Lagrange.Hosting.Probe.serves/3/https-same-host-answer-not"
  test "https on the same host is an answer and is not asked" do
    address = stub(fn port -> %{"/" => {302, "https://127.0.0.1:#{port}/"}} end)

    assert :ok = Probe.serves(address, ["/"], deadline: @deadline)
  end

  @tag subject: "Lagrange.Hosting.Probe.serves/3/3xx-no-location-keeps-status"
  test "a 3xx with no location keeps its status" do
    address = stub(fn _port -> %{"/" => {302, nil}} end)

    assert {:error, {:route, said}} = Probe.serves(address, ["/"], deadline: @deadline)
    assert said =~ "302"
  end

  @encoded "/%C3%9Cber-uns"

  @tag scenario: "sandbox/FR-319/S1"
  test "a route with letters outside ASCII is asked percent-encoded" do
    address = stub(fn _port -> %{@encoded => {200, nil}} end)

    assert :ok = Probe.serves(address, ["/Über-uns", @encoded], deadline: @deadline)
  end

  @tag scenario: "sandbox/FR-319/S2"
  test "a route that fails is named as the router declares it" do
    address = stub(fn _port -> %{@encoded => {500, nil}} end)

    assert {:error, {:route, "/Über-uns answered 500"}} =
             Probe.serves(address, ["/Über-uns"], deadline: @deadline)
  end

  defp stub(routes_for) do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, backlog: 64])
    {:ok, port} = :inet.port(listen)
    routes = routes_for.(port)
    server = spawn(fn -> accept(listen, routes) end)
    :ok = :gen_tcp.controlling_process(listen, server)
    on_exit(fn -> Process.exit(server, :kill) end)
    "127.0.0.1:#{port}"
  end

  defp accept(listen, routes) do
    case :gen_tcp.accept(listen) do
      {:ok, client} ->
        pid = spawn(fn -> respond(client, routes) end)
        :ok = :gen_tcp.controlling_process(client, pid)
        accept(listen, routes)

      {:error, _closed} ->
        :ok
    end
  end

  defp respond(client, routes) do
    :ok = :inet.setopts(client, packet: :http_bin)

    with {:ok, {:http_request, _method, {:abs_path, path}, _version}} <-
           :gen_tcp.recv(client, 0, 5_000),
         :ok <- drain(client) do
      {status, location} = Map.get(routes, path, {404, nil})
      head = if location, do: "location: #{location}\r\n", else: ""

      :gen_tcp.send(
        client,
        "HTTP/1.1 #{status} X\r\n#{head}content-length: 0\r\nconnection: close\r\n\r\n"
      )
    end

    :gen_tcp.close(client)
  end

  defp drain(client) do
    case :gen_tcp.recv(client, 0, 5_000) do
      {:ok, {:http_header, _, _, _, _}} -> drain(client)
      {:ok, :http_eoh} -> :ok
      other -> other
    end
  end

  defp counting_listener do
    test = self()
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, backlog: 64])
    {:ok, port} = :inet.port(listen)
    server = spawn(fn -> count(listen, test) end)
    :ok = :gen_tcp.controlling_process(listen, server)
    on_exit(fn -> Process.exit(server, :kill) end)

    {"127.0.0.1:#{port}",
     fn ->
       {:ok, sentinel} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false])
       {:ok, {_ip, own}} = :inet.sockname(sentinel)
       hits = accepted_before(own, 0)
       :gen_tcp.close(sentinel)
       hits
     end}
  end

  defp accepted_before(sentinel, hits) do
    receive do
      {:accepted, ^sentinel} -> hits
      {:accepted, _other} -> accepted_before(sentinel, hits + 1)
    after
      5_000 -> flunk("the counting listener never accepted its sentinel")
    end
  end

  defp count(listen, test) do
    case :gen_tcp.accept(listen) do
      {:ok, client} ->
        peer =
          case :inet.peername(client) do
            {:ok, {_ip, peer}} -> peer
            {:error, _gone} -> :gone
          end

        send(test, {:accepted, peer})
        :gen_tcp.close(client)
        count(listen, test)

      {:error, _closed} ->
        :ok
    end
  end
end
